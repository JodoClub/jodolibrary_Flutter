import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/app_models.dart';
import 'api_config.dart';
import 'auth_storage.dart';
import 'google_auth_service.dart';
import 'network_service.dart';
import 'notification_service.dart';

class ApiResponse<T> {
  final bool success;
  final T? data;
  final String? message;
  final String? code;
  final int? retryAfterSeconds;

  ApiResponse({
    required this.success,
    this.data,
    this.message,
    this.code,
    this.retryAfterSeconds,
  });
}

/// HTTP client that detects an expired/invalid session (HTTP 401 on an
/// authenticated request) in one place for every endpoint.
class _AuthAwareClient extends http.BaseClient {
  final http.Client _inner = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    final hadToken = request.headers['Authorization']?.isNotEmpty ?? false;
    if (response.statusCode == 401 &&
        hadToken &&
        !request.url.path.endsWith('/auth/logout')) {
      // Fire and forget; the caller still receives the 401 response.
      ApiService._handleUnauthorized();
    }
    return response;
  }
}

class ApiService {
  static final ApiService instance = ApiService._();
  ApiService._();

  static const Duration _timeout = Duration(seconds: 12);

  /// Register device FCM token with backend
  Future<bool> registerFcmToken(String fcmToken) => registerDeviceFcmToken(fcmToken);

  static Future<bool> registerDeviceFcmToken(String fcmToken) async {
    try {
      final token = await AuthStorage.getToken();
      if (token == null || token.isEmpty) return false;

      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/fcm-token');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({'fcmToken': fcmToken}),
          )
          .timeout(_timeout);

      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      if (kDebugMode) debugPrint('[ApiService] registerDeviceFcmToken error: $e');
      return false;
    }
  }

  /// Max accepted size for a library photo upload (bytes).
  static const int maxUploadBytes = 8 * 1024 * 1024;

  static final http.Client _client = _AuthAwareClient();
  static final Random _random = Random.secure();

  /// Set by the root widget; called once when the backend rejects the session.
  static void Function()? onSessionExpired;
  static bool _sessionExpiredHandled = false;

  static Future<void> _handleUnauthorized() async {
    if (_sessionExpiredHandled) return;
    _sessionExpiredHandled = true;
    await AuthStorage.clearSession();
    onSessionExpired?.call();
  }

  static void _checkNetworkError(dynamic e) {
    if (e is SocketException ||
        e.toString().contains('SocketException') ||
        e.toString().contains('Failed host lookup') ||
        e.toString().contains('ClientException') ||
        e.toString().contains('Network is unreachable') ||
        e.toString().contains('Connection refused') ||
        e.toString().contains('TimeoutException')) {
      NetworkService.instance.notifyNetworkError();
    }
  }

  /// Returns a user-safe message. Raw exception details (hosts, IPs, parse
  /// errors) are only logged in debug builds, never shown to users.
  static String _formatNetworkError(dynamic e, [String defaultPrefix = 'Could not connect to server']) {
    _checkNetworkError(e);
    if (kDebugMode) debugPrint('[ApiService] $defaultPrefix: $e');
    final s = e.toString();
    if (e is SocketException ||
        s.contains('SocketException') ||
        s.contains('Failed host lookup') ||
        s.contains('Network is unreachable')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (s.contains('TimeoutException')) {
      return 'The server is taking too long to respond. Please try again.';
    }
    if (e is FormatException) {
      return 'Unexpected response from server. Please try again later.';
    }
    return '$defaultPrefix. Please try again.';
  }

  static String _newTransactionId() {
    final bytes = List<int>.generate(12, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'TXN-${DateTime.now().millisecondsSinceEpoch}-$hex';
  }

  static Map<String, String> _buildHeaders({String? token, String? customTxnId}) {
    final txn = customTxnId ?? _newTransactionId();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'TransactionID': txn,
      'EntityID': ApiConfig.entityId.toString(),
    };
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  // --------------------------------------------------------------------------
  // AUTHENTICATION
  // --------------------------------------------------------------------------

  /// Login using registered mobile number and strong password.
  /// When [role] is null, backend resolves whether the account is Student or Library Owner.
  static Future<ApiResponse<Map<String, dynamic>>> loginWithPassword({
    required String mobile,
    required String password,
    UserRole? role,
  }) async {
    try {
      final cleanMobile = mobile.replaceAll(RegExp(r'\D'), '');
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/login-password');
      final body = jsonEncode({
        'mobile': cleanMobile,
        'countryCode': '+91',
        'password': password,
        if (role != null) 'role': role == UserRole.admin ? 'ADMIN' : 'STUDENT',
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && json['success'] == true) {
        final token = json['token'] as String;
        final user = json['user'] as Map<String, dynamic>?;
        final roleStr = user?['role']?.toString().toUpperCase();
        final resolvedRole = roleStr == 'ADMIN' ? UserRole.admin : (role ?? UserRole.student);
        _sessionExpiredHandled = false;
        await AuthStorage.saveSession(
          token: token,
          role: resolvedRole,
          phone: cleanMobile,
          userId: user?['id'] as String?,
          userName: user?['name'] as String?,
          authMethod: 'PASSWORD',
          hasPassword: user?['hasPassword'] as bool? ?? true,
        );
        final avatar = user?['avatarUrl']?.toString() ?? user?['avatar']?.toString() ?? user?['photo']?.toString();
        if (avatar != null && avatar.trim().isNotEmpty) {
          await AuthStorage.saveOwnerPhoto(avatar.trim());
        }
        NotificationService.instance.syncTokenWithBackend();
        return ApiResponse(success: true, data: json);
      } else {
        int? retrySec = (json['retryAfterSeconds'] as num?)?.toInt();
        if (retrySec == null && response.headers['retry-after'] != null) {
          retrySec = int.tryParse(response.headers['retry-after']!);
        }
        if (retrySec == null && (response.statusCode == 429 || json['code'] == 'PASSWORD_RATE_LIMIT')) {
          retrySec = 60;
        }
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Invalid mobile number or password',
          retryAfterSeconds: retrySec,
        );
      }
    } catch (e) {
      return ApiResponse(
        success: false,
        message: _formatNetworkError(e, 'Backend connection error'),
      );
    }
  }

  /// Set or reset strong password for the authenticated user
  static Future<ApiResponse<Map<String, dynamic>>> resetPassword({
    String? currentPassword,
    required String newPassword,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/reset-password');
      final body = jsonEncode({
        if (currentPassword != null && currentPassword.isNotEmpty) 'currentPassword': currentPassword,
        'newPassword': newPassword,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300 && json['success'] == true) {
        await AuthStorage.saveHasPassword(true);
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to update password',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Authenticate using Firebase Google ID Token.
  /// When [role] is omitted, returns `accountType == 'needs_role'` if no completed profile exists yet.
  static Future<ApiResponse<Map<String, dynamic>>> googleLogin({
    required String idToken,
    UserRole? role,
  }) async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/google');
      final body = jsonEncode({
        'idToken': idToken,
        if (role != null) 'role': role == UserRole.admin ? 'ADMIN' : 'STUDENT',
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && json['success'] == true) {
        final accountType = json['accountType']?.toString();
        final token = json['token']?.toString();
        if (accountType == 'needs_role' || token == null || token.isEmpty) {
          return ApiResponse(success: true, data: json);
        }

        final user = json['user'] as Map<String, dynamic>?;
        final roleStr = user?['role']?.toString().toUpperCase();
        final resolvedRole = roleStr == 'ADMIN' ? UserRole.admin : (role ?? UserRole.student);
        final phone = user?['phone']?.toString().replaceAll(RegExp(r'\D'), '') ?? '';
        _sessionExpiredHandled = false;
        await AuthStorage.saveSession(
          token: token,
          role: resolvedRole,
          phone: phone,
          userId: user?['id'] as String?,
          userName: user?['name'] as String?,
          authMethod: 'GOOGLE',
          hasPassword: user?['hasPassword'] as bool? ?? false,
        );
        final avatar = user?['avatarUrl']?.toString() ?? user?['avatar']?.toString() ?? user?['photo']?.toString();
        if (avatar != null && avatar.trim().isNotEmpty) {
          await AuthStorage.saveOwnerPhoto(avatar.trim());
        }
        // Sync device FCM token for push notifications
        NotificationService.instance.syncTokenWithBackend();
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Google sign-in failed',
        );
      }
    } catch (e) {
      return ApiResponse(
        success: false,
        message: _formatNetworkError(e, 'Backend connection error'),
      );
    }
  }

  /// Checks whether a 10-digit mobile number is already registered with any Student or Library Owner account.
  static Future<ApiResponse<Map<String, dynamic>>> checkMobileAvailability(String mobile) async {
    try {
      final cleanMobile = mobile.replaceAll(RegExp(r'\D'), '');
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/check-mobile?mobile=$cleanMobile');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message'] as String? ?? 'Could not verify mobile number',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Student initial profile setup
  static Future<ApiResponse<Map<String, dynamic>>> studentSetup({
    required String fullName,
    required String examCategory,
    required String emergencyContact,
    required String gender,
    String? mobile,
    String? password,
    String? address,
    String? city,
    String? state,
    String? pincode,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/student-setup');
      final body = jsonEncode({
        'fullName': fullName.trim(),
        'examCategory': examCategory,
        'emergencyContact': emergencyContact.startsWith('+') ? emergencyContact : '+91$emergencyContact',
        'gender': gender,
        if (mobile != null && mobile.trim().isNotEmpty) 'mobile': mobile.trim().replaceAll(RegExp(r'\D'), ''),
        if (password != null && password.isNotEmpty) 'password': password,
        if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (state != null && state.trim().isNotEmpty) 'state': state.trim(),
        if (pincode != null && pincode.trim().isNotEmpty) 'pincode': pincode.trim().replaceAll(RegExp(r'\D'), ''),
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (password != null && password.isNotEmpty) {
          await AuthStorage.saveHasPassword(true);
        }
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Profile setup failed',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Owner initial library setup
  static Future<ApiResponse<Map<String, dynamic>>> ownerSetup({
    required String ownerName,
    required String libraryName,
    required String address,
    String? city,
    required int totalSeats,
    double? latitude,
    double? longitude,
    String? state,
    String? pincode,
    String? district,
    String? mobile,
    String? password,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/owner-setup');
      final body = jsonEncode({
        'ownerName': ownerName.trim(),
        'libraryName': libraryName.trim(),
        'address': address.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        'totalSeats': totalSeats,
        'latitude': ?latitude,
        'longitude': ?longitude,
        if (state != null && state.trim().isNotEmpty) 'state': state.trim(),
        if (pincode != null && pincode.trim().isNotEmpty) 'pincode': pincode.trim(),
        if (district != null && district.trim().isNotEmpty) 'district': district.trim(),
        if (district != null && district.trim().isNotEmpty) 'area': district.trim(),
        if (mobile != null && mobile.trim().isNotEmpty) 'mobile': mobile.trim().replaceAll(RegExp(r'\D'), ''),
        if (password != null && password.isNotEmpty) 'password': password,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (password != null && password.isNotEmpty) {
          await AuthStorage.saveHasPassword(true);
        }
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Owner setup failed',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get authenticated user and role profile (GET /auth/me)
  static Future<ApiResponse<Map<String, dynamic>>> getMe() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/me');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && json['success'] == true) {
        final user = json['user'] as Map<String, dynamic>?;
        final profile = json['profile'] as Map<String, dynamic>?;
        if (user != null) {
          if (user['hasPassword'] != null) {
            await AuthStorage.saveHasPassword(user['hasPassword'] == true);
          }
          final role = await AuthStorage.getRole();
          if (role == UserRole.admin && profile != null) {
            final avatarUrl = user['avatarUrl']?.toString() ?? user['avatar']?.toString() ?? user['photo']?.toString();
            await AuthStorage.saveOwnerProfile(
              ownerName: user['name']?.toString() ?? '',
              libraryName: profile['name']?.toString() ?? '',
              address: profile['address']?.toString() ?? '',
              city: profile['city']?.toString() ?? '',
              totalSeats: (profile['totalSeats'] as num?)?.toInt() ?? 0,
              ownerPhoto: avatarUrl,
            );
            if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
              await AuthStorage.saveOwnerPhoto(avatarUrl.trim());
            }
          } else if (role == UserRole.student && profile != null) {
            await AuthStorage.saveStudentProfile(
              fullName: user['name']?.toString() ?? '',
              examCategory: profile['examCategory']?.toString() ?? '',
              emergencyContact: profile['emergencyContact']?.toString() ?? '',
              gender: profile['gender']?.toString() ?? '',
              studentCode: profile['code']?.toString(),
            );
          }
        }
        return ApiResponse(success: true, data: json);
      } else {
        if (response.statusCode == 401) {
          await AuthStorage.clearSession();
        }
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update owner contact and library details (PUT /owner/profile)
  static Future<ApiResponse<Map<String, dynamic>>> updateOwnerProfile({
    required String ownerName,
    required String libraryName,
    required String address,
    required String city,
    required int totalSeats,
    String? mobile,
    String? ownerPhoto,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final cleanMobile = mobile?.replaceAll(RegExp(r'\D'), '');
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/profile');
      final body = jsonEncode({
        'ownerName': ownerName.trim(),
        'libraryName': libraryName.trim(),
        'branchName': 'Branch 1',
        'address': address.trim(),
        'city': city.trim(),
        'totalSeats': totalSeats,
        if (cleanMobile != null && cleanMobile.length == 10) 'mobile': cleanMobile,
        if (cleanMobile != null && cleanMobile.length == 10) 'countryCode': '+91',
        if (ownerPhoto != null && ownerPhoto.isNotEmpty) 'ownerPhoto': ownerPhoto.trim(),
      });

      final response = await _client
          .put(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await AuthStorage.saveOwnerProfile(
          ownerName: ownerName,
          libraryName: libraryName,
          address: address,
          city: city,
          totalSeats: totalSeats,
          ownerPhoto: ownerPhoto,
        );
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to update owner profile',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update student profile (PUT /student/profile)
  static Future<ApiResponse<Map<String, dynamic>>> updateStudentProfile({
    required String fullName,
    required String examCategory,
    String? emergencyContact,
    required String gender,
    String? mobile,
    String? avatarUrl,
    String? address,
    String? city,
    String? state,
    String? pincode,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final cleanMobile = mobile?.replaceAll(RegExp(r'\D'), '');
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/profile');

      String? cleanEmergency;
      if (emergencyContact != null && emergencyContact.trim().isNotEmpty) {
        final digits = emergencyContact.replaceAll(RegExp(r'\D'), '');
        if (digits.length == 10) {
          cleanEmergency = '+91$digits';
        } else if (digits.length > 10 && digits.length <= 13) {
          cleanEmergency = emergencyContact.trim().startsWith('+') ? '+$digits' : digits;
        }
      }

      final body = jsonEncode({
        'fullName': fullName.trim(),
        'examCategory': examCategory,
        if (cleanEmergency != null) 'emergencyContact': cleanEmergency,
        'gender': gender,
        if (cleanMobile != null && cleanMobile.length == 10) 'mobile': cleanMobile,
        if (cleanMobile != null && cleanMobile.length == 10) 'countryCode': '+91',
        if (avatarUrl != null && avatarUrl.trim().isNotEmpty) 'avatarUrl': avatarUrl.trim(),
        if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        if (state != null && state.trim().isNotEmpty) 'state': state.trim(),
        if (pincode != null && pincode.trim().isNotEmpty) 'pincode': pincode.trim().replaceAll(RegExp(r'\D'), ''),
        if (latitude != null) 'latitude': latitude,
        if (longitude != null) 'longitude': longitude,
      });

      final response = await _client
          .put(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await AuthStorage.saveStudentProfile(
          fullName: fullName,
          examCategory: examCategory,
          emergencyContact: cleanEmergency ?? emergencyContact ?? '',
          gender: gender,
          avatarUrl: avatarUrl,
          address: address,
          city: city,
          state: state,
          pincode: pincode,
          latitude: latitude,
          longitude: longitude,
        );
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to update student profile',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  // --------------------------------------------------------------------------
  // STUDENT APIS
  // --------------------------------------------------------------------------

  /// Fetch active student dashboard
  static Future<ApiResponse<Map<String, dynamic>>> getStudentDashboard() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/dashboard');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Punch-in via QR scan
  static Future<ApiResponse<Map<String, dynamic>>> scanAttendanceQr({
    required String qrPayload,
    double? latitude,
    double? longitude,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/attendance/scan-qr');
      final bodyMap = <String, dynamic>{
        'qrPayload': qrPayload,
      };
      if (latitude != null && longitude != null) {
        bodyMap['latitude'] = latitude;
        bodyMap['longitude'] = longitude;
      }
      final body = jsonEncode(bodyMap);

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to record attendance',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Punch out of current study session
  static Future<ApiResponse<Map<String, dynamic>>> punchOut() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/attendance/punch-out');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get student monthly attendance calendar logs
  static Future<ApiResponse<Map<String, dynamic>>> getStudentMonthlyAttendance({
    int? month,
    int? year,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final queryParams = <String, String>{};
      if (month != null) queryParams['month'] = month.toString();
      if (year != null) queryParams['year'] = year.toString();

      final uri = Uri.parse('${ApiConfig.baseUrl}/student/attendance/monthly')
          .replace(queryParameters: queryParams.isEmpty ? null : queryParams);

      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get student study productivity metrics
  static Future<ApiResponse<Map<String, dynamic>>> getStudentProductivity() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/analytics/productivity');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Public library explore list with geo-state, pincode & Near Me sorting
  static Future<ApiResponse<Map<String, dynamic>>> exploreLibraries({
    String? city,
    String? state,
    String? pincode,
    String mode = 'ALL',
    String? query,
    double? lat,
    double? lng,
    int page = 0,
    int size = 20,
  }) async {
    try {
      final queryParams = <String, String>{
        'mode': mode,
        'page': page.toString(),
        'size': size.toString(),
      };
      if (city != null && city.trim().isNotEmpty) queryParams['city'] = city.trim();
      if (state != null && state.trim().isNotEmpty) queryParams['state'] = state.trim();
      if (pincode != null && pincode.trim().isNotEmpty) queryParams['pincode'] = pincode.trim();
      if (query != null && query.trim().isNotEmpty) queryParams['query'] = query.trim();
      if (lat != null && lng != null) {
        queryParams['lat'] = lat.toString();
        queryParams['lng'] = lng.toString();
      }

      final uri = Uri.parse('${ApiConfig.baseUrl}/libraries/explore')
          .replace(queryParameters: queryParams);

      final response = await _client
          .get(uri, headers: _buildHeaders())
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  // --------------------------------------------------------------------------
  // OWNER APIS
  // --------------------------------------------------------------------------

  /// Fetch floor map seat allocations
  static Future<ApiResponse<Map<String, dynamic>>> getFloorMap({
    String filter = 'all',
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/seats/floor-map?filter=$filter');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch members list
  static Future<ApiResponse<Map<String, dynamic>>> getMembers({
    int page = 0,
    int size = 50,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members?page=$page&size=$size');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Search student by mobile number for library admission
  static Future<ApiResponse<Map<String, dynamic>>> searchStudentByPhone(String phone) async {
    try {
      final token = await AuthStorage.getToken();
      final clean = phone.replaceAll(RegExp(r'\D'), '');
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/search-student?phone=$clean');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(success: false, message: json['message']?.toString() ?? 'Student lookup failed');
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Quick register a student by owner during walk-in admission
  static Future<ApiResponse<Map<String, dynamic>>> quickRegisterStudent({
    required String fullName,
    required String mobile,
    String? examCategory,
    String? gender,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/quick-register');
      final body = jsonEncode({
        'fullName': fullName.trim(),
        'mobile': mobile.replaceAll(RegExp(r'\D'), ''),
        if (examCategory != null && examCategory.isNotEmpty) 'examCategory': examCategory.trim(),
        if (gender != null && gender.isNotEmpty) 'gender': gender,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to register student',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Send admission request to student profile
  static Future<ApiResponse<Map<String, dynamic>>> sendAdmissionRequest({
    String? studentId,
    String? mobile,
    String? fullName,
    required String assignedSeat,
    String? seatLabel,
    String? planName,
    String? shiftTiming,
    required double monthlyFee,
    String duration = '1m',
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/send-request');
      final body = jsonEncode({
        if (studentId != null && studentId.isNotEmpty) 'studentId': studentId,
        if (mobile != null && mobile.isNotEmpty) 'mobile': mobile.replaceAll(RegExp(r'\D'), ''),
        if (fullName != null && fullName.isNotEmpty) 'fullName': fullName.trim(),
        'assignedSeat': assignedSeat,
        if (seatLabel != null && seatLabel.trim().isNotEmpty) 'seatLabel': seatLabel.trim(),
        'planName': planName ?? 'Monthly Seat',
        'shiftTiming': shiftTiming ?? 'Full Day (8:00 AM - 8:00 PM)',
        'monthlyFee': monthlyFee,
        'duration': duration,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to send admission request',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// List admission requests for owner's library
  static Future<ApiResponse<List<dynamic>>> getOwnerAdmissionRequests() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/requests');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return ApiResponse(success: true, data: list);
      } else {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return ApiResponse(success: false, message: json['message']?.toString());
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Remove or release member from owner library
  static Future<ApiResponse<Map<String, dynamic>>> removeMember(
    String studentId, {
    String action = 'REMOVE',
    String? reason,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/$studentId/remove');
      final body = jsonEncode({
        'action': action,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to remove member');
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get list of removed / ex-members with enroll-in and enroll-out dates
  static Future<ApiResponse<List<Map<String, dynamic>>>> getRemovedMembers() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/removed');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (decoded is List) {
          final list = decoded.map((e) => e as Map<String, dynamic>).toList();
          return ApiResponse(success: true, data: list);
        }
        return ApiResponse(success: true, data: []);
      } else {
        return ApiResponse(
          success: false,
          message: decoded is Map ? decoded['message']?.toString() : 'Failed to fetch removed members',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get permanent signed entrance Standee QR payload for printable library gate display
  static Future<ApiResponse<Map<String, dynamic>>> getStandeeQr() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/attendance/standee-qr');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Generate dynamic rolling 2-minute attendance QR for library owner
  static Future<ApiResponse<Map<String, dynamic>>> generateDynamicAttendanceQr() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/attendance/dynamic-qr');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get student past memberships and library leave history
  static Future<ApiResponse<List<Map<String, dynamic>>>> getStudentMembershipHistory() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/history');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (decoded is List) {
          final list = decoded.map((e) => e as Map<String, dynamic>).toList();
          return ApiResponse(success: true, data: list);
        }
        return ApiResponse(success: true, data: []);
      } else {
        return ApiResponse(
          success: false,
          message: decoded is Map ? decoded['message']?.toString() : 'Failed to fetch membership history',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Change/reallot seat for a member
  static Future<ApiResponse<Map<String, dynamic>>> changeMemberSeat({
    required String studentId,
    required int newSeatNumber,
    String? shiftTiming,
    String? seatLabel,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/$studentId/change-seat');
      final body = jsonEncode({
        'newSeatNumber': newSeatNumber,
        if (shiftTiming != null && shiftTiming.isNotEmpty) 'shiftTiming': shiftTiming,
        if (seatLabel != null && seatLabel.trim().isNotEmpty) 'seatLabel': seatLabel.trim(),
      });
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to reallot seat',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Toggle member status between ACTIVE and INACTIVE
  static Future<ApiResponse<Map<String, dynamic>>> toggleMemberStatus(String studentId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/$studentId/toggle-status');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to toggle status',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get member's detailed profile
  static Future<ApiResponse<Map<String, dynamic>>> getMemberProfile(String studentId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/$studentId/profile');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to get member profile',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  // --------------------------------------------------------------------------
  // STUDENT ADMISSION REQUESTS & SEATS APIS
  // --------------------------------------------------------------------------

  /// Get pending admission requests sent to student
  static Future<ApiResponse<List<dynamic>>> getStudentAdmissionRequests() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/requests');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return ApiResponse(success: true, data: list);
      } else {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return ApiResponse(success: false, message: json['message']?.toString());
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Accept an admission request
  static Future<ApiResponse<Map<String, dynamic>>> acceptAdmissionRequest(String requestId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/requests/$requestId/accept');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to accept admission offer',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get pending owner-initiated removal requests sent to the student
  static Future<ApiResponse<List<dynamic>>> getStudentRemovalRequests() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/removal-requests');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        return ApiResponse(success: true, data: list);
      } else {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return ApiResponse(success: false, message: json['message']?.toString());
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Student accepts library owner's removal request and vacates seat
  static Future<ApiResponse<Map<String, dynamic>>> acceptRemovalRequest(String requestId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/removal-requests/$requestId/accept');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString() ?? 'Failed to accept removal request',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Student declines library owner's removal request
  static Future<ApiResponse<Map<String, dynamic>>> rejectRemovalRequest(String requestId, {String? reason}) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/removal-requests/$requestId/reject');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({if (reason != null) 'reason': reason}),
          )
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString() ?? 'Failed to decline removal request',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Reject an admission request
  static Future<ApiResponse<Map<String, dynamic>>> rejectAdmissionRequest(String requestId, {String? reason}) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/requests/$requestId/reject');
      final body = jsonEncode({
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });

      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to reject admission offer',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get seats of a library (vacant / full + shift timing)
  static Future<ApiResponse<Map<String, dynamic>>> getLibrarySeats(String libraryId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/libraries/$libraryId/seats');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          final list = decoded;
          int occupied = 0;
          int reserved = 0;
          int available = 0;
          for (final item in list) {
            final st = (item is Map ? item['status']?.toString() : '')?.toLowerCase() ?? '';
            if (st.contains('occupied')) {
              occupied++;
            } else if (st.contains('reserved')) {
              reserved++;
            } else {
              available++;
            }
          }
          final map = <String, dynamic>{
            'totalSeats': list.length,
            'availableSeats': available,
            'occupiedSeats': occupied,
            'reservedSeats': reserved,
            'seats': list,
          };
          return ApiResponse(success: true, data: map);
        } else if (decoded is Map<String, dynamic>) {
          return ApiResponse(success: true, data: decoded);
        }
        return ApiResponse(success: true, data: {'totalSeats': 0, 'seats': []});
      } else {
        try {
          final json = jsonDecode(response.body);
          final msg = json is Map ? json['message']?.toString() : 'Failed to load seats';
          return ApiResponse(success: false, message: msg);
        } catch (_) {
          return ApiResponse(success: false, message: 'Server returned error ${response.statusCode}');
        }
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  // --------------------------------------------------------------------------
  // GOOGLE MAPS BUSINESS PROFILE & FACILITIES APIS
  // --------------------------------------------------------------------------

  /// Get owner library Google Business profile
  static Future<ApiResponse<Map<String, dynamic>>> getOwnerBusinessProfile() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/library/business-profile');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update owner library Google Business profile
  static Future<ApiResponse<Map<String, dynamic>>> updateOwnerBusinessProfile({
    String? ownerName,
    String? mobile,
    String? libraryName,
    String? branchName,
    String? address,
    String? area,
    String? city,
    String? state,
    String? pincode,
    int? totalSeats,
    double? monthlyPrice,
    List<String>? photos,
    String? googleMapsUrl,
    String? timing,
    String? operatingDays,
    String? contactPhone,
    String? contactEmail,
    String? websiteUrl,
    String? whatsappNumber,
    String? instagramUrl,
    String? facebookUrl,
    String? youtubeUrl,
    List<String>? amenities,
    String? ownerPhoto,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/library/business-profile');
      final body = jsonEncode({
        if (ownerName != null) 'ownerName': ownerName.trim(),
        if (mobile != null && mobile.isNotEmpty) 'mobile': mobile.replaceAll(RegExp(r'\D'), ''),
        if (libraryName != null) 'libraryName': libraryName.trim(),
        if (branchName != null) 'branchName': branchName.trim(),
        if (address != null) 'address': address.trim(),
        if (area != null) 'area': area.trim(),
        if (city != null) 'city': city.trim(),
        if (state != null && state.trim().isNotEmpty) 'state': state.trim(),
        if (pincode != null && pincode.trim().isNotEmpty) 'pincode': pincode.replaceAll(RegExp(r'\D'), ''),
        if (totalSeats != null) 'totalSeats': totalSeats,
        if (monthlyPrice != null) 'monthlyPrice': monthlyPrice,
        if (photos != null) 'photos': photos,
        if (googleMapsUrl != null) 'googleMapsUrl': googleMapsUrl.trim(),
        if (timing != null) 'timing': timing.trim(),
        if (operatingDays != null) 'operatingDays': operatingDays.trim(),
        if (contactPhone != null) 'contactPhone': contactPhone.trim(),
        if (contactEmail != null) 'contactEmail': contactEmail.trim(),
        if (websiteUrl != null) 'websiteUrl': websiteUrl.trim(),
        if (whatsappNumber != null) 'whatsappNumber': whatsappNumber.trim(),
        if (instagramUrl != null) 'instagramUrl': instagramUrl.trim(),
        if (facebookUrl != null) 'facebookUrl': facebookUrl.trim(),
        if (youtubeUrl != null) 'youtubeUrl': youtubeUrl.trim(),
        if (amenities != null) 'amenities': amenities,
        if (ownerPhoto != null && ownerPhoto.isNotEmpty) 'ownerPhoto': ownerPhoto.trim(),
      });

      final response = await _client
          .put(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (ownerPhoto != null && ownerPhoto.isNotEmpty) {
          await AuthStorage.saveOwnerPhoto(ownerPhoto.trim());
        }
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to update business profile',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update owner photo directly (PUT /owner/profile/photo)
  static Future<ApiResponse<Map<String, dynamic>>> updateOwnerPhoto(String photoUrl) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/profile/photo');
      final body = jsonEncode({'photoUrl': photoUrl.trim()});

      final response = await _client
          .put(uri, headers: _buildHeaders(token: token), body: body)
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await AuthStorage.saveOwnerPhoto(photoUrl.trim());
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message'] as String? ?? 'Failed to update owner photo',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Upload photo for library via camera or gallery
  static Future<ApiResponse<String>> uploadLibraryPhoto(File imageFile) =>
      _uploadImageFile('/owner/library/photos/upload', imageFile);

  /// Upload owner's custom UPI payment QR code image
  static Future<ApiResponse<String>> uploadOwnerPaymentQr(File imageFile) =>
      _uploadImageFile('/owner/payment-profile/qr-upload', imageFile);

  /// Upload student avatar via camera or gallery
  static Future<ApiResponse<String>> uploadStudentAvatar(File imageFile) =>
      _uploadImageFile('/student/profile/avatar/upload', imageFile);

  static Future<ApiResponse<String>> _uploadImageFile(String endpointPath, File imageFile) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}$endpointPath');
      final fileSize = await imageFile.length();
      if (fileSize > maxUploadBytes) {
        return ApiResponse(success: false, message: 'Photo is too large. Please choose an image under 8 MB.');
      }
      final request = http.MultipartRequest('POST', uri);

      final headers = _buildHeaders(token: token);
      headers.remove('Content-Type'); // Multipart sets boundary automatically
      request.headers.addAll(headers);

      request.files.add(await http.MultipartFile.fromPath('file', imageFile.path));

      final streamedResponse = await _client.send(request).timeout(const Duration(seconds: 25));
      final response = await http.Response.fromStream(streamedResponse);
      final json = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode >= 200 && response.statusCode < 300 && json['url'] != null) {
        String url = json['url'].toString();
        if (url.startsWith('/')) {
          url = '${ApiConfig.baseUrl.replaceAll('/api/v1', '')}$url';
        }
        return ApiResponse(success: true, data: url);
      } else {
        return ApiResponse(success: false, message: json['message']?.toString() ?? 'Upload failed');
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e, 'Photo upload failed'));
    }
  }

  /// Get public/student library Google Business profile by ID
  static Future<ApiResponse<Map<String, dynamic>>> getPublicLibraryDetails(String libraryId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/libraries/$libraryId');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get student's active enrolled library details
  static Future<ApiResponse<Map<String, dynamic>>> getActiveLibraryDetails() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/active-library');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get fee collection summary and list of all fee receipts
  static Future<ApiResponse<Map<String, dynamic>>> getOwnerCollections() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/collections');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      } else {
        return ApiResponse(
          success: false,
          code: json['code'] as String?,
          message: json['message']?.toString(),
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Record offline fee collection from student
  static Future<ApiResponse<Map<String, dynamic>>> recordFeeCollection({
    required String studentId,
    String? membershipId,
    required num originalAmount,
    required num collectedAmount,
    required String collectionDate, // 'YYYY-MM-DD'
    String paymentMode = 'CASH',
    String? remarks,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/collections');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'studentId': studentId,
              if (membershipId != null) 'membershipId': membershipId,
              'originalAmount': originalAmount,
              'collectedAmount': collectedAmount,
              'collectionDate': collectionDate,
              'paymentMode': paymentMode,
              if (remarks != null && remarks.isNotEmpty) 'remarks': remarks,
            }),
          )
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ApiResponse(success: true, data: json['data'] as Map<String, dynamic>? ?? json, message: json['message']?.toString() ?? 'Fee collection recorded successfully');
      } else {
        return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to record collection');
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update fee collection amount and date only
  static Future<ApiResponse<Map<String, dynamic>>> updateFeeCollection(
    String collectionId, {
    required num collectedAmount,
    required String collectionDate, // 'YYYY-MM-DD'
    String? remarks,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/collections/$collectionId');
      final response = await _client
          .put(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'collectedAmount': collectedAmount,
              'collectionDate': collectionDate,
              if (remarks != null && remarks.isNotEmpty) 'remarks': remarks,
            }),
          )
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json['data'] as Map<String, dynamic>? ?? json, message: json['message']?.toString() ?? 'Fee collection updated successfully');
      } else {
        return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to update collection');
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch user's real in-app notifications & unread count
  static Future<ApiResponse<Map<String, dynamic>>> getNotifications({
    int limit = 30,
    int offset = 0,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/notifications?limit=$limit&offset=$offset');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final data = json['data'] as Map<String, dynamic>? ?? json;
        return ApiResponse(success: true, data: data);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to load notifications',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Mark a single notification as read
  static Future<ApiResponse<Map<String, dynamic>>> markNotificationRead(String notificationId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/notifications/$notificationId/read');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final data = json['data'] as Map<String, dynamic>? ?? json;
        return ApiResponse(success: true, data: data);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to update notification',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Mark all notifications as read
  static Future<ApiResponse<Map<String, dynamic>>> markAllNotificationsRead() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/notifications/read-all');
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final data = json['data'] as Map<String, dynamic>? ?? json;
        return ApiResponse(success: true, data: data);
      } else {
        return ApiResponse(
          success: false,
          message: json['message']?.toString() ?? 'Failed to mark notifications read',
        );
      }
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get public active plans for a library
  static Future<ApiResponse<List<Map<String, dynamic>>>> getLibraryPlans(String libraryId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/libraries/$libraryId/plans');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final raw = (json['plans'] ?? json['data'] ?? const []) as List<dynamic>;
        return ApiResponse(
          success: true,
          data: raw.whereType<Map<String, dynamic>>().toList(),
        );
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to fetch plans',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get all plans configured by the authenticated owner (active + paused)
  static Future<ApiResponse<List<Map<String, dynamic>>>> getOwnerPlans() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/plans');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final raw = (json['plans'] ?? json['data'] ?? const []) as List<dynamic>;
        return ApiResponse(
          success: true,
          data: raw.whereType<Map<String, dynamic>>().toList(),
        );
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to load plans',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Create a custom membership/shift plan for the authenticated owner's library
  static Future<ApiResponse<Map<String, dynamic>>> createOwnerPlan({
    required String name,
    String? description,
    required String shiftTiming,
    required double price1m,
    double? price3m,
    double? price6m,
    bool hasLocker = false,
    bool hasReservedSeat = true,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/plans');
      final body = <String, dynamic>{
        'name': name.trim(),
        if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
        'shiftTiming': shiftTiming.trim(),
        'price1m': price1m,
        if (price3m != null) 'price3m': price3m,
        if (price6m != null) 'price6m': price6m,
        'hasLocker': hasLocker,
        'hasReservedSeat': hasReservedSeat,
      };
      final response = await _client
          .post(uri, headers: _buildHeaders(token: token), body: jsonEncode(body))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to create plan',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Update an existing membership/shift plan for the authenticated owner's library
  static Future<ApiResponse<Map<String, dynamic>>> updateOwnerPlan(
    String planId, {
    String? name,
    String? description,
    String? shiftTiming,
    double? price1m,
    double? price3m,
    double? price6m,
    bool? hasLocker,
    bool? hasReservedSeat,
    bool? isActive,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/plans/$planId');
      final body = <String, dynamic>{
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (shiftTiming != null) 'shiftTiming': shiftTiming.trim(),
        if (price1m != null) 'price1m': price1m,
        if (price3m != null) 'price3m': price3m,
        if (price6m != null) 'price6m': price6m,
        if (hasLocker != null) 'hasLocker': hasLocker,
        if (hasReservedSeat != null) 'hasReservedSeat': hasReservedSeat,
        if (isActive != null) 'isActive': isActive,
      };
      final response = await _client
          .put(uri, headers: _buildHeaders(token: token), body: jsonEncode(body))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to update plan',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Soft-deactivate a plan for the authenticated owner's library
  static Future<ApiResponse<Map<String, dynamic>>> deleteOwnerPlan(String planId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/plans/$planId');
      final response = await _client
          .delete(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to deactivate plan',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Request or complete student membership renewal
  static Future<ApiResponse<Map<String, dynamic>>> renewMembership({
    required String duration, // '1m' | '3m' | '6m'
    String paymentMethod = 'UPI_QR', // 'UPI_QR' | 'CASH'
    num? amountPaid,
    String? planId,
    String? idempotencyKey,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/membership/renew');
      final headers = _buildHeaders(token: token);
      if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
        headers['Idempotency-Key'] = idempotencyKey;
      }
      final body = <String, dynamic>{
        'duration': duration,
        'paymentMethod': paymentMethod,
        if (amountPaid != null) 'amountPaid': amountPaid,
        if (planId != null && planId.isNotEmpty) 'planId': planId,
      };
      final response = await _client
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = json['data'] as Map<String, dynamic>? ?? json;
        return ApiResponse(
          success: true,
          data: data,
          message: json['message']?.toString(),
        );
      }
      return ApiResponse(
        success: false,
        code: json['code']?.toString(),
        message: json['message']?.toString() ?? 'Failed to process renewal',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch student invoices
  static Future<ApiResponse<List<Map<String, dynamic>>>> getStudentInvoices() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/invoices');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map<String, dynamic> ? (decoded['data'] ?? decoded['invoices'] ?? const []) as List : const []);
        return ApiResponse(
          success: true,
          data: list.whereType<Map<String, dynamic>>().toList(),
        );
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to fetch invoices',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch single student invoice details including UPI intent link
  static Future<ApiResponse<Map<String, dynamic>>> getStudentInvoiceDetail(String invoiceId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/invoices/$invoiceId');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final data = json['data'] as Map<String, dynamic>? ?? json;
        return ApiResponse(success: true, data: data);
      }
      return ApiResponse(
        success: false,
        message: json['message']?.toString() ?? 'Failed to fetch invoice details',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch dynamic owner UPI QR PNG bytes for an invoice
  static Future<ApiResponse<Uint8List>> getInvoiceUpiQrBytes(String invoiceId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/invoices/$invoiceId/upi-qr');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: response.bodyBytes);
      }
      String msg = 'Owner UPI QR is not configured yet';
      try {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        msg = json['message']?.toString() ?? msg;
      } catch (_) {}
      return ApiResponse(success: false, message: msg);
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Fetch owner UPI ID & QR payment profile
  static Future<ApiResponse<Map<String, dynamic>>> getOwnerPaymentProfile() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/payment-profile');
      final response = await _client.get(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json['data'] as Map<String, dynamic>? ?? json);
      }
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to load payment profile');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Save owner UPI ID, payee name, and uploaded QR image URL
  static Future<ApiResponse<Map<String, dynamic>>> updateOwnerPaymentProfile({
    String? upiId,
    String? payeeName,
    String? customQrImageUrl,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/payment-profile');
      final response = await _client
          .put(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'upiId': upiId?.trim() ?? '',
              if (payeeName != null) 'payeeName': payeeName.trim(),
              'customQrImageUrl': customQrImageUrl?.trim(),
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(
          success: true,
          data: json['data'] as Map<String, dynamic>? ?? json,
          message: 'Payment profile saved successfully',
        );
      }
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to save payment profile');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// List student-submitted UPI/Cash payment verification requests for owner
  static Future<ApiResponse<List<Map<String, dynamic>>>> getOwnerPaymentRequests({String status = 'ALL'}) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/payment-requests?status=$status');
      final response = await _client.get(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map<String, dynamic> ? (decoded['data'] ?? const []) as List : const []);
        return ApiResponse(success: true, data: list.whereType<Map<String, dynamic>>().toList());
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to load payment requests');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Approve student payment request -> marks PAID & adds to Fee Collections
  static Future<ApiResponse<Map<String, dynamic>>> approveOwnerPaymentRequest(String requestId) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/payment-requests/$requestId/approve');
      final response = await _client.post(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to approve payment');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Reject student payment request -> notifies student to contact or resend
  static Future<ApiResponse<Map<String, dynamic>>> rejectOwnerPaymentRequest(String requestId, {String? reason}) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/payment-requests/$requestId/reject');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to reject payment');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get enrolled library owner's UPI ID and uploaded QR code (enrolled students only)
  static Future<ApiResponse<Map<String, dynamic>>> getStudentLibraryPaymentProfile() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/library-payment-profile');
      final response = await _client.get(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json['data'] as Map<String, dynamic>? ?? json);
      }
      return ApiResponse(success: false, code: json['code']?.toString(), message: json['message']?.toString());
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// List student's submitted UPI/Cash payment verification requests
  static Future<ApiResponse<List<Map<String, dynamic>>>> getStudentPaymentRequests() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/payment-requests');
      final response = await _client.get(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final list = decoded is List
            ? decoded
            : (decoded is Map<String, dynamic> ? (decoded['data'] ?? const []) as List : const []);
        return ApiResponse(success: true, data: list.whereType<Map<String, dynamic>>().toList());
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to fetch payment requests');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Submit paid amount via UPI or Cash to enrolled library owner for confirmation
  static Future<ApiResponse<Map<String, dynamic>>> submitStudentPaymentRequest({
    required num amount,
    required String paymentMode, // 'UPI' | 'CASH'
    String? referenceNote,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/payment-requests');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'amount': amount,
              'paymentMode': paymentMode,
              if (referenceNote != null && referenceNote.trim().isNotEmpty)
                'referenceNote': referenceNote.trim(),
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 || response.statusCode == 201) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(success: false, message: json['message']?.toString() ?? 'Failed to send payment request');
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  // --------------------------------------------------------------------------
  // OWNER SUBSCRIPTION & RAZORPAY BILLING APIS
  // --------------------------------------------------------------------------

  /// Fetch owner subscription status, member limit, catalog, and payment history
  static Future<ApiResponse<Map<String, dynamic>>> getOwnerSubscription() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/subscription');
      final response = await _client.get(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Failed to fetch subscription',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Validate a discount coupon against a selected plan
  static Future<ApiResponse<Map<String, dynamic>>> validateSubscriptionCoupon({
    required String planCode,
    int? seatCount,
    required String couponCode,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/subscription/validate-coupon');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'planCode': planCode,
              if (seatCount != null) 'seatCount': seatCount,
              'couponCode': couponCode.trim().toUpperCase(),
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Invalid coupon code',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Create Razorpay order or auto-debit subscription checkout
  static Future<ApiResponse<Map<String, dynamic>>> createSubscriptionCheckout({
    required String planCode,
    int? seatCount,
    String? couponCode,
    bool enableAutoDebit = true,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/subscription/checkout');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'planCode': planCode,
              if (seatCount != null) 'seatCount': seatCount,
              if (couponCode != null && couponCode.trim().isNotEmpty)
                'couponCode': couponCode.trim().toUpperCase(),
              'enableAutoDebit': enableAutoDebit,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Failed to initialize checkout',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Verify Razorpay payment signature (or sandbox test payment) and activate subscription
  static Future<ApiResponse<Map<String, dynamic>>> verifySubscriptionPayment({
    required String paymentRecordId,
    String? razorpayPaymentId,
    String? razorpayOrderId,
    String? razorpaySubscriptionId,
    String? razorpaySignature,
    bool? sandboxApproved,
    String? paymentMethod,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/subscription/verify');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'paymentRecordId': paymentRecordId,
              if (razorpayPaymentId != null) 'razorpayPaymentId': razorpayPaymentId,
              if (razorpayOrderId != null) 'razorpayOrderId': razorpayOrderId,
              if (razorpaySubscriptionId != null) 'razorpaySubscriptionId': razorpaySubscriptionId,
              if (razorpaySignature != null) 'razorpaySignature': razorpaySignature,
              if (sandboxApproved != null) 'sandboxApproved': sandboxApproved,
              if (paymentMethod != null) 'paymentMethod': paymentMethod,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Payment verification failed',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Cancel recurring auto-debit mandate
  static Future<ApiResponse<Map<String, dynamic>>> cancelSubscriptionAutopay() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/subscription/cancel-autopay');
      final response = await _client.post(uri, headers: _buildHeaders(token: token)).timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json, message: json['message']?.toString());
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Could not cancel auto-debit',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Get sent announcements / notices for the authenticated owner's library
  static Future<ApiResponse<List<Map<String, dynamic>>>> getOwnerAnnouncements() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/announcements');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final raw = (json['announcements'] as List?) ?? const [];
        return ApiResponse(
          success: true,
          data: raw.whereType<Map<String, dynamic>>().toList(),
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Could not load notices',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Broadcast a notice / announcement to all active students in the owner's library
  static Future<ApiResponse<Map<String, dynamic>>> sendOwnerAnnouncement({
    required String title,
    required String message,
  }) async {
    final cleanTitle = title.trim();
    final cleanMsg = message.trim();
    if (cleanTitle.length < 3 || cleanMsg.length < 5) {
      return ApiResponse(
        success: false,
        code: 'INVALID_ANNOUNCEMENT',
        message: 'Enter a notice title (min 3 chars) and message (min 5 chars).',
      );
    }
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/announcements');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'title': cleanTitle,
              'message': cleanMsg,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(
          success: true,
          data: json,
          message: json['message']?.toString() ?? 'Notice sent to students',
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Failed to send notice',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Student initiates an admission / seat request from Explore (POST /student/memberships/request-join)
  static Future<ApiResponse<Map<String, dynamic>>> studentRequestLibraryJoin({
    required String libraryId,
    int? seatNumber,
    String? planId,
    String? planName,
    String? shiftTiming,
    String durationType = '1m',
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/student/memberships/request-join');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              'libraryId': libraryId,
              if (seatNumber != null && seatNumber > 0) 'seatNumber': seatNumber,
              if (planId != null && planId.isNotEmpty) 'planId': planId,
              if (planName != null && planName.isNotEmpty) 'planName': planName,
              if (shiftTiming != null && shiftTiming.isNotEmpty) 'shiftTiming': shiftTiming,
              'durationType': durationType,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(
          success: true,
          data: json,
          message: json['message']?.toString() ?? 'Admission request sent to library owner',
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Could not submit admission request',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Owner approves an incoming student join request and assigns a seat (POST /owner/members/requests/{id}/approve)
  static Future<ApiResponse<Map<String, dynamic>>> approveStudentJoinRequest(
    String requestId, {
    String? assignedSeat,
    String? lockerNumber,
    String? seatLabel,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/requests/$requestId/approve');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              if (assignedSeat != null && assignedSeat.isNotEmpty) 'assignedSeat': assignedSeat,
              if (lockerNumber != null && lockerNumber.isNotEmpty) 'lockerNumber': lockerNumber,
              if (seatLabel != null && seatLabel.trim().isNotEmpty) 'seatLabel': seatLabel.trim(),
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(
          success: true,
          data: json,
          message: json['message']?.toString() ?? 'Admission request approved',
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Could not approve request',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Owner declines an incoming student join request (POST /owner/members/requests/{id}/reject)
  static Future<ApiResponse<Map<String, dynamic>>> rejectStudentJoinRequest(
    String requestId, {
    String? reason,
  }) async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/owner/members/requests/$requestId/reject');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({
              if (reason != null && reason.isNotEmpty) 'reason': reason,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(
          success: true,
          data: json,
          message: json['message']?.toString() ?? 'Request declined',
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        message: json['message']?.toString() ?? 'Could not decline request',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Logout from backend session and device credentials
  static Future<void> logout() async {
    try {
      final token = await AuthStorage.getToken();
      if (token != null) {
        final uri = Uri.parse('${ApiConfig.baseUrl}/auth/logout');
        await _client.post(uri, headers: _buildHeaders(token: token)).timeout(const Duration(seconds: 4));
      }
    } catch (_) {}
    try {
      await GoogleAuthService.signOut();
    } catch (_) {}
    await AuthStorage.clearSession();
  }

  /// Check if authenticated user is eligible to delete their account (GET /auth/delete-account/eligibility)
  static Future<ApiResponse<Map<String, dynamic>>> checkDeleteAccountEligibility() async {
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/delete-account/eligibility');
      final response = await _client
          .get(uri, headers: _buildHeaders(token: token))
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ApiResponse(success: true, data: json);
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        data: json,
        message: json['message']?.toString() ?? 'Could not check account deletion eligibility.',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }

  /// Permanently delete authenticated user account with mandatory reason (POST /auth/delete-account)
  static Future<ApiResponse<Map<String, dynamic>>> deleteAccount({
    required String reason,
  }) async {
    final trimmed = reason.trim();
    if (trimmed.length < 3) {
      return ApiResponse(
        success: false,
        code: 'DELETE_REASON_REQUIRED',
        message: 'Please tell us why you are deleting your account (minimum 3 characters).',
      );
    }
    try {
      final token = await AuthStorage.getToken();
      final uri = Uri.parse('${ApiConfig.baseUrl}/auth/delete-account');
      final response = await _client
          .post(
            uri,
            headers: _buildHeaders(token: token),
            body: jsonEncode({'reason': trimmed}),
          )
          .timeout(_timeout);
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300) {
        try {
          await GoogleAuthService.signOut();
        } catch (_) {}
        await AuthStorage.clearSession();
        return ApiResponse(
          success: true,
          data: json,
          message: json['message']?.toString() ?? 'Account deleted permanently.',
        );
      }
      return ApiResponse(
        success: false,
        code: json['code'] as String?,
        data: json,
        message: json['message']?.toString() ?? 'Could not delete account.',
      );
    } catch (e) {
      return ApiResponse(success: false, message: _formatNetworkError(e));
    }
  }
}
