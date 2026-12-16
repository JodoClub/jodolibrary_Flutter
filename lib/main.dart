import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/app_models.dart';
import 'screens/dashboard_landing_screen.dart';
import 'screens/mobile_screen.dart';
import 'screens/owner_setup_screen.dart';
import 'screens/partner_home_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/student_home_screen.dart';
import 'screens/student_setup_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/api_service.dart';
import 'services/auth_storage.dart';
import 'services/google_auth_service.dart';
import 'services/network_service.dart';
import 'services/notification_service.dart';
import 'services/telemetry_service.dart';
import 'theme/app_theme.dart';
import 'widgets/double_back_exit_scope.dart';

/// Widest the app content grows on tablets / foldables / desktop windows.
const double kMaxContentWidth = 640;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Layouts are designed for portrait phones; lock until landscape is supported.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  try {
    await Firebase.initializeApp();
    await TelemetryService.instance.initialize();
  } catch (e, st) {
    debugPrint('[Firebase] Startup initialization error: $e\n$st');
  }

  try {
    NetworkService.instance.initialize();
  } catch (e) {
    debugPrint('[Network] Initialization error: $e');
  }

  try {
    NotificationService.instance.initialize();
  } catch (e) {
    debugPrint('[FCM] NotificationService init error: $e');
  }

  runApp(const JodoApp());
}

class JodoApp extends StatelessWidget {
  const JodoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final analyticsObserver = TelemetryService.instance.buildNavigatorObserver();
    return MaterialApp(
      title: 'JodoLibrary',
      debugShowCheckedModeBanner: false,
      navigatorKey: NetworkService.navigatorKey,
      scaffoldMessengerKey: NetworkService.scaffoldMessengerKey,
      navigatorObservers: [
        ?analyticsObserver,
      ],
      theme: AppTheme.lightTheme,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final clampedScaler = mediaQuery.textScaler.clamp(
          minScaleFactor: 0.85,
          maxScaleFactor: 1.10,
        );
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: clampedScaler),
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: Stack(
              children: [
                if (child != null)
                  // On wide screens keep a phone-width column centred instead of
                  // stretching every screen edge to edge.
                  ColoredBox(
                    color: AppColors.slate200,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: kMaxContentWidth),
                        child: child,
                      ),
                    ),
                  ),
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: OfflineBannerBar(),
                ),
              ],
            ),
          ),
        );
      },
      home: const JodoRootFlow(),
    );
  }
}

class JodoRootFlow extends StatefulWidget {
  const JodoRootFlow({super.key});

  @override
  State<JodoRootFlow> createState() => _JodoRootFlowState();
}

class _JodoRootFlowState extends State<JodoRootFlow> {
  AppScreen _currentScreen = AppScreen.welcome;
  UserRole? _role;
  GoogleAuthResult? _pendingGoogleAuth;

  List<ActivityItem> _partnerActivities = [];

  @override
  void initState() {
    super.initState();
    ApiService.onSessionExpired = _handleSessionExpired;
    _checkSavedSession();
  }

  @override
  void dispose() {
    ApiService.onSessionExpired = null;
    super.dispose();
  }

  /// Called once when any authenticated API call returns HTTP 401.
  void _handleSessionExpired() {
    if (!mounted) return;
    final wasLoggedIn = _currentScreen != AppScreen.welcome &&
        _currentScreen != AppScreen.mobile;
    NetworkService.navigatorKey.currentState?.popUntil((r) => r.isFirst);
    TelemetryService.instance.clearUserContext();
    setState(() {
      _role = null;
      _currentScreen = AppScreen.welcome;
    });
    if (wasLoggedIn) {
      NetworkService.scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Your session has expired. Please log in again.')),
      );
    }
  }

  Future<void> _checkSavedSession() async {
    // 0. Check and purge stale build cache on new APK installations
    final cachePurged = await AuthStorage.checkAndMigrateBuildCache();
    if (cachePurged) {
      if (mounted) {
        setState(() {
          _role = null;
          _currentScreen = AppScreen.welcome;
        });
      }
      return;
    }

    final loggedIn = await AuthStorage.isLoggedIn();
    if (!loggedIn) {
      if (mounted) {
        setState(() => _currentScreen = AppScreen.welcome);
      }
      return;
    }

    final role = await AuthStorage.getRole();
    if (role == null) {
      await AuthStorage.clearSession();
      if (mounted) {
        setState(() => _currentScreen = AppScreen.welcome);
      }
      return;
    }

    // 1. ALWAYS validate active session with backend first!
    try {
      final meRes = await ApiService.getMe();
      if (!meRes.success || meRes.data == null) {
        // Token invalid, expired, or database was wiped/user removed!
        await AuthStorage.clearSession();
        if (mounted) {
          setState(() {
            _role = null;
            _currentScreen = AppScreen.welcome;
          });
        }
        return;
      }

      // Valid session verified with live backend!
      NotificationService.instance.syncTokenWithBackend();
      final user = meRes.data!['user'] as Map<String, dynamic>?;
      TelemetryService.instance.setUserContext(
        userId: user?['id']?.toString(),
        role: role,
      );
      final profile = meRes.data!['profile'] as Map<String, dynamic>?;
      bool hasProfile = role == UserRole.admin
          ? (profile?['name'] != null && profile!['name'].toString().trim().isNotEmpty)
          : (user?['name'] != null && user!['name'].toString().trim().isNotEmpty);

      if (mounted) {
        setState(() {
          _role = role;
          if (hasProfile) {
            _currentScreen = role == UserRole.admin
                ? AppScreen.partnerHome
                : AppScreen.studentHome;
          } else {
            // Authenticated, but profile setup not completed yet
            _currentScreen = role == UserRole.admin
                ? AppScreen.ownerSetup
                : AppScreen.studentSetup;
          }
        });
      }
    } catch (_) {
      // Offline fallback: ONLY if network unreachable, check local profile
      final storedProfile = await AuthStorage.getStoredProfile();
      bool hasProfile = role == UserRole.admin
          ? (storedProfile['libraryName'] != null && storedProfile['libraryName'].toString().trim().isNotEmpty)
          : (storedProfile['name'] != null && storedProfile['name'].toString().trim().isNotEmpty);

      if (mounted) {
        setState(() {
          if (hasProfile) {
            _role = role;
            _currentScreen = role == UserRole.admin
                ? AppScreen.partnerHome
                : AppScreen.studentHome;
          } else {
            _currentScreen = AppScreen.welcome;
          }
        });
      }
    }
  }

  void _handleStudentAttendanceMarked(String time, String type) {
    setState(() {
      final newActivity = ActivityItem(
        icon: type == 'check-in' ? 'check' : 'clock',
        title: 'Student ${type == 'check-in' ? "marked PRESENT (QR Scan)" : "checked out"}',
        detail: 'Today at $time',
        isHighlight: type == 'check-in',
      );
      _partnerActivities = [
        newActivity,
        ..._partnerActivities.take(9),
      ];
    });
  }

  void _openMobileLogin() {
    setState(() {
      _role = null;
      _pendingGoogleAuth = null;
      _currentScreen = AppScreen.mobile;
    });
  }

  void _onNeedsRoleSelection(GoogleAuthResult googleUser) {
    setState(() {
      _pendingGoogleAuth = googleUser;
      _currentScreen = AppScreen.roleSelection;
    });
  }

  void _onAuthComplete(UserRole role, AccountType accountType) {
    TelemetryService.instance.setUserContext(role: role);
    TelemetryService.instance.logEvent(
      'login_success',
      parameters: {'role': role.name, 'account_type': accountType.name},
    );
    setState(() {
      _role = role;
      _pendingGoogleAuth = null;
      if (accountType == AccountType.returning) {
        _currentScreen = role == UserRole.admin
            ? AppScreen.partnerHome
            : AppScreen.studentHome;
      } else {
        _currentScreen = role == UserRole.admin
            ? AppScreen.ownerSetup
            : AppScreen.studentSetup;
      }
    });
  }

  void _goTo(AppScreen screen) {
    setState(() => _currentScreen = screen);
  }

  Future<void> _restart() async {
    final libId = NotificationService.instance.subscribedLibraryId;
    if (libId != null && libId.isNotEmpty) {
      await NotificationService.instance.unsubscribeFromLibrary(libId);
    }
    await ApiService.logout();
    await TelemetryService.instance.clearUserContext();
    if (!mounted) return;
    setState(() {
      _currentScreen = AppScreen.welcome;
      _role = null;
      _pendingGoogleAuth = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_currentScreen) {
      case AppScreen.welcome:
        return DoubleBackExitScope(
          child: WelcomeScreen(
            onMobileLogin: _openMobileLogin,
            onLoginSuccess: _onAuthComplete,
            onNeedsRoleSelection: _onNeedsRoleSelection,
          ),
        );

      case AppScreen.roleSelection:
        final pending = _pendingGoogleAuth;
        if (pending == null) {
          return DoubleBackExitScope(
            child: WelcomeScreen(
              onMobileLogin: _openMobileLogin,
              onLoginSuccess: _onAuthComplete,
              onNeedsRoleSelection: _onNeedsRoleSelection,
            ),
          );
        }
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: RoleSelectionScreen(
            googleUser: pending,
            onBack: _restart,
            onRoleConfirmed: _onAuthComplete,
          ),
        );

      case AppScreen.mobile:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: MobileScreen(
            role: _role,
            onBack: _restart,
            onLoginSuccess: _onAuthComplete,
          ),
        );

      case AppScreen.ownerSetup:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: OwnerSetupScreen(
            onBack: _restart,
            onComplete: () => _goTo(AppScreen.adminDashboard),
          ),
        );

      case AppScreen.studentSetup:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: StudentSetupScreen(
            onBack: _restart,
            onComplete: () => _goTo(AppScreen.studentDashboard),
          ),
        );

      case AppScreen.adminDashboard:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: DashboardLandingScreen(
            role: UserRole.admin,
            onContinue: () => _goTo(AppScreen.partnerHome),
            onRestart: _restart,
          ),
        );

      case AppScreen.studentDashboard:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _restart();
          },
          child: DashboardLandingScreen(
            role: UserRole.student,
            onContinue: () => _goTo(AppScreen.studentHome),
            onRestart: _restart,
          ),
        );

      case AppScreen.studentHome:
        return StudentHomeScreen(
          onLogout: _restart,
          onAttendanceMarked: _handleStudentAttendanceMarked,
        );

      case AppScreen.partnerHome:
        return PartnerHomeScreen(
          onLogout: _restart,
          activities: _partnerActivities,
        );
    }
  }
}
