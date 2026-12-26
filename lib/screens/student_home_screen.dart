import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/app_models.dart';
import '../models/library_business_model.dart';
import '../models/library_facilities.dart';
import '../models/library_plan.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/indian_states.dart';
import '../widgets/brand_logo.dart';
import '../widgets/custom_button.dart';
import '../widgets/common_widgets.dart';
import '../widgets/double_back_exit_scope.dart';
import '../widgets/delete_account_sheet.dart';
import '../widgets/notifications_sheet.dart';
import '../widgets/password_reset_sheet.dart';
import '../widgets/payment_verification_widgets.dart';
import '../widgets/student_invoices_sheet.dart';
import '../utils/app_haptics.dart';
import 'library_details_screen.dart';

class StudentHomeScreen extends StatefulWidget {
  final VoidCallback onLogout;
  final Function(String time, String type)? onAttendanceMarked;

  const StudentHomeScreen({
    super.key,
    required this.onLogout,
    this.onAttendanceMarked,
  });

  @override
  State<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends State<StudentHomeScreen> with WidgetsBindingObserver {
  StudentTab _activeTab = StudentTab.home;
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  final TextEditingController _exploreSearchController = TextEditingController();

  // Real Student Profile State
  String _studentName = 'Student Member';
  String _studentPhone = '';
  String? _studentPhotoUrl;
  String _examCategory = '';
  String _emergencyContact = '';
  String _gender = '';
  String _studentCode = '';
  String _studentAddress = '';
  String _studentCity = '';
  String _studentState = '';
  String _studentPincode = '';
  double? _studentLat;
  double? _studentLng;
  String _activeLibrary = 'Not enrolled';
  LibraryBusinessModel? _activeLibraryModel;
  Map<String, dynamic>? _exploreRecommended;
  List<Map<String, dynamic>> _exploreNearby = [];
  List<Map<String, dynamic>> _exploreFallback = [];
  String? _exploreEmptyMessage;
  bool _isLoadingExplore = false;

  // Real Geo-Location & Filter State for Explore
  double? _detectedLat;
  double? _detectedLng;
  String? _detectedState;
  String? _detectedCity;
  String? _selectedExploreState;
  String _selectedExplorePincode = '';
  String _exploreMode = 'ALL'; // 'STATE' | 'NEAR_ME' | 'ALL'
  bool _geoInitialized = false;
  bool _isDetectingGeo = false;

  // Real Pending Admission Requests & Bookings State
  List<Map<String, dynamic>> _pendingAdmissionRequests = [];
  List<Map<String, dynamic>> _pendingRemovalRequests = [];
  List<Map<String, dynamic>> _membershipHistory = [];
  bool _loadingPendingRequests = false;
  Map<String, dynamic>? _activeMembershipData;
  Map<String, dynamic>? _activeLibraryData;
  bool _hasActiveMembership = false;
  int _unreadNotifications = 0;
  Map<String, dynamic>? _enrolledOwnerPaymentProfile;
  List<Map<String, dynamic>> _studentPaymentRequests = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.inboxRefreshTick.addListener(_onInboxRefreshTick);
    _initDefaultCalendarAndWeekly();
    _loadStudentProfileData();
    _initExploreGeoAndLoad();
    _loadStudentRequestsAndBookings();
    _loadAttendanceAndProductivity();
    _loadUnreadNotificationsCount();
  }

  @override
  void dispose() {
    NotificationService.instance.inboxRefreshTick.removeListener(_onInboxRefreshTick);
    _sessionTicker?.cancel();
    _scrollController.dispose();
    _exploreSearchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Switches the active bottom tab and resets scroll offset so new tabs start at the top.
  void _switchTab(StudentTab tab) {
    if (_activeTab != tab) {
      setState(() => _activeTab = tab);
    }
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _onInboxRefreshTick() {
    _loadUnreadNotificationsCount();
    _loadStudentPaymentData();
    _loadStudentRequestsAndBookings();
  }

  Future<void> _loadStudentPaymentData() async {
    try {
      final profRes = await ApiService.getStudentLibraryPaymentProfile();
      final reqRes = await ApiService.getStudentPaymentRequests();
      if (!mounted) return;
      setState(() {
        if (profRes.success && profRes.data != null) {
          _enrolledOwnerPaymentProfile = profRes.data;
        } else if (profRes.code == 'NO_ACTIVE_MEMBERSHIP') {
          _enrolledOwnerPaymentProfile = null;
        }
        if (reqRes.success && reqRes.data != null) {
          _studentPaymentRequests = reqRes.data!;
        }
      });
    } catch (_) {}
  }

  Future<void> _loadUnreadNotificationsCount() async {
    try {
      final res = await ApiService.getNotifications(limit: 1);
      if (res.success && res.data != null && mounted) {
        final unread = (res.data!['unreadCount'] as num?)?.toInt() ?? 0;
        if (unread != _unreadNotifications) {
          setState(() => _unreadNotifications = unread);
        }
      }
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadStudentRequestsAndBookings();
      _loadStudentProfileData();
      _loadAttendanceAndProductivity();
      _loadUnreadNotificationsCount();
    }
  }

  Future<void> _loadStudentRequestsAndBookings() async {
    if (!mounted) return;
    setState(() => _loadingPendingRequests = true);
    try {
      final reqRes = await ApiService.getStudentAdmissionRequests();
      if (reqRes.success && reqRes.data != null && mounted) {
        setState(() {
          _pendingAdmissionRequests = reqRes.data!
              .where((r) => r is Map<String, dynamic> && r['status'] == 'PENDING')
              .map((r) => r as Map<String, dynamic>)
              .toList();
        });
      }
    } catch (_) {}

    try {
      final remRes = await ApiService.getStudentRemovalRequests();
      if (remRes.success && remRes.data != null && mounted) {
        setState(() {
          _pendingRemovalRequests = remRes.data!
              .where((r) => r is Map<String, dynamic> && r['status'] == 'PENDING')
              .map((r) => r as Map<String, dynamic>)
              .toList();
        });
      }
    } catch (_) {}

    try {
      final histRes = await ApiService.getStudentMembershipHistory();
      if (histRes.success && histRes.data != null && mounted) {
        setState(() {
          _membershipHistory = histRes.data!;
        });
      }
    } catch (_) {}

    try {
      final dashRes = await ApiService.getStudentDashboard();
      if (dashRes.success && dashRes.data != null && mounted) {
        final d = dashRes.data!;
        final mem = d['membership'] as Map<String, dynamic>?;
        final lib = (d['activeLibrary'] ?? d['library']) as Map<String, dynamic>?;
        final att = d['attendance'] as Map<String, dynamic>?;

        if (att != null) {
          final checkedIn = att['isCheckedIn'] == true;
          final isoStr = att['checkInIso']?.toString();
          final parsedIso = (isoStr != null && isoStr.isNotEmpty) ? DateTime.tryParse(isoStr) : null;
          final todayMins = (att['todayStudyMinutes'] as num?)?.toInt() ?? 0;
          setState(() {
            _isCheckedIn = checkedIn;
            if (att['checkInTime'] != null && att['checkInTime'].toString().isNotEmpty) {
              _checkInTime = att['checkInTime'].toString();
            }
            _todayStudyMinutes = todayMins;
            _activeSessionStart = checkedIn ? (parsedIso ?? _activeSessionStart) : null;
          });
          _syncSessionTicker();
        }

        if (mem != null && lib != null) {
          setState(() {
            _hasActiveMembership = true;
            _activeMembershipData = mem;
            _activeLibraryData = lib;
            _planValidityDate = mem['validTill']?.toString() ?? _planValidityDate;
            if (mem['daysRemaining'] != null) {
              _planDaysLeft = (mem['daysRemaining'] as num).toInt();
            }
            final seat = mem['seatLabel'] ?? 'Desk';
            _activeLibrary = '${lib['name'] ?? "Study Hub"} ($seat)';
          });
          _loadStudentPaymentData();
        } else {
          setState(() {
            _hasActiveMembership = false;
            _activeMembershipData = null;
            _activeLibraryData = null;
            _activeLibrary = 'Not enrolled';
            _enrolledOwnerPaymentProfile = null;
          });
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _loadingPendingRequests = false);
    }
  }

  Future<void> _acceptAdmissionRequest(String requestId) async {
    final res = await ApiService.acceptAdmissionRequest(requestId);
    if (res.success) {
      _showToast('Admission Accepted! 🎉', 'Welcome to ${res.data?['libraryName'] ?? "your library"}!');
      await _loadStudentRequestsAndBookings();
      await _loadStudentProfileData();
    } else {
      _showToast('Failed to Accept', res.message ?? 'Please try again');
    }
  }

  Future<void> _rejectAdmissionRequest(String requestId) async {
    final res = await ApiService.rejectAdmissionRequest(requestId, reason: 'Declined by student');
    if (res.success) {
      _showToast('Request Declined', 'Admission offer was declined.');
      await _loadStudentRequestsAndBookings();
    } else {
      _showToast('Failed to Decline', res.message ?? 'Please try again');
    }
  }

  Future<void> _acceptRemovalRequest(String requestId, String libraryName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.logout_rounded, color: AppColors.rose600),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Accept Membership Removal?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: Text(
          'Accept the removal request from $libraryName?\n\nYour allotted seat will be vacated and your active membership will end. You will then be able to join another library or delete your account.',
          style: const TextStyle(fontSize: 13, height: 1.45, color: AppColors.slate700),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.rose600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Accept & Leave', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await ApiService.acceptRemovalRequest(requestId);
    if (res.success) {
      _showToast('Membership Removed', res.data?['message']?.toString() ?? 'You have left $libraryName.');
      await _loadStudentRequestsAndBookings();
      await _loadStudentProfileData();
    } else {
      _showToast('Failed to Remove Membership', res.message ?? 'Please try again');
    }
  }

  Future<void> _rejectRemovalRequest(String requestId) async {
    final res = await ApiService.rejectRemovalRequest(requestId, reason: 'Declined by student');
    if (res.success) {
      _showToast('Removal Declined', 'You declined the membership removal request.');
      await _loadStudentRequestsAndBookings();
    } else {
      _showToast('Failed to Decline', res.message ?? 'Please try again');
    }
  }

  Future<void> _initExploreGeoAndLoad({
    bool promptLocation = false,
    bool autoSelectState = true,
  }) async {
    if (_isDetectingGeo) return;
    if (!mounted) return;
    setState(() => _isDetectingGeo = true);

    try {
      final place = await LocationService.getCurrentPlace(promptIfNeeded: promptLocation);
      if (!mounted) return;
      if (place != null) {
        _detectedLat = place.latitude;
        _detectedLng = place.longitude;
        _detectedState = place.state;
        _detectedCity = place.city;
        if (autoSelectState &&
            (_selectedExploreState == null || _selectedExploreState!.isEmpty) &&
            place.state != null &&
            place.state!.isNotEmpty) {
          _selectedExploreState = place.state;
          _exploreMode = 'STATE';
        }
      } else {
        // Fallback to student's saved signup/profile address when GPS is unavailable
        if (_studentState.isEmpty && _studentPincode.isEmpty && _studentLat == null) {
          final stored = await AuthStorage.getStoredProfile();
          if (mounted) {
            _studentAddress = stored['studentAddress']?.toString().trim() ?? '';
            _studentCity = stored['studentCity']?.toString().trim() ?? '';
            _studentState = stored['studentState']?.toString().trim() ?? '';
            _studentPincode = stored['studentPincode']?.toString().trim() ?? '';
            _studentLat = stored['studentLat'] as double?;
            _studentLng = stored['studentLng'] as double?;
          }
        }
        _detectedLat ??= _studentLat;
        _detectedLng ??= _studentLng;
        if (_detectedCity == null || _detectedCity!.isEmpty) {
          _detectedCity = _studentCity.isNotEmpty ? _studentCity : null;
        }
        if (_detectedState == null || _detectedState!.isEmpty) {
          _detectedState = _studentState.isNotEmpty ? _studentState : null;
        }
        if (autoSelectState &&
            (_selectedExploreState == null || _selectedExploreState!.isEmpty) &&
            _studentState.isNotEmpty) {
          _selectedExploreState = _studentState;
          _exploreMode = 'STATE';
        }
      }
      _geoInitialized = true;
    } catch (_) {
      _geoInitialized = true;
    } finally {
      if (mounted) {
        setState(() => _isDetectingGeo = false);
      }
    }

    await _fetchExploreLibraries();
  }

  Future<void> _fetchExploreLibraries([String? overrideQuery]) async {
    final queryText = (overrideQuery ?? _searchQuery).trim();
    if (mounted) {
      setState(() => _isLoadingExplore = true);
    }
    try {
      final effLat = _detectedLat ?? _studentLat;
      final effLng = _detectedLng ?? _studentLng;
      final stateToSend = _exploreMode == 'ALL'
          ? null
          : (_exploreMode == 'NEAR_ME'
              ? ((effLat == null && _studentCity.isEmpty && _studentPincode.isEmpty && _studentState.isNotEmpty)
                  ? _studentState
                  : null)
              : (_selectedExploreState != null && _selectedExploreState!.trim().isNotEmpty
                  ? _selectedExploreState!.trim()
                  : null));
      final cityToSend = (_exploreMode == 'NEAR_ME' && effLat == null && _studentCity.isNotEmpty)
          ? _studentCity
          : null;
      final pincodeToSend = _selectedExplorePincode.trim().isNotEmpty
          ? _selectedExplorePincode.trim()
          : (_exploreMode == 'NEAR_ME' && effLat == null && _studentPincode.isNotEmpty ? _studentPincode : null);

      final res = await ApiService.exploreLibraries(
        query: queryText.isEmpty ? null : queryText,
        city: cityToSend,
        state: stateToSend,
        pincode: pincodeToSend,
        mode: _exploreMode,
        lat: effLat,
        lng: effLng,
      );
      if (res.success && res.data != null && mounted) {
        final d = res.data!;
        final rec = d['recommended'] as Map<String, dynamic>?;
        final list = (d['nearby'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            [];
        final fallback = (d['fallbackRecommendations'] as List?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            [];
        setState(() {
          _exploreRecommended = rec;
          _exploreNearby = list;
          _exploreFallback = fallback;
          _exploreEmptyMessage = d['message']?.toString();
          _isLoadingExplore = false;
        });
      } else if (mounted) {
        setState(() => _isLoadingExplore = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingExplore = false);
    }
  }

  List<String> _resolveAmenityLabels(dynamic rawAmenities) {
    if (rawAmenities is! List || rawAmenities.isEmpty) return const [];
    final out = <String>[];
    for (final raw in rawAmenities) {
      final id = raw.toString().trim();
      if (id.isEmpty) continue;
      final match = LibraryFacilitiesCatalog.all.where((f) => f.id == id);
      if (match.isNotEmpty) {
        final shortName = match.first.name
            .replaceAll('High-Speed ', '')
            .replaceAll('Individual ', '');
        out.add(shortName);
      } else {
        out.add(id.replaceAll('_', ' '));
      }
      if (out.length >= 4) break;
    }
    return out;
  }

  void _openExploreFilterModal() {
    String? tempState = _selectedExploreState;
    final pinCtrl = TextEditingController(text: _selectedExplorePincode);
    String? pinError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setFilterState) {
          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FILTER LIBRARIES',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: AppColors.orange500,
                              letterSpacing: 1,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Filter by State & Pincode',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: AppColors.slate900,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded, color: AppColors.slate400),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DropdownFieldWidget(
                    label: '1. SELECT STATE / UT',
                    hint: 'All States (India)',
                    value: (tempState != null && IndianStates.all.contains(tempState))
                        ? tempState
                        : null,
                    items: const ['All States', ...IndianStates.all],
                    onChanged: (val) {
                      setFilterState(() {
                        tempState = (val == null || val == 'All States') ? null : val;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  FormFieldWidget(
                    label: '2. ENTER PINCODE (OPTIONAL)',
                    placeholder: 'e.g. 800001',
                    controller: pinCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    errorText: pinError,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) {
                      if (pinError != null) setFilterState(() => pinError = null);
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            setState(() {
                              _selectedExploreState = _detectedState;
                              _selectedExplorePincode = '';
                              _exploreMode = (_detectedState != null && _detectedState!.isNotEmpty)
                                  ? 'STATE'
                                  : 'ALL';
                            });
                            _fetchExploreLibraries();
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            side: const BorderSide(color: AppColors.slate300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          child: const Text(
                            'Reset',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.slate700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: CustomButton(
                          label: 'Search Libraries',
                          leading: const Icon(Icons.search_rounded, size: 18),
                          onPressed: () {
                            final pin = pinCtrl.text.trim();
                            if (pin.isNotEmpty && pin.length != 6) {
                              setFilterState(() => pinError = 'Enter valid 6-digit pincode');
                              return;
                            }
                            Navigator.of(ctx).pop();
                            setState(() {
                              _selectedExploreState = tempState;
                              _selectedExplorePincode = pin;
                              _exploreMode = (tempState != null && tempState!.isNotEmpty)
                                  ? 'STATE'
                                  : 'ALL';
                            });
                            _fetchExploreLibraries();
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String? _resolvePhotoUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      final host = ApiConfig.baseUrl.replaceAll('/api/v1', '');
      return '$host$trimmed';
    }
    return trimmed;
  }

  Future<void> _loadStudentProfileData() async {
    final stored = await AuthStorage.getStoredProfile();
    if (mounted) {
      setState(() {
        if (stored['name'] != null && stored['name'].toString().trim().isNotEmpty) {
          _studentName = stored['name'].toString().trim();
        }
        if (stored['avatarUrl'] != null && stored['avatarUrl'].toString().trim().isNotEmpty) {
          _studentPhotoUrl = _resolvePhotoUrl(stored['avatarUrl'].toString().trim());
        } else if (stored['photoUrl'] != null && stored['photoUrl'].toString().trim().isNotEmpty) {
          _studentPhotoUrl = _resolvePhotoUrl(stored['photoUrl'].toString().trim());
        }
        if (stored['phone'] != null) {
          _studentPhone = stored['phone'].toString().trim();
        }
        if (stored['examCategory'] != null && stored['examCategory'].toString().trim().isNotEmpty) {
          _examCategory = stored['examCategory'].toString().trim();
        }
        if (stored['emergencyContact'] != null && stored['emergencyContact'].toString().trim().isNotEmpty) {
          _emergencyContact = stored['emergencyContact'].toString().trim();
        }
        if (stored['gender'] != null && stored['gender'].toString().trim().isNotEmpty) {
          final g = stored['gender'].toString().trim().toLowerCase();
          if (g == 'male') {
            _gender = 'Male';
          } else if (g == 'female') {
            _gender = 'Female';
          } else {
            _gender = 'Other';
          }
        }
        if (stored['studentCode'] != null && stored['studentCode'].toString().trim().isNotEmpty) {
          _studentCode = stored['studentCode'].toString().trim();
        }
        if (stored['studentAddress'] != null && stored['studentAddress'].toString().trim().isNotEmpty) {
          _studentAddress = stored['studentAddress'].toString().trim();
        }
        if (stored['studentCity'] != null && stored['studentCity'].toString().trim().isNotEmpty) {
          _studentCity = stored['studentCity'].toString().trim();
        }
        if (stored['studentState'] != null && stored['studentState'].toString().trim().isNotEmpty) {
          _studentState = stored['studentState'].toString().trim();
        }
        if (stored['studentPincode'] != null && stored['studentPincode'].toString().trim().isNotEmpty) {
          _studentPincode = stored['studentPincode'].toString().trim();
        }
        if (stored['studentLat'] is double) _studentLat = stored['studentLat'] as double;
        if (stored['studentLng'] is double) _studentLng = stored['studentLng'] as double;
      });
    }

    try {
      final res = await ApiService.getMe();
      if (res.success && res.data != null && mounted) {
        final user = res.data!['user'] as Map<String, dynamic>?;
        final profile = res.data!['profile'] as Map<String, dynamic>?;
        setState(() {
          if (user?['name'] != null && user!['name'].toString().trim().isNotEmpty) {
            _studentName = user['name'].toString().trim();
          }
          if (user?['avatarUrl'] != null && user!['avatarUrl'].toString().trim().isNotEmpty) {
            _studentPhotoUrl = _resolvePhotoUrl(user['avatarUrl'].toString().trim());
          } else if (user?['photoUrl'] != null && user!['photoUrl'].toString().trim().isNotEmpty) {
            _studentPhotoUrl = _resolvePhotoUrl(user['photoUrl'].toString().trim());
          } else if (user?['avatar'] != null && user!['avatar'].toString().trim().isNotEmpty) {
            _studentPhotoUrl = _resolvePhotoUrl(user['avatar'].toString().trim());
          } else if (profile?['photoUrl'] != null && profile!['photoUrl'].toString().trim().isNotEmpty) {
            _studentPhotoUrl = _resolvePhotoUrl(profile['photoUrl'].toString().trim());
          }
          if (user?['mobile'] != null) {
            _studentPhone = user!['mobile'].toString().trim();
          }
          if (profile?['examCategory'] != null && profile!['examCategory'].toString().trim().isNotEmpty) {
            _examCategory = profile['examCategory'].toString().trim();
          }
          if (profile?['emergencyContact'] != null && profile!['emergencyContact'].toString().trim().isNotEmpty) {
            _emergencyContact = profile['emergencyContact'].toString().trim();
          }
          if (profile?['gender'] != null && profile!['gender'].toString().trim().isNotEmpty) {
            final g = profile['gender'].toString().trim().toLowerCase();
            if (g == 'male') {
              _gender = 'Male';
            } else if (g == 'female') {
              _gender = 'Female';
            } else {
              _gender = 'Other';
            }
          }
          if (profile?['code'] != null && profile!['code'].toString().trim().isNotEmpty) {
            _studentCode = profile['code'].toString().trim();
          }
          if (profile?['address'] != null && profile!['address'].toString().trim().isNotEmpty) {
            _studentAddress = profile['address'].toString().trim();
          }
          if (profile?['city'] != null && profile!['city'].toString().trim().isNotEmpty) {
            _studentCity = profile['city'].toString().trim();
          }
          if (profile?['state'] != null && profile!['state'].toString().trim().isNotEmpty) {
            _studentState = profile['state'].toString().trim();
          }
          if (profile?['pincode'] != null && profile!['pincode'].toString().trim().isNotEmpty) {
            _studentPincode = profile['pincode'].toString().trim();
          }
          if (profile?['latitude'] is num) {
            _studentLat = (profile!['latitude'] as num).toDouble();
          }
          if (profile?['longitude'] is num) {
            _studentLng = (profile!['longitude'] as num).toDouble();
          }
        });
        await AuthStorage.saveStudentProfile(
          studentCode: _studentCode,
          fullName: _studentName,
          examCategory: _examCategory,
          emergencyContact: _emergencyContact,
          gender: _gender,
          address: _studentAddress.isNotEmpty ? _studentAddress : null,
          city: _studentCity.isNotEmpty ? _studentCity : null,
          state: _studentState.isNotEmpty ? _studentState : null,
          pincode: _studentPincode.isNotEmpty ? _studentPincode : null,
          latitude: _studentLat,
          longitude: _studentLng,
        );
      } else if (!res.success && mounted) {
        if (res.code == 'UNAUTHORIZED' || (res.message?.contains('Authentication required') ?? false)) {
          await AuthStorage.clearSession();
          widget.onLogout();
          return;
        }
      }
    } catch (_) {}

    try {
      final libRes = await ApiService.getActiveLibraryDetails();
      if (libRes.success && libRes.data != null && mounted) {
        setState(() {
          _activeLibraryModel = LibraryBusinessModel.fromJson(libRes.data!);
          if (_hasActiveMembership) {
            final seat = _activeMembershipData?['seatLabel'] ?? 'Desk';
            _activeLibrary = '${_activeLibraryModel!.displayName} ($seat)';
            final libId = _activeLibraryModel!.id;
            if (libId.isNotEmpty) {
              NotificationService.instance.subscribeToLibrary(libId);
            }
          }
        });
      } else if (mounted) {
        setState(() {
          _activeLibraryModel = null;
          if (!_hasActiveMembership) {
            _activeLibrary = 'Not enrolled';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _activeLibraryModel = null;
          if (!_hasActiveMembership) {
            _activeLibrary = 'Not enrolled';
          }
        });
      }
    }
  }

  String _getFirstName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isNotEmpty && parts[0].isNotEmpty) {
      return parts[0];
    }
    return 'Student';
  }

  // Interactive attendance state
  bool _isCheckedIn = false;
  String _checkInTime = '';
  int _todayStudyMinutes = 0;
  DateTime? _activeSessionStart;
  Timer? _sessionTicker;
  int _selectedCalendarDay = DateTime.now().day;

  void _syncSessionTicker() {
    if (_isCheckedIn) {
      _sessionTicker ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _sessionTicker?.cancel();
      _sessionTicker = null;
    }
  }

  String _formattedLiveStudyDuration() {
    int total = _todayStudyMinutes;
    if (_isCheckedIn && _activeSessionStart != null && total == 0) {
      total = DateTime.now().difference(_activeSessionStart!).inMinutes.clamp(0, 1440);
    } else if (_isCheckedIn && _activeSessionStart != null) {
      // Keep dashboard base synced smoothly as time advances since last fetch
      final elapsed = DateTime.now().difference(_activeSessionStart!).inMinutes;
      if (elapsed > total) total = elapsed;
    }
    final h = total ~/ 60;
    final m = total % 60;
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  // Plan State
  int _planDaysLeft = 0;
  String _planValidityDate = '';
  String _selectedPlanDuration = '1m';

  // Analytics
  int _activeBarDay = 1; // 1 = Tue (Today)

  String _scannerStage = 'aiming'; // 'aiming', 'scanning', 'success'
  bool _torchOn = false;

  // Toast
  String? _toastTitle;
  String? _toastSubtitle;

  void _showToast(String title, String subtitle) {
    setState(() {
      _toastTitle = title;
      _toastSubtitle = subtitle;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) {
        setState(() {
          _toastTitle = null;
          _toastSubtitle = null;
        });
      }
    });
  }

  Future<void> _performPunchOut() async {
    setState(() => _scannerStage = 'scanning');
    final res = await ApiService.punchOut();
    if (!mounted) return;
    if (res.success && res.data != null) {
      final timeStr = res.data!['punchOutTime']?.toString() ?? '';
      final session = res.data!['sessionDuration']?.toString();
      setState(() {
        _isCheckedIn = false;
        _activeSessionStart = null;
        _scannerStage = 'success';
      });
      _syncSessionTicker();
      widget.onAttendanceMarked?.call(timeStr, 'check-out');
      _showToast(
        'Punch Out Recorded Successfully',
        session != null && session.isNotEmpty ? 'Session: $session · Exit recorded at $timeStr' : 'Recorded at $timeStr',
      );
      _loadStudentRequestsAndBookings();
      _loadAttendanceAndProductivity();
    } else {
      setState(() => _scannerStage = 'aiming');
      _showToast('Punch Out Failed', res.message ?? 'Failed to punch out');
    }
  }

  Future<void> _handleQrAttendanceScan(String qrPayload, [void Function(void Function())? setModalState]) async {
    if (setModalState != null) {
      setModalState(() => _scannerStage = 'scanning');
    } else {
      setState(() => _scannerStage = 'scanning');
    }

    // 1. Fetch device live GPS coordinates for free geofence check
    final locResult = await LocationService.getCurrentPosition();
    if (!mounted) return;

    if (!locResult.isSuccess) {
      if (setModalState != null) {
        setModalState(() => _scannerStage = 'aiming');
      } else {
        setState(() => _scannerStage = 'aiming');
      }
      _showAttendanceErrorDialog(
        locResult.isMockLocation
            ? 'Fake GPS Detected 🚫'
            : (locResult.isServiceDisabled ? 'Turn On Device GPS 📍' : 'Location Permission Required 📍'),
        locResult.errorMessage ?? 'Device GPS location is required to verify physical attendance inside the library.',
      );
      return;
    }

    final res = await ApiService.scanAttendanceQr(
      qrPayload: qrPayload,
      latitude: locResult.latitude,
      longitude: locResult.longitude,
    );
    if (!mounted) return;

    if (res.success && res.data != null) {
      AppHaptics.success();
      final data = res.data!;
      final punchType = data['punchType']?.toString() ?? (_isCheckedIn ? 'CHECK_OUT' : 'CHECK_IN');
      final timeStr = data['time']?.toString() ?? '';
      final sessionDuration = data['sessionDuration']?.toString();

      setState(() {
        if (punchType == 'CHECK_OUT') {
          _isCheckedIn = false;
          _activeSessionStart = null;
        } else {
          _isCheckedIn = true;
          _checkInTime = timeStr;
          _activeSessionStart = DateTime.now();
        }
        _scannerStage = 'success';
      });
      _syncSessionTicker();

      if (setModalState != null) {
        setModalState(() => _scannerStage = 'success');
      }

      widget.onAttendanceMarked?.call(timeStr, punchType == 'CHECK_OUT' ? 'check-out' : 'check-in');

      if (punchType == 'CHECK_OUT') {
        _showToast(
          'Punch Out Recorded Successfully',
          sessionDuration != null && sessionDuration.isNotEmpty
              ? 'Session: $sessionDuration · Exit at $timeStr'
              : 'Exit recorded at $timeStr',
        );
      } else {
        _showToast(
          'Attendance Marked as PRESENT! 🎉',
          'Checked in at $timeStr · Geofence verified within premises',
        );
      }

      _loadStudentRequestsAndBookings();
      _loadAttendanceAndProductivity();
    } else {
      AppHaptics.warning();
      if (setModalState != null) {
        setModalState(() => _scannerStage = 'aiming');
      } else {
        setState(() => _scannerStage = 'aiming');
      }

      final code = res.code;
      final msg = res.message ?? 'Failed to record attendance';

      String errorTitle = 'Verification Failed ❌';
      String errorBody = msg;

      if (code == 'QR_EXPIRED' || msg.toLowerCase().contains('expired') || code == 'INVALID_QR') {
        errorTitle = 'QR Expired or Invalid ❌';
        errorBody =
            'This attendance QR code is not valid or has expired (valid for 2 minutes). Please ask the library owner to generate a fresh QR code.';
      } else if (code == 'NO_ACTIVE_MEMBERSHIP') {
        errorTitle = 'Not Enrolled in Library ❌';
        errorBody =
            'You do not have an active membership in this library.\nPlease contact the library owner to enroll and allot your seat.';
      } else if (code == 'WRONG_LIBRARY') {
        errorTitle = 'Wrong Library QR ❌';
        errorBody =
            'This QR code belongs to a different library than the one you are currently enrolled in.';
      } else if (code == 'MEMBERSHIP_EXPIRED') {
        errorTitle = 'Membership Expired ❌';
        errorBody =
            'Your library membership has expired. Please renew your plan to continue marking attendance.';
      } else if (code == 'OUTSIDE_GEOFENCE' || msg.toLowerCase().contains('geofence') || msg.toLowerCase().contains('must be at the library')) {
        errorTitle = 'Outside Library Boundary 📍❌';
        errorBody =
            'You are outside the library premises. You must be physically present inside or within 150m of the library gate to mark attendance.';
      } else if (code == 'LOCATION_REQUIRED') {
        errorTitle = 'GPS Location Required 📍';
        errorBody = 'Please turn on your phone GPS to verify attendance inside the library.';
      }

      _showAttendanceErrorDialog(errorTitle, errorBody);
    }
  }

  void _showAttendanceErrorDialog(String title, String body) {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: Text(body, style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(c),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('OK / Understood', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Future<Map<String, dynamic>?> _submitRealPlanRenewal({
    required String duration,
    required String paymentMethod,
    String? planId,
    num? amountPaid,
  }) async {
    final res = await ApiService.renewMembership(
      duration: duration,
      paymentMethod: paymentMethod,
      planId: planId,
      amountPaid: amountPaid,
      idempotencyKey: 'renew-${DateTime.now().millisecondsSinceEpoch}',
    );
    if (!mounted) return null;
    if (res.success && res.data != null) {
      await Future.wait([
        _loadStudentRequestsAndBookings(),
        _loadUnreadNotificationsCount(),
      ]);
      return res.data!;
    }
    _showToast('Renewal Failed', res.message ?? 'Could not process plan renewal');
    return null;
  }

  // Real Attendance Log State
  String _calendarMonthLabel = '';
  int _calendarFirstDayOffset = 0;
  List<CalendarDayInfo> _calendarDays = [];
  int _presentDaysCount = 0;
  int _absentDaysCount = 0;
  int _halfDaysCount = 0;
  int _holidaysCount = 0;
  int _totalRecordedDays = 0;

  // Real Productivity Analytics State
  double _avgDailyHours = 0.0;
  String _weeklyTrendTag = '+0.0 hrs/wk';
  double _thisMonthStudyHours = 0.0;
  int _monthlyGoalHours = 200;
  int _currentStreakDays = 0;
  int _bestStreakDays = 0;
  double _totalWeeklyHours = 0.0;
  List<StudyHoursInfo> _weeklyStudyHours = [];

  CalendarDayInfo get _currentSelectedDayInfo {
    if (_calendarDays.isEmpty) {
      return CalendarDayInfo(
        day: DateTime.now().day,
        status: _isCheckedIn ? 'present' : 'upcoming',
        inTime: _isCheckedIn ? _checkInTime : null,
        outTime: _isCheckedIn ? 'Active (Inside)' : null,
        hours: _isCheckedIn ? 'In Progress' : null,
        note: _isCheckedIn ? 'Today · Active Inside' : 'Today',
      );
    }
    return _calendarDays.firstWhere(
      (d) => d.day == _selectedCalendarDay,
      orElse: () => _calendarDays.first,
    );
  }

  StudyHoursInfo get _currentActiveBarInfo {
    if (_weeklyStudyHours.isEmpty) {
      return const StudyHoursInfo(
        day: 'Today',
        fullDay: 'Today',
        hours: 0.0,
        focus: 'No sessions recorded yet',
        isToday: true,
      );
    }
    final idx = _activeBarDay.clamp(0, _weeklyStudyHours.length - 1);
    return _weeklyStudyHours[idx];
  }

  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  static const List<String> _monthAbbrs = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  static const List<String> _weekdayNames = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];

  String _getMonthName(int month) => (month >= 1 && month <= 12) ? _monthNames[month - 1] : '';
  String _getMonthAbbr(int month) => (month >= 1 && month <= 12) ? _monthAbbrs[month - 1] : '';
  String _getWeekdayName(int weekday) => (weekday >= 1 && weekday <= 7) ? _weekdayNames[weekday - 1] : '';

  bool _isLibraryWeeklyOffDay(DateTime date, [String? overrideOperatingDays]) {
    final op = (overrideOperatingDays ??
            _activeLibraryModel?.operatingDays ??
            _activeLibraryData?['operatingDays']?.toString() ??
            '')
        .trim()
        .toLowerCase();
    if (op.isEmpty) return false;
    if (op.contains('365') ||
        op.contains('all 7') ||
        op.contains('mon - sun') ||
        op.contains('mon-sun') ||
        op.contains('everyday')) {
      return false;
    }
    if (op.contains('weekdays') || op.contains('mon - fri') || op.contains('mon-fri')) {
      return date.weekday == DateTime.saturday || date.weekday == DateTime.sunday;
    }
    if (op.contains('mon - sat') ||
        op.contains('mon-sat') ||
        (op.contains('sunday') && (op.contains('closed') || op.contains('off')))) {
      return date.weekday == DateTime.sunday;
    }
    return false;
  }

  String _weeklyOffNoteForDate(DateTime date) {
    final dayName = _getWeekdayName(date.weekday);
    return dayName.isNotEmpty ? '$dayName · Weekly Off' : 'Weekly Off';
  }

  void _initDefaultCalendarAndWeekly() {
    final now = DateTime.now();
    final year = now.year;
    final month = now.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final firstWeekday = DateTime(year, month, 1).weekday;
    _calendarFirstDayOffset = (firstWeekday - 1) % 7;
    _calendarMonthLabel = '${_getMonthName(month)} $year';
    _selectedCalendarDay = now.day.clamp(1, daysInMonth);

    _calendarDays = List.generate(daysInMonth, (i) {
      final day = i + 1;
      final date = DateTime(year, month, day);
      final isWeeklyOff = _isLibraryWeeklyOffDay(date);
      if (day == now.day) {
        return CalendarDayInfo(
          day: day,
          status: _isCheckedIn ? 'present' : (isWeeklyOff ? 'holiday' : 'upcoming'),
          inTime: _isCheckedIn ? _checkInTime : null,
          outTime: _isCheckedIn ? 'Active (Inside)' : null,
          hours: _isCheckedIn ? 'In Progress' : null,
          note: _isCheckedIn
              ? 'Today · Active Inside'
              : (isWeeklyOff ? _weeklyOffNoteForDate(date) : 'Today'),
        );
      }
      return CalendarDayInfo(
        day: day,
        status: isWeeklyOff ? 'holiday' : (day < now.day ? 'absent' : 'upcoming'),
        note: isWeeklyOff
            ? _weeklyOffNoteForDate(date)
            : (day < now.day ? 'No Log Recorded' : 'Scheduled Shift'),
      );
    });

    _presentDaysCount = _isCheckedIn ? 1 : 0;
    _absentDaysCount = 0;
    _halfDaysCount = 0;
    _holidaysCount = _calendarDays.where((d) => d.status == 'holiday').length;
    _totalRecordedDays = _presentDaysCount;

    // Default 7 days of current week
    final currentWeekday = now.weekday; // 1 = Mon ... 7 = Sun
    final monday = now.subtract(Duration(days: currentWeekday - 1));
    _weeklyStudyHours = List.generate(7, (i) {
      final d = monday.add(Duration(days: i));
      final isToday = d.year == now.year && d.month == now.month && d.day == now.day;
      final dayAbbr = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i];
      final full = '${_getWeekdayName(d.weekday)}, ${d.day} ${_getMonthAbbr(d.month)}${isToday ? ' (Today)' : ''}';
      return StudyHoursInfo(
        day: dayAbbr,
        fullDay: full,
        hours: 0.0,
        focus: isToday ? 'Self Study & Library Session' : 'Rest / No Session Recorded',
        isToday: isToday,
      );
    });
    _activeBarDay = (currentWeekday - 1).clamp(0, 6);
  }

  Future<void> _loadAttendanceAndProductivity() async {
    final now = DateTime.now();
    final currentYear = now.year;
    final currentMonth = now.month;

    // Load Attendance
    try {
      final attRes = await ApiService.getStudentMonthlyAttendance(
        month: currentMonth,
        year: currentYear,
      );
      if (attRes.success && attRes.data != null && mounted) {
        final data = attRes.data!;
        final monthStr = data['month']?.toString() ?? '${_getMonthName(currentMonth)} $currentYear';
        final serverOperatingDays = data['operatingDays']?.toString();
        final summary = data['summary'] as Map<String, dynamic>? ?? {};
        final rawDays = (data['days'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];

        final daysMap = <int, Map<String, dynamic>>{};
        for (final item in rawDays) {
          final d = (item['day'] as num?)?.toInt();
          if (d != null) daysMap[d] = item;
        }

        final daysInMonth = DateTime(currentYear, currentMonth + 1, 0).day;
        final firstWeekday = DateTime(currentYear, currentMonth, 1).weekday; // 1 = Mon, 7 = Sun
        final firstOffset = (firstWeekday - 1) % 7;

        final newCalendarDays = <CalendarDayInfo>[];
        for (int d = 1; d <= daysInMonth; d++) {
          final dayDate = DateTime(currentYear, currentMonth, d);
          final isWeeklyOff = _isLibraryWeeklyOffDay(dayDate, serverOperatingDays);
          final isToday = d == now.day;
          final isPast = d < now.day;

          if (isToday && _isCheckedIn) {
            newCalendarDays.add(CalendarDayInfo(
              day: d,
              status: 'present',
              inTime: _checkInTime,
              outTime: 'Active (Inside)',
              hours: 'In Progress',
              note: 'Today · Active Inside Library',
            ));
          } else if (daysMap.containsKey(d)) {
            final entry = daysMap[d]!;
            final rawStatus = (entry['status'] ?? 'present').toString().toLowerCase().replaceAll('_', '-');
            newCalendarDays.add(CalendarDayInfo(
              day: d,
              status: rawStatus,
              inTime: entry['inTime']?.toString(),
              outTime: entry['outTime']?.toString(),
              hours: entry['hours']?.toString(),
              note: entry['note']?.toString() ?? (rawStatus == 'present' ? 'Present' : null),
            ));
          } else if (isPast) {
            newCalendarDays.add(CalendarDayInfo(
              day: d,
              status: isWeeklyOff ? 'holiday' : 'absent',
              note: isWeeklyOff ? _weeklyOffNoteForDate(dayDate) : 'No Log Recorded',
            ));
          } else {
            newCalendarDays.add(CalendarDayInfo(
              day: d,
              status: isWeeklyOff ? 'holiday' : 'upcoming',
              note: isWeeklyOff ? _weeklyOffNoteForDate(dayDate) : 'Scheduled Shift',
            ));
          }
        }

        final pCount = (summary['presentDays'] as num?)?.toInt() ??
            newCalendarDays.where((d) => d.status == 'present').length;
        final aCount = (summary['absentDays'] as num?)?.toInt() ??
            newCalendarDays.where((d) => d.status == 'absent').length;
        final hfCount = (summary['halfDays'] as num?)?.toInt() ??
            newCalendarDays.where((d) => d.status == 'half-day').length;
        final holCount = (summary['holidays'] as num?)?.toInt() ??
            newCalendarDays.where((d) => d.status == 'holiday').length;

        setState(() {
          _calendarMonthLabel = monthStr;
          _calendarFirstDayOffset = firstOffset;
          _calendarDays = newCalendarDays;
          _presentDaysCount = pCount;
          _absentDaysCount = aCount;
          _halfDaysCount = hfCount;
          _holidaysCount = holCount;
          _totalRecordedDays = pCount + aCount + hfCount;
          if (_selectedCalendarDay < 1 || _selectedCalendarDay > daysInMonth) {
            _selectedCalendarDay = now.day.clamp(1, daysInMonth);
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading attendance: $e');
    }

    // Load Productivity
    try {
      final prodRes = await ApiService.getStudentProductivity();
      if (prodRes.success && prodRes.data != null && mounted) {
        final data = prodRes.data!;
        final metrics = data['metrics'] as Map<String, dynamic>? ?? {};
        final weeklyGraph = data['weeklyGraph'] as Map<String, dynamic>? ?? {};
        final graphDays = (weeklyGraph['days'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? [];

        final newWeekly = <StudyHoursInfo>[];
        int todayIdx = -1;

        for (int i = 0; i < graphDays.length; i++) {
          final g = graphDays[i];
          final dayAbbr = g['day']?.toString() ?? '';
          final dateStr = g['date']?.toString() ?? '';
          final hrs = (g['hours'] as num?)?.toDouble() ?? 0.0;
          final isToday = g['isToday'] == true;

          String fullDayLabel = dayAbbr;
          if (dateStr.isNotEmpty) {
            final parsedDate = DateTime.tryParse(dateStr);
            if (parsedDate != null) {
              fullDayLabel = '${_getWeekdayName(parsedDate.weekday)}, ${parsedDate.day} ${_getMonthAbbr(parsedDate.month)}';
            }
          }
          if (isToday) {
            fullDayLabel = '$fullDayLabel (Today)';
            todayIdx = i;
          }

          final focusStr = g['focus']?.toString() ??
              (hrs > 0 ? 'Self Study & Library Session' : 'Rest / No Session Recorded');

          newWeekly.add(StudyHoursInfo(
            day: dayAbbr,
            fullDay: fullDayLabel,
            hours: hrs,
            focus: focusStr,
            isToday: isToday,
          ));
        }

        setState(() {
          _avgDailyHours = (metrics['avgDailyHours'] as num?)?.toDouble() ?? 0.0;
          _weeklyTrendTag = metrics['weeklyTrend']?.toString() ?? '+0.0 hrs/wk';
          _thisMonthStudyHours = (metrics['thisMonthHours'] as num?)?.toDouble() ?? 0.0;
          _monthlyGoalHours = (metrics['monthlyGoalHours'] as num?)?.toInt() ?? 200;
          _currentStreakDays = (metrics['currentStreakDays'] as num?)?.toInt() ?? 0;
          _bestStreakDays = (metrics['bestStreakDays'] as num?)?.toInt() ?? 0;
          _totalWeeklyHours = (weeklyGraph['totalWeeklyHours'] as num?)?.toDouble() ?? 0.0;
          if (newWeekly.isNotEmpty) {
            _weeklyStudyHours = newWeekly;
            if (todayIdx != -1) {
              _activeBarDay = todayIdx;
            } else if (_activeBarDay >= newWeekly.length) {
              _activeBarDay = newWeekly.length - 1;
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading productivity: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return DoubleBackExitScope(
      canPopFallback: _activeTab != StudentTab.home,
      onBackFallback: () => _switchTab(StudentTab.home),
      child: Scaffold(
        backgroundColor: AppColors.slate50,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () async {
                await _loadStudentRequestsAndBookings();
                await _loadStudentProfileData();
                await _loadAttendanceAndProductivity();
                if (_activeTab == StudentTab.explore) {
                  await _fetchExploreLibraries();
                }
              },
              child: SingleChildScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 24),
                child: SizedBox(
                  width: double.infinity,
                  child: _buildCurrentTab(),
                ),
              ),
            ),
          ),

          // Floating Top Toast Notification
          if (_toastTitle != null)
            Positioned(
              top: 40,
              left: 20,
              right: 20,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.indigo950,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.orange500.withOpacity(0.5)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.25),
                        blurRadius: 15,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.orange500,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.check, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _toastTitle!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _toastSubtitle!,
                              style: const TextStyle(
                                color: AppColors.orange100,
                                fontSize: 11,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: _buildBottomNav(),
      ),
    ),
    );
  }

  Widget _buildCurrentTab() {
    switch (_activeTab) {
      case StudentTab.home:
        return _buildHomeTab();
      case StudentTab.explore:
        return _buildExploreTab();
      case StudentTab.bookings:
        return _buildBookingsTab();
      case StudentTab.profile:
        return _buildProfileTab();
    }
  }

  // ==========================================
  // TAB 1: HOME (DASHBOARD)
  // ==========================================
  Widget _buildHomeTab() {
    final selectedDayInfo = _currentSelectedDayInfo;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Indigo Top Header
        Container(
          width: double.infinity,
          color: AppColors.indigo950,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AppAvatar(
                              size: 48,
                              gender: _gender,
                              photoUrl: _studentPhotoUrl,
                              borderColor: AppColors.orange400,
                              borderWidth: 2.5,
                            ),
                            Positioned(
                              right: -1,
                              bottom: -1,
                              child: Container(
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: _isCheckedIn ? AppColors.emerald500 : AppColors.slate400,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.indigo950, width: 2.5),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Welcome back',
                                style: TextStyle(
                                  color: AppColors.indigo300,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Hello, ${_getFirstName(_studentName)} 👋',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  NotificationBellButton(
                    unreadCount: _unreadNotifications,
                    onTap: _openNotificationsModal,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Library Status Chip (Interactive Google Business Profile)
              InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: _hasActiveMembership ? _openActiveLibraryDetails : () => _switchTab(StudentTab.explore),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white.withOpacity(0.16)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.orange400, width: 2),
                              ),
                              child: Container(
                                decoration: const BoxDecoration(
                                  color: AppColors.orange500,
                                  shape: BoxShape.circle,
                                ),
                                clipBehavior: Clip.antiAlias,
                                alignment: Alignment.center,
                                child: const Icon(Icons.apartment, color: Colors.white, size: 18),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _activeLibraryModel?.displayName ??
                                        (_hasActiveMembership
                                            ? (_activeLibraryData?['name']?.toString() ?? _activeLibrary)
                                            : 'No Active Membership'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    _activeLibraryModel != null
                                        ? [
                                            if ((_activeLibraryModel!.area ?? '').trim().isNotEmpty)
                                              _activeLibraryModel!.area!.trim()
                                            else if (_activeLibraryModel!.city.trim().isNotEmpty)
                                              _activeLibraryModel!.city.trim(),
                                            if (_activeLibraryModel!.timing.trim().isNotEmpty)
                                              _activeLibraryModel!.timing.trim(),
                                          ].join(' · ')
                                        : (_hasActiveMembership
                                            ? (_activeLibraryData?['city']?.toString() ?? 'Active Membership')
                                            : 'Tap to explore & find a study hub'),
                                    style: const TextStyle(
                                      color: AppColors.indigo300,
                                      fontSize: 10,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.orange500.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.orange400.withOpacity(0.4)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Text(
                              'Profile',
                              style: TextStyle(
                                color: AppColors.orange400,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(Icons.chevron_right, size: 12, color: AppColors.orange400),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // SECTION 1.4: PENDING MEMBERSHIP REMOVAL REQUESTS (IF ANY)
              _buildPendingRemovalRequestsCard(),

              // SECTION 1.5: PENDING ADMISSION OFFERS (IF ANY)
              _buildPendingAdmissionRequestsCard(),

              // SECTION 2: ACTIVE MEMBERSHIP HERO CARD
              _buildMembershipCard(),
              const SizedBox(height: 20),

              // SECTION 3: ATTENDANCE SCANNER
              _buildAttendanceSection(),
              const SizedBox(height: 20),

              // SECTION 4: ATTENDANCE CALENDAR
              _buildCalendarSection(selectedDayInfo),
              const SizedBox(height: 20),

              // SECTION 5: STUDY PRODUCTIVITY ANALYTICS
              _buildProductivitySection(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPendingRemovalRequestsCard() {
    if (_pendingRemovalRequests.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final req in _pendingRemovalRequests) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.rose50,
                  Colors.white,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.rose200, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.rose600.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.rose600,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_remove_rounded, size: 12, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'MEMBERSHIP REMOVAL REQUEST',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  req['libraryName']?.toString() ?? 'Library',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.slate900,
                  ),
                ),
                if (req['seatLabel'] != null && req['seatLabel'].toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Seat: ${req['seatLabel']}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.indigo600),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'The library owner sent a request to remove your membership. Accept below to vacate your seat and leave the library.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.slate700, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        onPressed: () => _acceptRemovalRequest(
                          req['requestId']?.toString() ?? '',
                          req['libraryName']?.toString() ?? 'this library',
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 16, color: Colors.white),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Accept & Leave',
                            maxLines: 1,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.rose600,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () => _rejectRemovalRequest(req['requestId']?.toString() ?? ''),
                        icon: const Icon(Icons.close_rounded, size: 15, color: AppColors.slate600),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Decline',
                            maxLines: 1,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.slate700),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.slate300),
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPendingAdmissionRequestsCard() {
    if (_loadingPendingRequests) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 10),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
          ),
        ),
      );
    }
    if (_pendingAdmissionRequests.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final req in _pendingAdmissionRequests) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppColors.orange500.withOpacity(0.08),
                  Colors.white,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.orange500.withOpacity(0.35), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.orange500.withOpacity(0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.orange500,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.mail_rounded, size: 12, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'ADMISSION OFFER RECEIVED',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (req['monthlyFee'] != null)
                      Text(
                        '₹${req['monthlyFee']}/mo',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.indigo950,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  req['libraryName']?.toString() ?? 'Library',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.slate900,
                  ),
                ),
                if (req['libraryAddress'] != null && req['libraryAddress'].toString().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 13, color: AppColors.slate500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          req['libraryAddress'].toString(),
                          style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.indigo50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.indigo100),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.chair_rounded, size: 14, color: AppColors.indigo600),
                          const SizedBox(width: 4),
                          Text(
                            'Seat: ${req['seatNumber'] ?? 'Allotted'}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.indigo950,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (req['shiftTiming'] != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.emerald50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.emerald100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.schedule, size: 14, color: AppColors.emerald600),
                            const SizedBox(width: 4),
                            Text(
                              req['shiftTiming'].toString(),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.emerald800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (req['planName'] != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: AppColors.slate100,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          req['planName'].toString(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.slate700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        onPressed: () => _acceptAdmissionRequest(req['requestId']?.toString() ?? ''),
                        icon: const Icon(Icons.check_circle_rounded, size: 16, color: Colors.white),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Accept Admission',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.emerald600,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        onPressed: () => _rejectAdmissionRequest(req['requestId']?.toString() ?? ''),
                        icon: const Icon(Icons.close_rounded, size: 15, color: AppColors.slate600),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Decline',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate700,
                            ),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.slate300),
                          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMembershipCard() {
    if (!_hasActiveMembership) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: AppColors.indigo100),
          boxShadow: [
            BoxShadow(
              color: AppColors.indigo950.withOpacity(0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: AppColors.orange500.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.chair_outlined, color: AppColors.orange500, size: 28),
            ),
            const SizedBox(height: 14),
            const Text(
              'No Active Library Membership',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'You are not currently enrolled in any library desk or shift. Once a library owner admits you or sends an offer, it will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: AppColors.slate500,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _switchTab(StudentTab.explore),
              icon: const Icon(Icons.explore_outlined, size: 16, color: Colors.white),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Explore Top Libraries Near You',
                  maxLines: 1,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Colors.white,
                  ),
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orange500,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      );
    }

    final planTitle = _activeMembershipData?['planName']?.toString() ?? 'Active Membership';
    final shiftTitle = _activeMembershipData?['shiftTiming']?.toString() ?? 'Assigned Shift';
    final rawSeat = (_activeMembershipData?['seatNumber'] ??
            _activeMembershipData?['seatLabel'] ??
            'Desk')
        .toString()
        .trim();
    final seatLabel = rawSeat.isEmpty
        ? 'Seat #Desk'
        : (RegExp(r'^(seat\b|#)', caseSensitive: false).hasMatch(rawSeat) ? rawSeat : 'Seat #$rawSeat');
    final lockerLabel = _activeMembershipData?['lockerNumber']?.toString() ?? '';
    final validDate = _activeMembershipData?['validTill']?.toString() ??
        (_planValidityDate.isNotEmpty ? _planValidityDate : '--');
    final daysRemaining = _activeMembershipData?['daysRemaining'] != null
        ? (_activeMembershipData!['daysRemaining'] as num).toInt()
        : _planDaysLeft;
    final isDueSoon = _activeMembershipData?['isExpiringSoon'] == true || daysRemaining <= 5;
    final monthlyFeeNum = (_activeMembershipData?['monthlyFee'] as num?)?.toDouble() ??
        double.tryParse(_activeMembershipData?['monthlyFee']?.toString() ?? '') ??
        0.0;
    final monthlyFee = monthlyFeeNum > 0 ? monthlyFeeNum.toInt().toString() : '--';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 5-Day Renewal Alert Banner if Expiring Soon
        if (isDueSoon) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.red.withOpacity(0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.red.shade600,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Renewal Due in $daysRemaining Days',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              color: Colors.red.shade900,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.red.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '₹$monthlyFee/mo',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.red.shade900),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your desk plan expires on $validDate. Please pay your monthly fee of ₹$monthlyFee to library owner to retain your seat without interruption.',
                        style: TextStyle(fontSize: 11, color: Colors.red.shade800, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],

        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.indigo900, AppColors.indigo950, AppColors.slate900],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isDueSoon ? Colors.red.withOpacity(0.5) : AppColors.indigo800.withOpacity(0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.indigo950.withOpacity(0.3),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.auto_awesome, color: AppColors.orange400, size: 14),
                        SizedBox(width: 4),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'ACTIVE MEMBERSHIP',
                              style: TextStyle(
                                color: AppColors.orange400,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDueSoon
                            ? Colors.red.withValues(alpha: 0.25)
                            : AppColors.emerald500.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isDueSoon ? Colors.redAccent : AppColors.emerald400,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isDueSoon ? Icons.warning_amber_rounded : Icons.check_circle_rounded,
                            color: isDueSoon ? Colors.redAccent : AppColors.emerald300,
                            size: 11,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isDueSoon
                                    ? 'Renewal Due · ${daysRemaining}d left'
                                    : 'Fee Paid · ${daysRemaining}d left',
                                maxLines: 1,
                                style: TextStyle(
                                  color: isDueSoon ? Colors.red.shade200 : AppColors.emerald300,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                planTitle,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                shiftTitle,
                style: const TextStyle(
                  color: AppColors.indigo200,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 18),

              // Badges: Assigned Desk & Locker
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.orange500,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.orange500.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.grid_view_rounded, color: Colors.white, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'ASSIGNED DESK',
                                    style: TextStyle(
                                      color: AppColors.orange100,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    seatLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white.withOpacity(0.12)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.lock_outline, color: AppColors.indigo200, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    'LOCKER SPACE',
                                    style: TextStyle(
                                      color: AppColors.indigo300,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      lockerLabel.isNotEmpty ? lockerLabel : 'Not Assigned',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Validity and Renew CTA
              Container(
                padding: const EdgeInsets.only(top: 14),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Colors.white.withOpacity(0.12))),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Plan Validity',
                            style: TextStyle(
                              color: AppColors.indigo300,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Valid till: $validDate',
                              maxLines: 1,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: () => _openRenewPlanModal(),
                      icon: Icon(
                        isDueSoon ? Icons.payments_rounded : Icons.refresh,
                        size: 14,
                        color: isDueSoon ? Colors.white : AppColors.orange500,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isDueSoon ? 'Pay / Renew' : 'Renew Plan',
                          style: TextStyle(
                            color: isDueSoon ? Colors.white : AppColors.indigo950,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDueSoon ? AppColors.orange500 : Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        elevation: 0,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Invoices & Receipts',
                      onPressed: () => showStudentInvoicesModal(context),
                      icon: const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 18),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        padding: const EdgeInsets.all(7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        StudentOwnerPaymentCard(
          ownerPaymentProfile: _enrolledOwnerPaymentProfile,
          paymentRequests: _studentPaymentRequests,
          defaultAmount: monthlyFeeNum,
          onOpenInvoices: () => showStudentInvoicesModal(context),
          onOpenSubmitPayment: () => showStudentSubmitPaymentModal(
            context,
            defaultAmount: monthlyFeeNum,
            onSubmitted: () {
              _loadStudentPaymentData();
              _loadUnreadNotificationsCount();
              _showToast('Payment Request Sent', 'Waiting for owner confirmation.');
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAttendanceSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'ATTENDANCE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate400,
                        letterSpacing: 1,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Daily Attendance',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate900,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _isCheckedIn ? AppColors.emerald50 : AppColors.slate100,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _isCheckedIn ? AppColors.emerald200 : AppColors.slate200,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 3.5,
                      backgroundColor: _isCheckedIn ? AppColors.emerald500 : AppColors.slate400,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _isCheckedIn
                          ? (_checkInTime.isNotEmpty
                              ? 'In · $_checkInTime (${_formattedLiveStudyDuration()})'
                              : 'Checked-in (${_formattedLiveStudyDuration()})')
                          : (_todayStudyMinutes > 0
                              ? 'Today · ${_formattedLiveStudyDuration()}'
                              : 'Not inside'),
                      style: TextStyle(
                        color: _isCheckedIn ? AppColors.emerald700 : AppColors.slate600,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Attendance Scanner Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.indigo950, AppColors.indigo900],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.orange500,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.camera_alt, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isCheckedIn ? 'Session Active (${_formattedLiveStudyDuration()})' : 'Scan Library Attendance QR',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isCheckedIn
                                ? 'Studying inside library. Tap Punch Out when taking a break or leaving so your hours stay accurate.'
                                : 'Scan the gate Standee QR once on arrival to start your daily attendance & study timer.',
                            style: const TextStyle(
                              color: AppColors.indigo200,
                              fontSize: 11,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isCheckedIn) ...[
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _performPunchOut(),
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: AppColors.orange500,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.orange500.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.logout_rounded, size: 17, color: Colors.white),
                                SizedBox(width: 7),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Punch Out / Break',
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openScannerModal(),
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white24),
                            ),
                            alignment: Alignment.center,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.qr_code_scanner_rounded, size: 16, color: Colors.white),
                                SizedBox(width: 5),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'Scan QR',
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openScannerModal(),
                    child: Container(
                      height: 46,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.qr_code_scanner_rounded, size: 18, color: Colors.white),
                          SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Scan Attendance QR',
                                maxLines: 1,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarSection(CalendarDayInfo selectedDayInfo) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ATTENDANCE LOG',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate400,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _calendarMonthLabel.isNotEmpty
                            ? _calendarMonthLabel
                            : '${_getMonthName(DateTime.now().month)} ${DateTime.now().year}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.indigo50,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Total: $_totalRecordedDays Days Recorded',
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.indigo800,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Days of week header
          Row(
            children: const ['Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa', 'Su']
                .map((d) => Expanded(
                      child: Text(
                        d,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate400,
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),

          // 7-column responsive calendar grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _calendarFirstDayOffset + _calendarDays.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 5,
              crossAxisSpacing: 5,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, index) {
              if (index < _calendarFirstDayOffset) {
                return const SizedBox.shrink();
              }
              final item = _calendarDays[index - _calendarFirstDayOffset];
              final isSelected = item.day == _selectedCalendarDay;
              final isToday = item.day == DateTime.now().day;

              Color dotColor;
              if (item.status == 'present') {
                dotColor = AppColors.emerald500;
              } else if (item.status == 'absent') {
                dotColor = AppColors.rose500;
              } else if (item.status == 'half-day') {
                dotColor = AppColors.amber500;
              } else if (item.status == 'holiday') {
                dotColor = AppColors.slate300;
              } else {
                dotColor = AppColors.slate200;
              }

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _selectedCalendarDay = item.day),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.indigo50 : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.indigo950
                          : isToday
                              ? AppColors.orange500
                              : Colors.transparent,
                      width: isSelected ? 2 : 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${item.day}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                          color: item.status == 'upcoming'
                              ? AppColors.slate300
                              : AppColors.slate800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      CircleAvatar(radius: 2, backgroundColor: dotColor),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),

          // Day Inspector Banner
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 5,
                  backgroundColor: selectedDayInfo.status == 'present'
                      ? AppColors.emerald500
                      : selectedDayInfo.status == 'absent'
                          ? AppColors.rose500
                          : selectedDayInfo.status == 'half-day'
                              ? AppColors.amber500
                              : AppColors.slate400,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${_getMonthAbbr(DateTime.now().month)} ${selectedDayInfo.day}, ${DateTime.now().year} ${selectedDayInfo.day == DateTime.now().day ? "(Today)" : ""} · ${selectedDayInfo.status.toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        selectedDayInfo.inTime != null && selectedDayInfo.outTime != null
                            ? 'In: ${selectedDayInfo.inTime} • Out: ${selectedDayInfo.outTime}'
                            : selectedDayInfo.note ?? 'No log recorded',
                        style: const TextStyle(fontSize: 10, color: AppColors.slate500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (selectedDayInfo.hours != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: Text(
                      selectedDayInfo.hours!,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppColors.indigo950,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _LegendItem(color: AppColors.emerald500, label: 'Present: $_presentDaysCount Days'),
              _LegendItem(color: AppColors.rose500, label: 'Absent: $_absentDaysCount Days'),
              _LegendItem(color: AppColors.amber500, label: 'Half-day: $_halfDaysCount Days'),
              if (_holidaysCount > 0)
                _LegendItem(color: AppColors.slate400, label: 'Holiday: $_holidaysCount Days'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProductivitySection() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'PRODUCTIVITY',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: AppColors.slate400,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Study Hours & Analytics',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 16),

          // 3 Metric Cards
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  icon: Icons.schedule,
                  label: 'Avg. Daily',
                  val: '${_avgDailyHours.toStringAsFixed(1)} hrs',
                  tag: _weeklyTrendTag,
                  tagColor: _weeklyTrendTag.contains('-') ? AppColors.rose500 : AppColors.emerald600,
                  iconBg: AppColors.indigo50,
                  iconColor: AppColors.indigo950,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricCard(
                  icon: Icons.calendar_today,
                  label: 'This Month',
                  val: '${_thisMonthStudyHours % 1 == 0 ? _thisMonthStudyHours.toInt() : _thisMonthStudyHours.toStringAsFixed(1)} hrs',
                  tag: 'Goal: ${_monthlyGoalHours}h',
                  tagColor: AppColors.indigo800,
                  iconBg: AppColors.orange50,
                  iconColor: AppColors.orange600,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMetricCard(
                  icon: Icons.local_fire_department,
                  label: 'Streak',
                  val: '$_currentStreakDays Days 🔥',
                  tag: 'Best: ${_bestStreakDays}d',
                  tagColor: AppColors.orange600,
                  iconBg: AppColors.rose50,
                  iconColor: AppColors.rose600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 7-day Bar Chart
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.slate50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.slate100),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Hours Spent in Library',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                        ),
                        Text(
                          'Last 7 Days (Monday to Sunday)',
                          style: TextStyle(fontSize: 10, color: AppColors.slate400),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.emerald50,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Total: ${_totalWeeklyHours.toStringAsFixed(1)} hrs',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppColors.emerald600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Chart Bars
                SizedBox(
                  height: 120,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _weeklyStudyHours.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      final isSelected = _activeBarDay == idx;
                      final maxHours = _weeklyStudyHours.fold<double>(8.0, (prev, elem) => elem.hours > prev ? elem.hours : prev);
                      final heightPct = (item.hours / (maxHours > 0 ? maxHours : 8.0)).clamp(0.0, 1.0);

                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _activeBarDay = idx),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                '${item.hours % 1 == 0 ? item.hours.toInt() : item.hours.toStringAsFixed(1)}h',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  color: isSelected
                                      ? AppColors.orange600
                                      : AppColors.slate500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 24,
                                height: 80 * heightPct,
                                decoration: BoxDecoration(
                                  color: item.isToday
                                      ? AppColors.orange500
                                      : isSelected
                                          ? AppColors.indigo950
                                          : AppColors.indigo200,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item.day,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: item.isToday
                                      ? AppColors.orange600
                                      : isSelected
                                          ? AppColors.indigo950
                                          : AppColors.slate500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),

                // Active Bar info
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _currentActiveBarInfo.fullDay,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: AppColors.slate900,
                              ),
                            ),
                            Text(
                              'Focus: ${_currentActiveBarInfo.focus}',
                              style: const TextStyle(fontSize: 10, color: AppColors.slate500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.indigo50,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${_currentActiveBarInfo.hours % 1 == 0 ? _currentActiveBarInfo.hours.toInt() : _currentActiveBarInfo.hours.toStringAsFixed(1)} hrs',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: AppColors.indigo950,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required IconData icon,
    required String label,
    required String val,
    required String tag,
    required Color tagColor,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.slate400),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              val,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.slate900),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              tag,
              style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: tagColor),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 2: EXPLORE TAB
  // ==========================================
  Widget _buildExploreTab() {
    final String? stateLabel = (_selectedExploreState != null && _selectedExploreState!.trim().isNotEmpty)
        ? _selectedExploreState!.trim()
        : _detectedState;
    final String headerGeoText = _isDetectingGeo
        ? 'Detecting your location...'
        : (_detectedCity != null && _detectedState != null)
            ? '$_detectedCity, $_detectedState'
            : (_detectedState ?? stateLabel ?? 'All India');

    final bool hasCustomFilter = _selectedExplorePincode.isNotEmpty ||
        (_selectedExploreState != null && _selectedExploreState != _detectedState);

    final rec = _exploreRecommended;
    final List<Map<String, dynamic>> nearbyList = _exploreNearby;
    final bool hasMatches = rec != null || nearbyList.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          color: AppColors.indigo950,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _initExploreGeoAndLoad(
                        promptLocation: true,
                        autoSelectState: true,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.my_location_rounded, color: AppColors.orange400, size: 14),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              headerGeoText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.indigo200,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.refresh_rounded, color: AppColors.indigo300, size: 13),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Explore\nStudy Spaces',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.15,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Find your focus space by state, pincode, or near you.',
                style: TextStyle(color: AppColors.indigo200, fontSize: 12.5),
              ),
              const SizedBox(height: 16),

              // Search input + Filter popup trigger
              Row(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: TextField(
                        controller: _exploreSearchController,
                        textInputAction: TextInputAction.search,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        onSubmitted: (_) => _fetchExploreLibraries(),
                        decoration: InputDecoration(
                          hintText: 'Search name, city, pincode...',
                          hintStyle: const TextStyle(color: AppColors.slate400, fontSize: 13),
                          prefixIcon: const Icon(Icons.search, color: AppColors.slate400),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.cancel, color: AppColors.slate400, size: 20),
                                  onPressed: () {
                                    AppHaptics.light();
                                    _exploreSearchController.clear();
                                    setState(() => _searchQuery = '');
                                    _fetchExploreLibraries('');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: () {
                      AppHaptics.selection();
                      _openExploreFilterModal();
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: hasCustomFilter ? AppColors.orange500 : Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: hasCustomFilter ? AppColors.orange400 : Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.tune_rounded, color: Colors.white, size: 19),
                          const SizedBox(width: 5),
                          const Text(
                            'Filter',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (hasCustomFilter) ...[
                            const SizedBox(width: 5),
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // State · Near Me · All Selector Strip
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildExploreScopeChip(
                      label: stateLabel ?? 'Select State',
                      icon: Icons.flag_outlined,
                      selected: _exploreMode == 'STATE',
                      onTap: () {
                        AppHaptics.selection();
                        if (stateLabel == null) {
                          _openExploreFilterModal();
                          return;
                        }
                        setState(() {
                          _selectedExploreState = stateLabel;
                          _exploreMode = 'STATE';
                        });
                        _fetchExploreLibraries();
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildExploreScopeChip(
                      label: 'Near Me',
                      icon: Icons.near_me_rounded,
                      selected: _exploreMode == 'NEAR_ME',
                      onTap: () {
                        AppHaptics.selection();
                        setState(() => _exploreMode = 'NEAR_ME');
                        if (_detectedLat == null) {
                          _initExploreGeoAndLoad(
                            promptLocation: true,
                            autoSelectState: false,
                          );
                        } else {
                          _fetchExploreLibraries();
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                    _buildExploreScopeChip(
                      label: 'All',
                      icon: Icons.public_rounded,
                      selected: _exploreMode == 'ALL' && _selectedExplorePincode.isEmpty,
                      onTap: () {
                        AppHaptics.selection();
                        setState(() {
                          _exploreMode = 'ALL';
                          _selectedExploreState = null;
                          _selectedExplorePincode = '';
                        });
                        _fetchExploreLibraries();
                      },
                    ),
                    if (_selectedExplorePincode.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () {
                          setState(() => _selectedExplorePincode = '');
                          _fetchExploreLibraries();
                        },
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                          decoration: BoxDecoration(
                            color: AppColors.emerald500.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.emerald300),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'PIN: $_selectedExplorePincode',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.close_rounded, color: Colors.white, size: 13),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isLoadingExplore && !hasMatches && _exploreFallback.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  ),
                )
              else ...[
                // Primary Top Match
                if (rec != null) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _exploreMode == 'STATE' && stateLabel != null
                            ? 'Top in $stateLabel'
                            : (_exploreMode == 'NEAR_ME' ? 'Nearest to You' : 'Recommended for you'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                      if (_isLoadingExplore)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildExploreFeaturedCard(rec),
                  const SizedBox(height: 22),
                ],

                // Matching remaining libraries
                if (nearbyList.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'More Matching Libraries',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.slate900),
                      ),
                      if (_isLoadingExplore && rec == null)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...nearbyList.map(_buildExploreListItem),
                ],

                // Empty State + Real Fallback Recommendations from other cities/states
                if (!hasMatches) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: AppColors.orange50,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.location_searching_rounded, color: AppColors.orange600, size: 24),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'No Matching Libraries Found',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _exploreEmptyMessage ??
                              'No study libraries matched your selected state, pincode, or search.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: AppColors.slate500, height: 1.4),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OutlinedButton(
                              onPressed: _openExploreFilterModal,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: AppColors.slate300),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text(
                                'Change Filter',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate700),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: () {
                                _exploreSearchController.clear();
                                setState(() {
                                  _searchQuery = '';
                                  _selectedExploreState = null;
                                  _selectedExplorePincode = '';
                                  _exploreMode = 'ALL';
                                });
                                _fetchExploreLibraries('');
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.indigo950,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: const Text(
                                'Show All India',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_exploreFallback.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Recommended in Other Cities & States',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.slate900),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Explore active verified spaces currently available on JodoLibrary.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                    ),
                    const SizedBox(height: 12),
                    ..._exploreFallback.map(_buildExploreListItem),
                  ],
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExploreScopeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.orange500 : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.orange400 : Colors.white.withValues(alpha: 0.22),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExploreFeaturedCard(Map<String, dynamic> rec) {
    final resolvedPhoto = _resolvePhotoUrl(rec['photoUrl']?.toString());
    final amenityLabels = _resolveAmenityLabels(rec['amenities']);
    final cityStatePin = [
      rec['area']?.toString(),
      rec['city']?.toString(),
      rec['state']?.toString(),
      if (rec['pincode'] != null && rec['pincode'].toString().trim().isNotEmpty)
        rec['pincode'].toString().trim(),
    ].where((s) => s != null && s.trim().isNotEmpty).toSet().join(', ');
    final rating = (rec['rating'] as num?)?.toDouble() ?? 0.0;

    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => _openLibraryDetailsById(rec['id']?.toString()),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.slate200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: Container(
                height: 150,
                width: double.infinity,
                color: AppColors.indigo950,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (resolvedPhoto != null)
                      Image.network(
                        resolvedPhoto,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => const Center(
                          child: Icon(Icons.local_library_rounded, size: 52, color: AppColors.indigo300),
                        ),
                      )
                    else
                      const Center(
                        child: Icon(Icons.local_library_rounded, size: 52, color: AppColors.indigo300),
                      ),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${rec['seatsAvailable'] ?? 0} seats available',
                          style: const TextStyle(
                            color: AppColors.emerald600,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    if (rating > 0)
                      Positioned(
                        right: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.indigo950.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '★ ${rating.toStringAsFixed(1)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          rec['name']?.toString() ?? 'Library',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ((rec['monthlyPrice'] as num?)?.toInt() ?? 0) > 0
                            ? '₹${(rec['monthlyPrice'] as num).toInt()}/mo'
                            : 'Ask Owner',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                    ],
                  ),
                  if (cityStatePin.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 14, color: AppColors.slate400),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            cityStatePin,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (amenityLabels.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: amenityLabels.map((amenity) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.slate100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            amenity,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExploreListItem(Map<String, dynamic> item) {
    final resolvedPhoto = _resolvePhotoUrl(item['photoUrl']?.toString());
    final subtitleParts = <String>[
      if ((item['area'] ?? item['city'] ?? '').toString().trim().isNotEmpty)
        (item['area'] ?? item['city']).toString().trim(),
      if (item['state'] != null && item['state'].toString().trim().isNotEmpty)
        item['state'].toString().trim(),
      if (item['pincode'] != null && item['pincode'].toString().trim().isNotEmpty)
        item['pincode'].toString().trim(),
      if (((item['monthlyPrice'] as num?)?.toInt() ?? 0) > 0)
        '₹${(item['monthlyPrice'] as num).toInt()}/mo'
      else
        'Ask Owner',
      if ((item['rating'] as num?) != null && (item['rating'] as num) > 0)
        '★ ${(item['rating'] as num).toDouble().toStringAsFixed(1)}',
    ];

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _openLibraryDetailsById(item['id']?.toString()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.slate200),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: resolvedPhoto != null
                  ? Image.network(
                      resolvedPhoto,
                      width: 48,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => _exploreFallbackThumb(),
                    )
                  : _exploreFallbackThumb(),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item['name']?.toString() ?? '',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppColors.slate900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.emerald50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${item['seatsAvailable'] ?? 0} seats',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.emerald600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _exploreFallbackThumb() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.indigo50,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: const Icon(Icons.apartment, color: AppColors.indigo950, size: 22),
    );
  }

  // ==========================================
  // TAB 3: BOOKINGS TAB
  // ==========================================
  Widget _buildBookingsTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          color: AppColors.indigo950,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'My Bookings',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Track and manage your desk reservations',
                style: TextStyle(color: AppColors.indigo200, fontSize: 12),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pending Admission Offers (if any)
              _buildPendingAdmissionRequestsCard(),

              if (_hasActiveMembership) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.indigo100),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.indigo950.withOpacity(0.04),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.emerald50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.emerald200),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle, size: 12, color: AppColors.emerald600),
                                SizedBox(width: 4),
                                Text(
                                  'Active Membership',
                                  style: TextStyle(
                                    color: AppColors.emerald600,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_activeMembershipData?['monthlyFee'] != null)
                            Text(
                              '₹${_activeMembershipData!['monthlyFee']}/mo',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: AppColors.indigo950,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _activeLibraryData?['name']?.toString() ?? _activeLibrary,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                      if (_activeLibraryData?['address'] != null && _activeLibraryData!['address'].toString().isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          _activeLibraryData!['address'].toString(),
                          style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppColors.orange50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.orange200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.chair_rounded, size: 14, color: AppColors.orange600),
                                const SizedBox(width: 4),
                                Text(
                                  'Seat: ${_activeMembershipData?['seatNumber'] ?? _activeMembershipData?['seatLabel'] ?? 'Desk'}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.orange900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_activeMembershipData?['shiftTiming'] != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.indigo50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.indigo100),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.schedule, size: 14, color: AppColors.indigo600),
                                  const SizedBox(width: 4),
                                  Text(
                                    _activeMembershipData!['shiftTiming'].toString(),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.indigo900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (_activeMembershipData?['planName'] != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.slate100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _activeMembershipData!['planName'].toString(),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.slate700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.only(top: 14),
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: AppColors.slate100)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Valid till: ${_activeMembershipData?['validTill']?.toString() ?? (_planValidityDate.isNotEmpty ? _planValidityDate : '--')}',
                              style: const TextStyle(fontSize: 12, color: AppColors.slate500, fontWeight: FontWeight.w600),
                            ),
                            TextButton(
                              onPressed: () => _openRenewPlanModal(),
                              child: const Text(
                                'Renew Plan',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.orange500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                StudentOwnerPaymentCard(
                  ownerPaymentProfile: _enrolledOwnerPaymentProfile,
                  paymentRequests: _studentPaymentRequests,
                  defaultAmount: (_activeMembershipData?['monthlyFee'] as num?) ?? 0,
                  onOpenSubmitPayment: () => showStudentSubmitPaymentModal(
                    context,
                    defaultAmount: (_activeMembershipData?['monthlyFee'] as num?) ?? 0,
                    onSubmitted: () {
                      _loadStudentPaymentData();
                      _loadUnreadNotificationsCount();
                      _showToast('Payment Request Sent', 'Waiting for owner confirmation.');
                    },
                  ),
                ),
              ] else if (_pendingAdmissionRequests.isEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: AppColors.indigo50,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.bookmark_outline_rounded, color: AppColors.indigo600, size: 30),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No Active Bookings',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'You do not have any active desk reservations or admission offers at the moment.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.slate500,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_membershipHistory.isNotEmpty) ...[
                const SizedBox(height: 24),
                Row(
                  children: [
                    const Icon(Icons.history_rounded, size: 16, color: AppColors.slate500),
                    const SizedBox(width: 6),
                    Text(
                      'PAST MEMBERSHIPS & LEAVE HISTORY (${_membershipHistory.length})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate500,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ..._membershipHistory.map((hist) {
                  final libName = hist['libraryName']?.toString() ?? 'Library';
                  final branch = hist['branchName']?.toString() ?? '';
                  final address = hist['address']?.toString() ?? '';
                  final seat = hist['seatLabel']?.toString() ?? 'Unassigned';
                  final plan = hist['planName']?.toString() ?? 'Standard';
                  final joined = hist['joinedDate']?.toString() ?? 'N/A';
                  final left = hist['leftDate']?.toString() ?? 'N/A';

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.slate200),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.slate900.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                libName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.slate900,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: const Text(
                                'Ex-Member / Left',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.red,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (branch.isNotEmpty || address.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            branch.isNotEmpty && address.isNotEmpty
                                ? '$branch · $address'
                                : (branch.isNotEmpty ? branch : address),
                            style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.slate100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.chair_rounded, size: 12, color: AppColors.slate600),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Seat: $seat',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.slate700),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.indigo50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.card_membership_rounded, size: 12, color: AppColors.indigo800),
                                  const SizedBox(width: 4),
                                  Text(
                                    plan,
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.indigo950),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.slate50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.slate100),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.login_rounded, size: 13, color: AppColors.emerald600),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Enrolled: $joined',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppColors.slate700),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  const Icon(Icons.logout_rounded, size: 13, color: Colors.red),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Left: $left',
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.red),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 4: PROFILE TAB
  // ==========================================
  Widget _buildProfileTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: double.infinity,
          color: AppColors.indigo950,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const BrandLogo(compact: true, inverse: true),
                  Tooltip(
                    message: 'Profile Settings',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => ProfileSettingsSheet.show(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withValues(alpha: 0.28), width: 1.2),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.settings_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  AppAvatar(
                    size: 64,
                    gender: _gender,
                    photoUrl: _studentPhotoUrl,
                    borderColor: AppColors.orange400,
                    borderWidth: 2.5,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _studentName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _examCategory.isNotEmpty ? '$_examCategory Aspirant' : 'Student Member',
                          style: const TextStyle(fontSize: 12, color: AppColors.indigo200),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'STUDENT PROFILE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: AppColors.slate400,
                            letterSpacing: 1,
                          ),
                        ),
                        InkWell(
                          onTap: _openEditStudentProfileModal,
                          child: const Text(
                            'Edit Info',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildProfileRow('Full Name', _studentName),
                    _buildProfileRow('Mobile', _studentPhone.isNotEmpty ? _studentPhone : 'Not provided'),
                    _buildProfileRow('Student ID', _studentCode.isNotEmpty ? _studentCode : 'Pending Admission'),
                    _buildProfileRow('Target Exam', _examCategory.isNotEmpty ? _examCategory : 'Not specified'),
                    _buildProfileRow('Emergency Contact', _emergencyContact.isNotEmpty ? _emergencyContact : 'Not specified'),
                    _buildProfileRow('Gender', _gender.isNotEmpty ? _gender : 'Not specified'),
                    _buildProfileRow('Status', _hasActiveMembership ? 'Active Member' : 'Not Enrolled', isStatus: true),
                    const SizedBox(height: 12),
                    const Divider(height: 1, color: AppColors.slate200),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () => showStudentInvoicesModal(context),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.slate50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.slate200),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.receipt_long_rounded, size: 16, color: AppColors.primary),
                                SizedBox(width: 8),
                                Text(
                                  'My Invoices & Payment Receipts',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.slate800,
                                  ),
                                ),
                              ],
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.slate400),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Enrolled Library Card
              if (_hasActiveMembership)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.orange500.withOpacity(0.3)),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.orange500.withOpacity(0.06),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.orange500, width: 2),
                                ),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: AppColors.orange500,
                                    shape: BoxShape.circle,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.apartment, color: Colors.white, size: 18),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'MY ENROLLED LIBRARY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.orange500,
                                      letterSpacing: 1.1,
                                    ),
                                  ),
                                  Text(
                                    'Library Details',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.slate900,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.emerald500.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircleAvatar(radius: 3, backgroundColor: AppColors.emerald500),
                                SizedBox(width: 4),
                                Text(
                                  'Enrolled',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.emerald600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _activeLibraryData?['name']?.toString() ??
                            _activeLibraryModel?.displayName ??
                            'My Library',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _activeLibraryData?['address']?.toString() ??
                            (_activeLibraryModel != null
                                ? '${_activeLibraryModel!.address}, ${_activeLibraryModel!.city}'
                                : ''),
                        style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _buildStudentLibChip(
                            Icons.chair_alt_rounded,
                            _activeMembershipData?['seatLabel'] ?? 'Desk Assigned',
                          ),
                          _buildStudentLibChip(
                            Icons.schedule_outlined,
                            (_activeMembershipData?['shiftTiming']?.toString().trim().isNotEmpty == true)
                                ? _activeMembershipData!['shiftTiming'].toString().trim()
                                : (_activeLibraryModel?.timing.trim().isNotEmpty == true
                                    ? _activeLibraryModel!.timing.trim()
                                    : 'Timing not set'),
                          ),
                          _buildStudentLibChip(
                            Icons.map_outlined,
                            'Live Map Nav',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      CustomButton(
                        label: 'View Photos, Map & All Facilities',
                        leading: const Icon(Icons.storefront_rounded, size: 16),
                        onPressed: _openActiveLibraryDetails,
                      ),
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: AppColors.indigo50,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.storefront_outlined, color: AppColors.indigo950, size: 24),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Not Enrolled in Any Library',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.slate900),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Find top-rated libraries nearby with verified WiFi, AC, and quiet study zones.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11.5, color: AppColors.slate500, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      CustomButton(
                        label: 'Explore Libraries Near Me',
                        leading: const Icon(Icons.explore_outlined, size: 16),
                        onPressed: () => _switchTab(StudentTab.explore),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              const ProfileSettingsTile(),
              const SizedBox(height: 14),
              DeleteAccountTile(
                isOwner: false,
                onDeleted: widget.onLogout,
              ),
              const SizedBox(height: 14),
              CustomButton(
                label: 'Log out / Switch account',
                variant: ButtonVariant.ghost,
                leading: const Icon(Icons.logout, size: 18, color: AppColors.rose600),
                onPressed: widget.onLogout,
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _openEditStudentProfileModal() {
    final nameCtrl = TextEditingController(text: _studentName);
    final emergencyCtrl = TextEditingController(text: _emergencyContact.replaceAll('+91', '').trim());
    final addressCtrl = TextEditingController(text: _studentAddress);
    final cityCtrl = TextEditingController(text: _studentCity);
    final pincodeCtrl = TextEditingController(text: _studentPincode);
    String? selectedState = (_studentState.isNotEmpty && IndianStates.all.contains(_studentState))
        ? _studentState
        : IndianStates.normalize(_studentState);
    if (selectedState != null && !IndianStates.all.contains(selectedState)) {
      selectedState = null;
    }
    double? editLat = _studentLat;
    double? editLng = _studentLng;
    String? tempPhotoUrl = _studentPhotoUrl;
    bool isUploadingPhoto = false;
    final picker = ImagePicker();
    final exams = [
      'UPSC / Civil Services',
      'JEE / Engineering',
      'NEET / Medical',
      'SSC / CGL / CHSL',
      'Banking / IBPS',
      'State PSC',
      'Other / Self Study',
    ];
    String? selectedExam = _examCategory.trim().isNotEmpty ? _examCategory.trim() : null;
    String? selectedGender;
    final currentGenderLower = _gender.trim().toLowerCase();
    if (currentGenderLower == 'male') {
      selectedGender = 'Male';
    } else if (currentGenderLower == 'female') {
      selectedGender = 'Female';
    } else if (currentGenderLower == 'other') {
      selectedGender = 'Other';
    }
    bool isSaving = false;
    String? nameError;
    String? examError;
    String? emergencyError;
    String? genderError;

    if (selectedExam != null && !exams.contains(selectedExam)) {
      exams.insert(0, selectedExam);
    }

    final genders = ['Male', 'Female', 'Other'];

    showDialog(
      context: context,
      barrierDismissible: !isSaving && !isUploadingPhoto,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          Future<void> pickAndUploadImage(ImageSource source) async {
            try {
              final picked = await picker.pickImage(
                source: source,
                imageQuality: 80,
                maxWidth: 640,
                maxHeight: 640,
              );
              if (picked == null) return;

              setModalState(() => isUploadingPhoto = true);

              final uploadRes = await ApiService.uploadStudentAvatar(File(picked.path));
              if (uploadRes.success && uploadRes.data != null) {
                setModalState(() {
                  tempPhotoUrl = uploadRes.data!;
                  isUploadingPhoto = false;
                });
              } else {
                setModalState(() => isUploadingPhoto = false);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(uploadRes.message ?? 'Photo upload failed'),
                      backgroundColor: AppColors.rose600,
                    ),
                  );
                }
              }
            } catch (e) {
              setModalState(() => isUploadingPhoto = false);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Failed to pick photo: $e'),
                    backgroundColor: AppColors.rose600,
                  ),
                );
              }
            }
          }

          void showPhotoSourceSheet() {
            showModalBottomSheet(
              context: ctx,
              backgroundColor: Colors.white,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              builder: (sheetContext) => SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppColors.slate300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const Text(
                        'Update Profile Photo',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.slate900,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.camera_alt_rounded, color: AppColors.primary),
                        ),
                        title: const Text('Take Photo with Camera', style: TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          pickAndUploadImage(ImageSource.camera);
                        },
                      ),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.emerald50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.photo_library_rounded, color: AppColors.emerald600),
                        ),
                        title: const Text('Choose from Gallery', style: TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          pickAndUploadImage(ImageSource.gallery);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'STUDENT PROFILE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: AppColors.orange500,
                              letterSpacing: 1,
                            ),
                          ),
                          Text(
                            'Edit Your Profile',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppColors.slate900,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            InkWell(
                              onTap: isSaving || isUploadingPhoto ? null : showPhotoSourceSheet,
                              borderRadius: BorderRadius.circular(42),
                              child: AppAvatar(
                                size: 80,
                                gender: selectedGender,
                                photoUrl: tempPhotoUrl != null ? _resolvePhotoUrl(tempPhotoUrl) : null,
                                borderColor: AppColors.orange400,
                                borderWidth: 2.8,
                              ),
                            ),
                            if (isUploadingPhoto)
                              Container(
                                width: 80,
                                height: 80,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.black.withValues(alpha: 0.5),
                                ),
                                child: const Center(
                                  child: SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.6,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              )
                            else
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: InkWell(
                                  onTap: isSaving ? null : showPhotoSourceSheet,
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      color: AppColors.orange500,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white, width: 2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.25),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt_rounded,
                                      color: Colors.white,
                                      size: 15,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        InkWell(
                          onTap: isSaving || isUploadingPhoto ? null : showPhotoSourceSheet,
                          child: Text(
                            isUploadingPhoto
                                ? 'Uploading photo...'
                                : (tempPhotoUrl != null ? 'Change Profile Photo' : 'Upload Profile Photo'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isUploadingPhoto ? AppColors.slate400 : AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FormFieldWidget(
                    label: 'FULL NAME',
                    placeholder: 'e.g. Aarav Kumar',
                    controller: nameCtrl,
                    errorText: nameError,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z\s]')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownFieldWidget(
                    label: 'TARGET EXAMINATION',
                    hint: 'Select target exam',
                    value: selectedExam,
                    items: exams,
                    errorText: examError,
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() {
                          selectedExam = val;
                          examError = null;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  FormFieldWidget(
                    label: 'EMERGENCY CONTACT',
                    placeholder: '10-digit mobile number',
                    prefix: '+91',
                    controller: emergencyCtrl,
                    errorText: emergencyError,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SelectorWidget(
                    label: 'GENDER',
                    items: genders,
                    value: selectedGender,
                    errorText: genderError,
                    onChanged: (val) => setModalState(() {
                      selectedGender = val;
                      genderError = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  FormFieldWidget(
                    label: 'ADDRESS / AREA',
                    placeholder: 'e.g. Boring Road, Near Sai Mandir',
                    controller: addressCtrl,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FormFieldWidget(
                          label: 'CITY',
                          placeholder: 'e.g. Patna',
                          controller: cityCtrl,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FormFieldWidget(
                          label: 'PIN CODE',
                          placeholder: '800001',
                          controller: pincodeCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownFieldWidget(
                    label: 'STATE',
                    hint: 'Select State',
                    value: selectedState,
                    items: IndianStates.all,
                    onChanged: (val) => setModalState(() => selectedState = val),
                  ),
                  const SizedBox(height: 20),
                  CustomButton(
                    label: isSaving ? 'Saving Changes...' : 'Save Profile Changes',
                    onPressed: isSaving
                        ? null
                        : () async {
                            final name = nameCtrl.text.trim();
                            final emergency = emergencyCtrl.text.trim();
                            final nextAddress = addressCtrl.text.trim();
                            final nextCity = cityCtrl.text.trim();
                            final nextPin = pincodeCtrl.text.trim();

                            bool hasErr = false;
                            String? nErr;
                            String? exErr;
                            String? eErr;
                            String? gErr;

                            if (name.length < 3) {
                              nErr = 'Name must be at least 3 characters';
                              hasErr = true;
                            }
                            if (selectedExam == null || selectedExam!.isEmpty) {
                              exErr = 'Please select your target exam';
                              hasErr = true;
                            }
                            if (emergency.isNotEmpty && !RegExp(r'^[6-9]\d{9}$').hasMatch(emergency)) {
                              eErr = 'Enter a valid 10-digit emergency number';
                              hasErr = true;
                            }
                            if (selectedGender == null || selectedGender!.isEmpty) {
                              gErr = 'Please select your gender';
                              hasErr = true;
                            }

                            if (hasErr) {
                              setModalState(() {
                                nameError = nErr;
                                examError = exErr;
                                emergencyError = eErr;
                                genderError = gErr;
                              });
                              return;
                            }

                            setModalState(() => isSaving = true);

                            final res = await ApiService.updateStudentProfile(
                              fullName: name,
                              examCategory: selectedExam!,
                              emergencyContact: emergency.isNotEmpty
                                  ? emergency
                                  : (_emergencyContact.isNotEmpty ? _emergencyContact : null),
                              gender: selectedGender!,
                              avatarUrl: tempPhotoUrl,
                              address: nextAddress.isNotEmpty ? nextAddress : null,
                              city: nextCity.isNotEmpty ? nextCity : null,
                              state: selectedState,
                              pincode: nextPin.length == 6 ? nextPin : null,
                              latitude: editLat,
                              longitude: editLng,
                            );

                            if (!mounted) return;

                            if (res.success) {
                              setState(() {
                                _studentName = name;
                                _examCategory = selectedExam!;
                                if (emergency.isNotEmpty) {
                                  _emergencyContact = emergency;
                                }
                                _gender = selectedGender!;
                                if (nextAddress.isNotEmpty) _studentAddress = nextAddress;
                                if (nextCity.isNotEmpty) _studentCity = nextCity;
                                if (selectedState != null) _studentState = selectedState!;
                                if (nextPin.length == 6) _studentPincode = nextPin;
                                if (tempPhotoUrl != null && tempPhotoUrl!.trim().isNotEmpty) {
                                  _studentPhotoUrl = _resolvePhotoUrl(tempPhotoUrl);
                                }
                              });
                              await AuthStorage.saveStudentProfile(
                                studentCode: _studentCode,
                                fullName: _studentName,
                                examCategory: _examCategory,
                                emergencyContact: _emergencyContact,
                                gender: _gender,
                                avatarUrl: tempPhotoUrl,
                                address: _studentAddress.isNotEmpty ? _studentAddress : null,
                                city: _studentCity.isNotEmpty ? _studentCity : null,
                                state: _studentState.isNotEmpty ? _studentState : null,
                                pincode: _studentPincode.isNotEmpty ? _studentPincode : null,
                                latitude: editLat,
                                longitude: editLng,
                              );
                              if (tempPhotoUrl != null && tempPhotoUrl!.trim().isNotEmpty) {
                                await AuthStorage.saveStudentPhoto(tempPhotoUrl!);
                              }
                              if (!mounted) return;
                              Navigator.of(ctx).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Profile updated successfully! 🎉'),
                                  backgroundColor: AppColors.secondary,
                                ),
                              );
                            } else {
                              setModalState(() => isSaving = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(res.message ?? 'Update failed'),
                                  backgroundColor: AppColors.rose600,
                                ),
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStudentLibChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.slate600),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.slate700,
            ),
          ),
        ],
      ),
    );
  }

  void _openActiveLibraryDetails() {
    if (_activeLibraryModel != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LibraryDetailsScreen(
            libraryId: _activeLibraryModel?.id,
            initialData: _activeLibraryModel,
          ),
        ),
      );
      return;
    }
    final libId = _activeLibraryData?['id']?.toString();
    if (libId != null && libId.isNotEmpty) {
      _openLibraryDetailsById(libId);
    }
  }

  void _openLibraryDetailsById(String? id) {
    if (id == null || id.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LibraryDetailsScreen(
          libraryId: id,
        ),
      ),
    );
  }

  Widget _buildProfileRow(String label, String value, {bool isStatus = false, VoidCallback? onTap}) {
    final rowContent = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.slate400)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: isStatus
                      ? AppColors.emerald600
                      : (onTap != null ? AppColors.primary : AppColors.slate800),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_ios, size: 10, color: AppColors.primary),
              ],
            ],
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(onTap: onTap, child: rowContent);
    }
    return rowContent;
  }

  // ==========================================
  // BOTTOM NAVIGATION BAR
  // ==========================================
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: AppColors.slate200)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: _buildNavTab(StudentTab.home, Icons.home_rounded, 'Home')),
          Expanded(child: _buildNavTab(StudentTab.explore, Icons.search_rounded, 'Explore')),
          Expanded(child: _buildNavTab(StudentTab.bookings, Icons.calendar_today_rounded, 'Bookings')),
          Expanded(child: _buildNavTab(StudentTab.profile, Icons.person_rounded, 'Profile')),
        ],
      ),
    );
  }

  Widget _buildNavTab(StudentTab tab, IconData icon, String label) {
    final isActive = _activeTab == tab;
    return InkWell(
      onTap: () {
        AppHaptics.selection();
        _switchTab(tab);
        _loadStudentRequestsAndBookings();
        _loadStudentProfileData();
        if (tab == StudentTab.explore) {
          _initExploreGeoAndLoad(
            promptLocation: _detectedLat == null,
            autoSelectState: !_geoInitialized,
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: isActive ? AppColors.orange500 : AppColors.slate400,
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
                  color: isActive ? AppColors.orange500 : AppColors.slate400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // MODALS & DIALOGS
  // ==========================================
  double _scannerViewfinderSize(BuildContext ctx) {
    final size = MediaQuery.sizeOf(ctx);
    final byWidth = size.width * 0.62;
    final byHeight = size.height * 0.34;
    return (byWidth < byHeight ? byWidth : byHeight).clamp(180.0, 300.0);
  }

  void _showManualCodeInputDialog(BuildContext modalCtx, void Function(void Function()) setModalState) {
    final codeCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.slate900,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.pin_outlined, color: AppColors.orange500, size: 22),
            SizedBox(width: 8),
            Text(
              'Enter Passcode',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the 6-digit dynamic passcode displayed on the library owner\'s Attendance QR screen:',
              style: TextStyle(color: AppColors.slate300, fontSize: 12),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              onSubmitted: (val) {
                final code = val.trim();
                if (code.length == 6) {
                  Navigator.of(dlgCtx).pop();
                  _handleQrAttendanceScan(code, setModalState);
                }
              },
              onChanged: (val) {
                if (val.trim().length == 6) {
                  Navigator.of(dlgCtx).pop();
                  _handleQrAttendanceScan(val.trim(), setModalState);
                }
              },
              maxLength: 6,
              autofocus: true,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                letterSpacing: 6,
                fontWeight: FontWeight.w900,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                counterText: '',
                hintText: '000000',
                hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 6),
                filled: true,
                fillColor: AppColors.slate800,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppColors.orange500, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text('Cancel', style: TextStyle(color: AppColors.slate400)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            onPressed: () {
              final code = codeCtrl.text.trim();
              if (code.length == 6) {
                Navigator.of(dlgCtx).pop();
                _handleQrAttendanceScan(code, setModalState);
              }
            },
            child: const Text('Verify & Punch In', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _openScannerModal() {
    setState(() {
      _scannerStage = 'aiming';
      _torchOn = false;
    });

    final MobileScannerController scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Dialog(
            backgroundColor: AppColors.slate950,
            insetPadding: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
            child: Container(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'LIBRARY ATTENDANCE',
                            style: TextStyle(
                              color: AppColors.orange400,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                            ),
                          ),
                          Text(
                            'Scan Standee QR',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          IconButton(
                            onPressed: () {
                              scannerController.toggleTorch();
                              setModalState(() => _torchOn = !_torchOn);
                            },
                            icon: Icon(
                              Icons.bolt,
                              color: _torchOn ? AppColors.amber400 : Colors.white,
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            icon: const Icon(Icons.close, color: Colors.white),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  if (_scannerStage != 'success') ...[
                    // Real Camera Viewfinder box
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        // Scales with the screen: larger on big phones/tablets,
                        // still fits short screens without overflowing the dialog.
                        width: _scannerViewfinderSize(ctx),
                        height: _scannerViewfinderSize(ctx),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _torchOn ? AppColors.amber400 : AppColors.orange500,
                            width: 2.5,
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            MobileScanner(
                              controller: scannerController,
                              onDetect: (capture) {
                                if (_scannerStage == 'scanning' || _scannerStage == 'success') return;
                                final barcodes = capture.barcodes;
                                for (final barcode in barcodes) {
                                  final raw = barcode.rawValue;
                                  if (raw != null && raw.trim().isNotEmpty) {
                                    _handleQrAttendanceScan(raw.trim(), setModalState);
                                    break;
                                  }
                                }
                              },
                              errorBuilder: (context, error) {
                                return Container(
                                  color: Colors.black87,
                                  padding: const EdgeInsets.all(16),
                                  alignment: Alignment.center,
                                  child: const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.videocam_off_rounded, color: Colors.white54, size: 36),
                                      SizedBox(height: 8),
                                      Text(
                                        'Camera Viewfinder',
                                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Point camera at library standee QR or use button below',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: AppColors.slate400, fontSize: 10),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            if (_scannerStage == 'scanning')
                              Container(
                                color: Colors.black54,
                                child: const Center(
                                  child: CircularProgressIndicator(color: AppColors.orange500),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.qr_code_scanner_rounded,
                            size: 16,
                            color: _isCheckedIn ? AppColors.emerald500 : AppColors.orange500,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _isCheckedIn
                                  ? 'Point camera at Gate Standee QR or punch out below'
                                  : 'Point camera at library Gate Standee QR or Dynamic QR',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.slate300,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_isCheckedIn) ...[
                      CustomButton(
                        label: 'Punch Out (Mark Exit)',
                        onPressed: () {
                          _performPunchOut();
                          Navigator.of(ctx).pop();
                        },
                      ),
                    ] else ...[
                      TextButton.icon(
                        onPressed: () => _showManualCodeInputDialog(ctx, setModalState),
                        icon: const Icon(Icons.pin_outlined, size: 16, color: AppColors.orange400),
                        label: const Text(
                          'Enter 6-Digit Attendance Code',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.orange400,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ] else ...[
                    // Success View
                    Container(
                      width: 60,
                      height: 60,
                      decoration: const BoxDecoration(
                        color: AppColors.emerald500,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.check, color: Colors.white, size: 36),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _isCheckedIn ? 'Marked as PRESENT! 🎉' : 'Punch Out Recorded',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isCheckedIn
                          ? 'Attendance recorded and synced with library owner.'
                          : 'Exit time recorded. Have a great day!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.slate300, fontSize: 12),
                    ),
                    const SizedBox(height: 20),
                    CustomButton(
                      label: 'Done · Back to Home',
                      variant: ButtonVariant.secondary,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    ).then((_) {
      scannerController.dispose();
    });
  }

  void _openRenewPlanModal() {
    final libraryId = (_activeMembershipData?['libraryId'] ?? _activeLibraryModel?.id ?? '').toString().trim();
    final currentPlanName = (_activeMembershipData?['planName'] ?? '').toString().trim();
    final fallbackMonthlyFee = (_activeMembershipData?['monthlyFee'] as num?)?.toDouble() ??
        double.tryParse(_activeMembershipData?['monthlyFee']?.toString() ?? '') ??
        (_activeLibraryModel?.monthlyPrice ?? 0.0);
    final seatLabel = (_activeMembershipData?['seatNumber'] ?? _activeMembershipData?['seatLabel'] ?? '').toString().trim();

    String selectedPaymentMethod = 'UPI_QR';
    bool isSubmitting = false;
    bool loadingPlans = libraryId.isNotEmpty;
    bool fetchTriggered = false;
    List<LibraryPlanItem> fetchedPlans = [];
    LibraryPlanItem? selectedPlan;
    String? plansError;
    Map<String, dynamic>? renewalResult;
    Uint8List? qrBytes;
    bool loadingQr = false;
    String? qrError;

    String formatPrice(double val) {
      if (val <= 0) return 'See Invoice';
      return LibraryPlanItem.formatInr(val);
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setRenewState) {
          if (libraryId.isNotEmpty && !fetchTriggered) {
            fetchTriggered = true;
            Future.microtask(() async {
              final res = await ApiService.getLibraryPlans(libraryId);
              if (!ctx.mounted) return;
              setRenewState(() {
                loadingPlans = false;
                if (res.success && res.data != null) {
                  fetchedPlans = res.data!
                      .map(LibraryPlanItem.fromJson)
                      .where((p) => p.isActive)
                      .toList();
                  if (fetchedPlans.isNotEmpty) {
                    selectedPlan = fetchedPlans.firstWhere(
                      (p) => p.matchesPlanName(currentPlanName),
                      orElse: () => fetchedPlans.first,
                    );
                    if (!selectedPlan!.availableDurations.contains(_selectedPlanDuration)) {
                      _selectedPlanDuration = '1m';
                    }
                  }
                } else {
                  plansError = res.message;
                }
              });
            });
          }

          final activePlan = selectedPlan;
          final effectiveMonthly = activePlan?.price1m ?? fallbackMonthlyFee;
          final price1m = activePlan?.feeForDuration('1m') ?? effectiveMonthly;
          final show3m = activePlan == null || activePlan.has3mPlan;
          final show6m = activePlan == null || activePlan.has6mPlan;
          final price3m = activePlan != null
              ? (activePlan.has3mPlan ? activePlan.feeForDuration('3m') : 0.0)
              : (effectiveMonthly * 3 * 0.95);
          final price6m = activePlan != null
              ? (activePlan.has6mPlan ? activePlan.feeForDuration('6m') : 0.0)
              : (effectiveMonthly * 6 * 0.90);

          final durationOptions = [
            {
              'id': '1m',
              'title': '1 Month Renewal',
              'amount': price1m,
              'price': formatPrice(price1m),
              'tag': activePlan?.durationBadge('1m') ?? 'Standard Plan',
              'detail': '30 Days · ${activePlan?.shiftTiming ?? (_activeMembershipData?['shiftTiming']?.toString() ?? 'Standard Shift')}',
            },
            if (show3m)
              {
                'id': '3m',
                'title': '3 Months (Quarterly)',
                'amount': price3m,
                'price': formatPrice(price3m),
                'tag': activePlan != null
                    ? (activePlan.discountPercentFor('3m') > 0
                        ? 'Save ${activePlan.discountPercentFor('3m')}%'
                        : activePlan.durationBadge('3m'))
                    : 'Save 5%',
                'detail': '90 Days · ₹${(price3m / 3).round()}/mo effective',
              },
            if (show6m)
              {
                'id': '6m',
                'title': '6 Months (Semester)',
                'amount': price6m,
                'price': formatPrice(price6m),
                'tag': activePlan != null
                    ? (activePlan.discountPercentFor('6m') > 0
                        ? 'Save ${activePlan.discountPercentFor('6m')}%'
                        : activePlan.durationBadge('6m'))
                    : 'Save 10%',
                'detail': '180 Days · ₹${(price6m / 6).round()}/mo effective',
              },
          ];

          final effectiveSelectedDuration = durationOptions.any((d) => d['id'] == _selectedPlanDuration)
              ? _selectedPlanDuration
              : '1m';

          Future<void> onSubmit() async {
            if (isSubmitting) return;
            final chosenOpt = durationOptions.firstWhere(
              (d) => d['id'] == effectiveSelectedDuration,
              orElse: () => durationOptions.first,
            );
            final chosenAmount = chosenOpt['amount'] as double;
            setRenewState(() {
              isSubmitting = true;
              qrError = null;
            });
            final data = await _submitRealPlanRenewal(
              duration: effectiveSelectedDuration,
              paymentMethod: selectedPaymentMethod,
              planId: activePlan?.id,
              amountPaid: chosenAmount > 0 ? chosenAmount : null,
            );
            if (!ctx.mounted) return;
            if (data == null) {
              setRenewState(() => isSubmitting = false);
              return;
            }
            final invoiceId = data['invoiceId']?.toString();
            setRenewState(() {
              isSubmitting = false;
              renewalResult = data;
              loadingQr = selectedPaymentMethod == 'UPI_QR' && invoiceId != null && invoiceId.isNotEmpty;
            });
            if (selectedPaymentMethod == 'UPI_QR' && invoiceId != null && invoiceId.isNotEmpty) {
              final qrRes = await ApiService.getInvoiceUpiQrBytes(invoiceId);
              if (!ctx.mounted) return;
              setRenewState(() {
                loadingQr = false;
                if (qrRes.success && qrRes.data != null) {
                  qrBytes = qrRes.data;
                } else {
                  qrError = qrRes.message ?? 'Owner UPI QR not configured yet. Please pay via Cash.';
                }
              });
            }
          }

          return Dialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'EXTEND VALIDITY',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: AppColors.orange500,
                                letterSpacing: 1,
                              ),
                            ),
                            Text(
                              seatLabel.isNotEmpty ? 'Renew Plan · $seatLabel' : 'Renew Membership Plan',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.slate900,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (renewalResult != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.emerald50,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.emerald200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (renewalResult!['invoiceNumber'] != null)
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Invoice: ${renewalResult!['invoiceNumber']}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.emerald700,
                                  ),
                                ),
                                if (renewalResult!['invoiceId'] != null)
                                  InkWell(
                                    onTap: () {
                                      Navigator.of(ctx).pop();
                                      showStudentInvoiceDetailModal(
                                        context,
                                        invoiceId: renewalResult!['invoiceId'].toString(),
                                        invoiceNumber: renewalResult!['invoiceNumber']?.toString(),
                                      );
                                    },
                                    child: const Text(
                                      'View Receipt',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.primary,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          const SizedBox(height: 4),
                          Text(
                            renewalResult!['message']?.toString() ?? 'Renewal request submitted.',
                            style: const TextStyle(fontSize: 12, color: AppColors.slate700, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (selectedPaymentMethod == 'UPI_QR') ...[
                      if (loadingQr)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: CircularProgressIndicator(color: AppColors.indigo600),
                          ),
                        )
                      else if (qrBytes != null)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppColors.slate200),
                            ),
                            child: Image.memory(qrBytes!, width: 180, height: 180, fit: BoxFit.contain),
                          ),
                        )
                      else if (qrError != null)
                        Text(
                          qrError!,
                          style: const TextStyle(fontSize: 11, color: AppColors.orange600, fontWeight: FontWeight.w700),
                        ),
                      const SizedBox(height: 14),
                    ],
                    if (renewalResult!['invoiceId'] != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            showStudentInvoiceDetailModal(
                              context,
                              invoiceId: renewalResult!['invoiceId'].toString(),
                              invoiceNumber: renewalResult!['invoiceNumber']?.toString(),
                            );
                          },
                          icon: const Icon(Icons.receipt_long_rounded, size: 16),
                          label: const Text('View Official Invoice Receipt'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    CustomButton(
                      label: 'Done',
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ] else if (loadingPlans) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator(color: AppColors.orange500)),
                    ),
                  ] else ...[
                    if (fetchedPlans.isNotEmpty) ...[
                      const Text(
                        'LIBRARY SHIFT PLAN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: AppColors.slate500,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: fetchedPlans.map((plan) {
                            final isPlanSel = activePlan?.id == plan.id;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(
                                  '${plan.name} · ${LibraryPlanItem.formatInr(plan.price1m)}/mo',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isPlanSel ? FontWeight.w800 : FontWeight.w600,
                                    color: isPlanSel ? Colors.white : AppColors.slate800,
                                  ),
                                ),
                                selected: isPlanSel,
                                selectedColor: AppColors.slate900,
                                backgroundColor: AppColors.slate50,
                                onSelected: (_) => setRenewState(() {
                                  selectedPlan = plan;
                                  if (!plan.availableDurations.contains(_selectedPlanDuration)) {
                                    _selectedPlanDuration = '1m';
                                  }
                                }),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      if (activePlan != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          '${activePlan.shiftTiming}${activePlan.hasReservedSeat ? " · Dedicated Seat" : " · Floating Seat"}${activePlan.hasLocker ? " · Locker Included" : ""}',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.slate600),
                        ),
                      ],
                      const SizedBox(height: 12),
                    ] else if (plansError != null) ...[
                      Text(
                        'Using library base tariff ($plansError)',
                        style: const TextStyle(fontSize: 10.5, color: AppColors.slate500),
                      ),
                      const SizedBox(height: 8),
                    ],
                    ...durationOptions.map((p) {
                      final id = p['id'] as String;
                      final isSel = effectiveSelectedDuration == id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => setRenewState(() => _selectedPlanDuration = id),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isSel ? AppColors.orange50 : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isSel ? AppColors.orange500 : AppColors.slate200,
                              width: isSel ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    p['title'] as String,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.slate900,
                                    ),
                                  ),
                                  InkWell(
                                    onTap: (p['amount'] as double) <= 0
                                        ? () {
                                            Navigator.of(ctx).pop();
                                            showStudentInvoicesModal(context);
                                          }
                                        : null,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          p['price'] as String,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                            color: (p['amount'] as double) <= 0 ? AppColors.primary : AppColors.orange600,
                                            decoration: (p['amount'] as double) <= 0 ? TextDecoration.underline : null,
                                          ),
                                        ),
                                        if ((p['amount'] as double) <= 0) ...[
                                          const SizedBox(width: 4),
                                          const Icon(Icons.receipt_long_rounded, size: 14, color: AppColors.primary),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      p['detail'] as String,
                                      style: const TextStyle(fontSize: 10, color: AppColors.slate500),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    p['tag'] as String,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.emerald600,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    const Text(
                      'PAYMENT METHOD',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate500,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Owner UPI QR'),
                            selected: selectedPaymentMethod == 'UPI_QR',
                            onSelected: (_) => setRenewState(() => selectedPaymentMethod = 'UPI_QR'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Text('Cash at Desk'),
                            selected: selectedPaymentMethod == 'CASH',
                            onSelected: (_) => setRenewState(() => selectedPaymentMethod = 'CASH'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    CustomButton(
                      label: isSubmitting ? 'Generating Renewal Invoice...' : 'Confirm & Renew Plan',
                      onPressed: isSubmitting ? null : onSubmit,
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          showStudentInvoicesModal(context);
                        },
                        icon: const Icon(Icons.receipt_long_rounded, size: 15, color: AppColors.primary),
                        label: const Text(
                          'View Past Invoices & Receipts',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openNotificationsModal() {
    showNotificationsModal(
      context,
      onUnreadCountChanged: (count) {
        if (mounted) {
          setState(() => _unreadNotifications = count);
        }
      },
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 3, backgroundColor: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: AppColors.slate600,
          ),
        ),
      ],
    );
  }
}
