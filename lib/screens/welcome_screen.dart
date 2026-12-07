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

  static const Color _forestGreen = Color(0xFF0A5C36);
  static const Color _accentGreen = Color(0xFF167B3E);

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
      begin: const Offset(-0.08, -0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic),
      ),
    );

    _contentFade = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.22, 1.0, curve: Curves.easeOut),
    );
    _contentSlide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.22, 1.0, curve: Curves.easeOutCubic),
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
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Split Hero with Animated Logo, Editorial Heading & Curved Study Girl Illustration
              _buildSplitHero(),

              const SizedBox(height: 16),

              // 2. Four Feature Highlights Row
              FadeTransition(
                opacity: _contentFade,
                child: SlideTransition(
                  position: _contentSlide,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Expanded(
                          child: _FeatureMiniCard(
                            icon: Icons.location_on_outlined,
                            iconColor: Color(0xFF16A34A),
                            tintBg: Color(0xFFF2FBF5),
                            title: 'Find Libraries\nNear You',
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: _FeatureMiniCard(
                            icon: Icons.event_available_rounded,
                            iconColor: Color(0xFF2563EB),
                            tintBg: Color(0xFFF0F7FF),
                            title: 'Book & Track\nYour Seat',
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: _FeatureMiniCard(
                            icon: Icons.receipt_long_rounded,
                            iconColor: Color(0xFFEA580C),
                            tintBg: Color(0xFFFFF8EE),
                            title: 'Digital\nFee Receipts',
                          ),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: _FeatureMiniCard(
                            icon: Icons.notifications_none_rounded,
                            iconColor: Color(0xFF7C3AED),
                            tintBg: Color(0xFFF6F3FF),
                            title: 'Reminders &\nUpdates',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // 3. Action Controls (Single Google + Single Mobile/Password)
              FadeTransition(
                opacity: _contentFade,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: _isGoogleLoading ? null : _handleGoogleSignIn,
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.slate900,
                            side: const BorderSide(color: AppColors.slate300, width: 1.25),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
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
                                  child: CircularProgressIndicator(strokeWidth: 2, color: _forestGreen),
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
                            padding: EdgeInsets.symmetric(horizontal: 14),
                            child: Text(
                              'or',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate500,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: AppColors.slate200, thickness: 1)),
                        ],
                      ),
                      const SizedBox(height: 14),

                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: _isGoogleLoading ? null : widget.onMobileLogin,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _forestGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.smartphone_rounded, size: 19, color: Colors.white),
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
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // 4. Clean Location & Study Hubs Illustration Strip
              FadeTransition(
                opacity: _contentFade,
                child: SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: CustomPaint(painter: _LibraryLocationStripPainter()),
                ),
              ),

              // 5. Bottom Library Owner Enquiry Card
              FadeTransition(
                opacity: _contentFade,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2FAF5),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFD5EEDD)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFD5EEDD)),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(Icons.storefront_outlined, size: 22, color: _forestGreen),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Are you a Library Owner?',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.slate900,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: 2),
                              Text(
                                'List your library, manage seats & reach students.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.slate600,
                                  height: 1.3,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const EnquiryScreen()),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _accentGreen,
                            side: const BorderSide(color: Color(0xFF4ADE80), width: 1.1),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            minimumSize: const Size(0, 34),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'List Library →',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _forestGreen,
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
        ),
      ),
    );
  }

  Widget _buildSplitHero() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final heroW = constraints.maxWidth.clamp(300.0, 640.0);
        return Stack(
          children: [
            // Soft mint wave accent band along the bottom of hero
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 44,
              child: CustomPaint(painter: _HeroGreenWavePainter()),
            ),

            // Right curved study-girl illustration
            Positioned(
              top: 0,
              right: 0,
              bottom: 10,
              width: heroW * 0.56,
              child: ClipPath(
                clipper: _HeroIllustrationWaveClipper(),
                child: Container(
                  color: const Color(0xFFEAF3FF),
                  child: FadeTransition(
                    opacity: _contentFade,
                    child: Transform.scale(
                      scale: 1.24,
                      alignment: const Alignment(0.12, 0.12),
                      child: Image.asset(
                        'assets/images/study_girl_hero.jpg',
                        fit: BoxFit.cover,
                        alignment: Alignment.center,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Left editorial headline + animated brand logo (flows naturally to prevent clipping/overflow)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 288),
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 16, heroW * 0.48, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FadeTransition(
                      opacity: _logoFade,
                      child: SlideTransition(
                        position: _logoSlide,
                        child: ScaleTransition(
                          scale: _logoScale,
                          child: const BrandLogo(height: 36),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FadeTransition(
                      opacity: _contentFade,
                      child: SlideTransition(
                        position: _contentSlide,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  RichText(
                                    text: const TextSpan(
                                      text: 'One app for ',
                                      style: TextStyle(
                                        fontSize: 21,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF0F1D3A),
                                        height: 1.16,
                                        letterSpacing: -0.5,
                                      ),
                                      children: [
                                        TextSpan(
                                          text: 'study\n',
                                          style: TextStyle(color: Color(0xFF1D5CD7)),
                                        ),
                                        TextSpan(
                                          text: 'desks ',
                                          style: TextStyle(color: _accentGreen),
                                        ),
                                        TextSpan(
                                          text: '& ',
                                          style: TextStyle(color: Color(0xFF0F1D3A)),
                                        ),
                                        TextSpan(
                                          text: 'libraries.',
                                          style: TextStyle(color: _accentGreen),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  SizedBox(
                                    width: 58,
                                    height: 6,
                                    child: CustomPaint(painter: _YellowCurveUnderlinePainter()),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'For students & library owners — discover nearby desks, mark attendance, and manage fees.',
                              style: TextStyle(
                                fontSize: 11.8,
                                fontWeight: FontWeight.w500,
                                color: AppColors.slate600,
                                height: 1.42,
                              ),
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _YellowCurveUnderlinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(1, size.height * 0.85)
      ..quadraticBezierTo(size.width * 0.48, 0, size.width - 1, size.height * 0.45);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFFACC15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FeatureMiniCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color tintBg;
  final String title;

  const _FeatureMiniCard({
    required this.icon,
    required this.iconColor,
    required this.tintBg,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.slate200.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: AppColors.slate900.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tintBg,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.slate800,
                height: 1.22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroIllustrationWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.24, 0)
      ..cubicTo(w * 0.02, h * 0.22, w * 0.18, h * 0.48, w * 0.06, h * 0.75)
      ..quadraticBezierTo(0, h * 0.90, w * 0.04, h * 0.95)
      ..quadraticBezierTo(w * 0.48, h * 0.90, w, h * 0.98)
      ..lineTo(w, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _HeroGreenWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      ..moveTo(0, h * 0.65)
      ..quadraticBezierTo(w * 0.28, h * 0.42, w * 0.54, h * 0.55)
      ..quadraticBezierTo(w * 0.80, h * 0.68, w, h * 0.48)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFFFFFFF), Color(0xFFDCFCE7), Color(0xFFC7F6B6)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(path, paint);

    // Mask bottom edge cleanly into white below the wave
    final bottomMask = Path()
      ..moveTo(0, h * 0.78)
      ..quadraticBezierTo(w * 0.32, h * 0.58, w * 0.60, h * 0.72)
      ..quadraticBezierTo(w * 0.84, h * 0.84, w, h * 0.68)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(bottomMask, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _LibraryLocationStripPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft mint horizon band
    final horizon = Path()
      ..moveTo(0, h * 0.78)
      ..quadraticBezierTo(w * 0.25, h * 0.56, w * 0.5, h * 0.68)
      ..quadraticBezierTo(w * 0.75, h * 0.54, w, h * 0.78)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(horizon, Paint()..color = const Color(0xFFECFDF5));

    // Left minimalist building silhouettes
    final buildingPaint = Paint()..color = const Color(0xFFDCE7F3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.08, h * 0.38, 28, h * 0.42), const Radius.circular(3)),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.16, h * 0.28, 34, h * 0.52), const Radius.circular(3)),
      buildingPaint,
    );

    // Right minimalist building silhouettes
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.74, h * 0.30, 38, h * 0.50), const Radius.circular(3)),
      buildingPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.84, h * 0.42, 26, h * 0.38), const Radius.circular(3)),
      buildingPaint,
    );

    // Left & right mini pins
    _drawMiniPin(canvas, Offset(w * 0.33, h * 0.46), const Color(0xFF16A34A));
    _drawMiniPin(canvas, Offset(w * 0.67, h * 0.46), const Color(0xFF22C55E));

    // Dotted route arcs from side pins to center pin
    final dotPaint = Paint()
      ..color = const Color(0xFF86EFAC)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    for (int i = 0; i <= 8; i++) {
      final t = i / 8;
      final lx = w * 0.34 + (w * 0.14) * t;
      final ly = h * 0.48 - 10 * (1 - (2 * t - 1) * (2 * t - 1));
      canvas.drawCircle(Offset(lx, ly), 1.3, dotPaint..style = PaintingStyle.fill);

      final rx = w * 0.52 + (w * 0.14) * t;
      final ry = h * 0.48 - 10 * (1 - (2 * t - 1) * (2 * t - 1));
      canvas.drawCircle(Offset(rx, ry), 1.3, dotPaint);
    }

    // Center radar rings + hero pin
    final cx = w * 0.5;
    final cy = h * 0.66;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, cy), width: 46, height: 12),
      Paint()
        ..color = const Color(0xFF86EFAC)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final pinPaint = Paint()..color = const Color(0xFF0E9F4A);
    final pinCenter = Offset(cx, h * 0.34);
    canvas.drawCircle(pinCenter, 13, pinPaint);
    final tail = Path()
      ..moveTo(cx - 10, h * 0.40)
      ..lineTo(cx, cy - 2)
      ..lineTo(cx + 10, h * 0.40)
      ..close();
    canvas.drawPath(tail, pinPaint);
    canvas.drawCircle(pinCenter, 7.5, Paint()..color = Colors.white);
    canvas.drawRect(
      Rect.fromCenter(center: pinCenter, width: 7.5, height: 5.5),
      Paint()..color = const Color(0xFF0E9F4A),
    );
  }

  void _drawMiniPin(Canvas canvas, Offset center, Color color) {
    canvas.drawCircle(center, 6.5, Paint()..color = color);
    canvas.drawCircle(center, 2.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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

    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.95, false, paint);
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.4, 1.35, false, paint);
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.7, false, paint);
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
