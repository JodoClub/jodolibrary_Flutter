import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import '../models/app_models.dart';

/// Centralized Firebase Crashlytics and Firebase Analytics wrapper.
///
/// All operations safely no-op when Firebase has not been initialized (such as
/// inside headless widget/unit tests) and disable noisy collection in debug mode.
class TelemetryService {
  TelemetryService._();

  static final TelemetryService instance = TelemetryService._();

  bool get _isFirebaseReady => Firebase.apps.isNotEmpty;

  /// Wires global Flutter and Dart async error handlers to Crashlytics and
  /// enables Analytics collection for release/profile builds.
  Future<void> initialize() async {
    if (!_isFirebaseReady) return;

    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);

      FlutterError.onError = (FlutterErrorDetails details) {
        if (kDebugMode) {
          FlutterError.presentError(details);
        } else {
          crashlytics.recordFlutterFatalError(details);
        }
      };

      PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
        if (kDebugMode) {
          return false;
        }
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };

      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(!kDebugMode);
      if (!kDebugMode) {
        await analytics.logAppOpen();
      }
    } catch (e) {
      debugPrint('[Telemetry] Initialization skipped: $e');
    }
  }

  /// Returns a [FirebaseAnalyticsObserver] when Firebase is active, or `null`
  /// in test environments.
  NavigatorObserver? buildNavigatorObserver() {
    if (!_isFirebaseReady) return null;
    return FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance);
  }

  /// Associates non-PII user identifier and role with telemetry sessions.
  Future<void> setUserContext({String? userId, UserRole? role}) async {
    if (!_isFirebaseReady) return;
    try {
      final roleName = role == UserRole.admin ? 'library_owner' : 'student';
      final crashlytics = FirebaseCrashlytics.instance;
      if (userId != null && userId.isNotEmpty) {
        await crashlytics.setUserIdentifier(userId);
      }
      if (role != null) {
        await crashlytics.setCustomKey('user_role', roleName);
      }
      final analytics = FirebaseAnalytics.instance;
      if (userId != null && userId.isNotEmpty) {
        await analytics.setUserId(id: userId);
      }
      if (role != null) {
        await analytics.setUserProperty(name: 'user_role', value: roleName);
      }
    } catch (e) {
      debugPrint('[Telemetry] Failed to set user context: $e');
    }
  }

  /// Clears user identity markers on logout or session expiry.
  Future<void> clearUserContext() async {
    if (!_isFirebaseReady) return;
    try {
      await FirebaseCrashlytics.instance.setUserIdentifier('');
      await FirebaseAnalytics.instance.setUserId(id: null);
    } catch (e) {
      debugPrint('[Telemetry] Failed to clear user context: $e');
    }
  }

  /// Logs a custom non-fatal exception to Crashlytics.
  Future<void> recordError(
    Object error,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) async {
    if (!_isFirebaseReady || kDebugMode) return;
    try {
      await FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: fatal,
      );
    } catch (e) {
      debugPrint('[Telemetry] recordError failed: $e');
    }
  }

  /// Logs a named Analytics event when running in non-debug builds.
  Future<void> logEvent(
    String name, {
    Map<String, Object>? parameters,
  }) async {
    if (!_isFirebaseReady || kDebugMode) return;
    try {
      await FirebaseAnalytics.instance.logEvent(
        name: name,
        parameters: parameters,
      );
    } catch (e) {
      debugPrint('[Telemetry] logEvent failed: $e');
    }
  }
}
