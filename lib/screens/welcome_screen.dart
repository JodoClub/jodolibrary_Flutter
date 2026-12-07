import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/api_service.dart';
import '../services/google_auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import 'enquiry_screen.dart';

class WelcomeScreen extends StatefulWidget {
  final VoidCallback onMobileLogin;
  final void Function(UserRole role, AccountType accountType) onLoginSuccess;
  final ValueChanged<GoogleAuthResult> onNeedsRoleSelection;

  const WelcomeScreen({
    super.key,
    required this.onMobileLogin,
    required this.onLoginSuccess,
    required this.onNeedsRoleSelection,
  });

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  bool _isGoogleLoading = false;
  late final AnimationController _entranceController;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<Offset> _logoSlide;
  late final Animation<double> _contentFade;
  late final Animation<Offset> _contentSlide;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );

    _logoFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.65, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutBack),
      ),
    );
    _logoSlide = Tween<Offset>(
      begin: const Offset(0, -0.14),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic),
      ),
    );

    _contentFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.25, 1.0, curve: Curves.easeOut),
    );
    _contentSlide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.25, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() => _isGoogleLoading = true);

    try {
      final googleResult = await GoogleAuthService.signInWithGoogle();
      if (googleResult == null) {
        if (mounted) setState(() => _isGoogleLoading = false);
        return;
      }

      final res = await ApiService.googleLogin(idToken: googleResult.idToken);

      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      if (res.success && res.data != null) {
        final accountTypeStr = res.data!['accountType']?.toString() ?? 'needs_role';
        if (accountTypeStr == 'needs_role') {
          widget.onNeedsRoleSelection(googleResult);
          return;
        }
        final userMap = res.data!['user'] as Map<String, dynamic>?;
        final roleStr = userMap?['role']?.toString().toUpperCase();
        final resolvedRole = roleStr == 'ADMIN' ? UserRole.admin : UserRole.student;
        final accountType = accountTypeStr == 'returning' ? AccountType.returning : AccountType.firstTime;
        widget.onLoginSuccess(resolvedRole, accountType);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message ?? 'Google Sign-in failed. Please try again.'),
            backgroundColor: AppColors.rose600,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGoogleLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sign-in error: ${e.toString()}'),
          backgroundColor: AppColors.rose600,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 40,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 16),

                      // Animated Brand Logo Entrance
                      FadeTransition(
                        opacity: _logoFade,
                        child: SlideTransition(
                          position: _logoSlide,
                          child: ScaleTransition(
                            scale: _logoScale,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppColors.slate50,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: AppColors.slate200),
                                ),
                                child: const BrandLogo(height: 50),
                              ),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 30),

                      // Clean Editorial Content & Actions
                      FadeTransition(
                        opacity: _contentFade,
                        child: SlideTransition(
                          position: _contentSlide,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'One app for study\ndesks & libraries.',
                                style: TextStyle(
                                  fontSize: 31,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.slate900,
                                  height: 1.15,
                                  letterSpacing: -0.9,
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'Sign in to open your Student or Library Owner dashboard, or create a new profile in under a minute.',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.slate600,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 24),

                              // Understated Capability Strip (clean hairline border, no loud card)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                                decoration: BoxDecoration(
                                  color: AppColors.slate50,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.slate200),
                                ),
                                child: const Row(
                                  children: [
                                    Expanded(
                                      child: _CapabilityItem(
                                        icon: Icons.qr_code_scanner_rounded,
                                        title: 'QR Attendance',
                                      ),
                                    ),
                                    _HairlineVDivider(),
                                    Expanded(
                                      child: _CapabilityItem(
                                        icon: Icons.chair_alt_rounded,
                                        title: 'Seat Tracking',
                                      ),
                                    ),
                                    _HairlineVDivider(),
                                    Expanded(
                                      child: _CapabilityItem(
                                        icon: Icons.receipt_long_rounded,
                                        title: 'Fee Receipts',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const Spacer(),
                      const SizedBox(height: 28),

                      // Primary Auth Controls (Single Google CTA + Single Mobile/Password CTA)
                      FadeTransition(
                        opacity: _contentFade,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Continue with Google (Student or Owner detected automatically)
                            SizedBox(
                              height: 54,
                              child: OutlinedButton(
                                onPressed: _isGoogleLoading ? null : _handleGoogleSignIn,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: AppColors.slate900,
                                  side: const BorderSide(color: AppColors.slate300, width: 1.3),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 0,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_isGoogleLoading)
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AppColors.indigo950,
                                        ),
                                      )
                                    else
                                      const _GoogleGMark(),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          _isGoogleLoading ? 'Connecting Google...' : 'Continue with Google',
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.slate900,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 14),
                            const Row(
                              children: [
                                Expanded(child: Divider(color: AppColors.slate200, thickness: 1)),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Text(
                                    'or',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.slate400,
                                    ),
                                  ),
                                ),
                                Expanded(child: Divider(color: AppColors.slate200, thickness: 1)),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // 2. Login with Mobile & Password (Single button, auto-routes by account role)
                            SizedBox(
                              height: 54,
                              child: ElevatedButton(
                                onPressed: _isGoogleLoading ? null : widget.onMobileLogin,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.indigo950,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.phone_android_rounded, size: 18, color: Colors.white),
                                    SizedBox(width: 10),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Login with Mobile & Password',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.white,
                                            letterSpacing: -0.2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 12),
                            const Text(
                              'New to JodoLibrary? Continue with Google to set up your Student or Library Owner account.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.slate500,
                                height: 1.4,
                              ),
                            ),

                            const SizedBox(height: 20),

                            // Minimal Library Listing / Contact Link
                            InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const EnquiryScreen()),
                                );
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: AppColors.slate50,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.slate200),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.storefront_outlined, size: 18, color: AppColors.indigo950),
                                    SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Want to list your library or have an enquiry? Contact us',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.slate700,
                                        ),
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.slate400),
                                  ],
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
            );
          },
        ),
      ),
    );
  }
}

class _CapabilityItem extends StatelessWidget {
  final IconData icon;
  final String title;

  const _CapabilityItem({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 15, color: AppColors.indigo950),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.slate700,
            ),
          ),
        ),
      ],
    );
  }
}

class _HairlineVDivider extends StatelessWidget {
  const _HairlineVDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 18,
      color: AppColors.slate200,
      margin: const EdgeInsets.symmetric(horizontal: 6),
    );
  }
}

class _GoogleGMark extends StatelessWidget {
  const _GoogleGMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(painter: _GoogleGPainter()),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.2;
    final rect = Rect.fromLTWH(
      strokeWidth / 2,
      strokeWidth / 2,
      size.width - strokeWidth,
      size.height - strokeWidth,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    // Red top-right
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.95, false, paint);
    // Yellow left
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.4, 1.35, false, paint);
    // Green bottom
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.7, false, paint);
    // Blue right + horizontal bar
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.05, 0.8, false, paint);
    canvas.drawLine(
      Offset(size.width * 0.52, size.height * 0.5),
      Offset(size.width * 0.94, size.height * 0.5),
      paint..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
