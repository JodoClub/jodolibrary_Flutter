import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/app_models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/brand_logo.dart';
import '../widgets/common_widgets.dart';
import '../widgets/custom_button.dart';
import 'enquiry_screen.dart';

class MobileScreen extends StatefulWidget {
  final UserRole? role;
  final VoidCallback onBack;
  final void Function(UserRole role, AccountType accountType) onLoginSuccess;

  const MobileScreen({
    super.key,
    this.role,
    required this.onBack,
    required this.onLoginSuccess,
  });

  @override
  State<MobileScreen> createState() => _MobileScreenState();
}

class _MobileScreenState extends State<MobileScreen> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _phoneError;
  String? _passwordError;
  int _lockRemainingSeconds = 0;
  Timer? _lockTimer;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _startLockCountdown(int seconds) {
    _lockTimer?.cancel();
    setState(() {
      _lockRemainingSeconds = seconds;
      _passwordError = 'Too many failed attempts. Please wait ${_formatCountdown(seconds)} before retrying.';
    });

    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_lockRemainingSeconds > 1) {
          _lockRemainingSeconds--;
          _passwordError = 'Too many failed attempts. Please wait ${_formatCountdown(_lockRemainingSeconds)} before retrying.';
        } else {
          _lockRemainingSeconds = 0;
          _passwordError = null;
          timer.cancel();
        }
      });
    });
  }

  String _formatCountdown(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  String? _validatePhone(String val) {
    final clean = val.trim();
    if (clean.isEmpty) {
      return 'Mobile number is required';
    }
    if (clean.length < 10) {
      return 'Mobile number must be exactly 10 digits (currently ${clean.length})';
    }
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(clean)) {
      return 'Please enter a valid 10-digit number starting with 6, 7, 8, or 9';
    }
    return null;
  }

  Future<void> _handlePasswordLogin() async {
    if (_lockRemainingSeconds > 0) return;

    final phone = _phoneController.text.trim();
    final password = _passwordController.text;
    final phoneErr = _validatePhone(phone);
    final pwdErr = password.isEmpty ? 'Password is required' : null;

    if (phoneErr != null || pwdErr != null) {
      setState(() {
        _phoneError = phoneErr;
        _passwordError = pwdErr;
      });
      return;
    }

    setState(() {
      _phoneError = null;
      _passwordError = null;
      _isLoading = true;
    });

    try {
      final res = await ApiService.loginWithPassword(
        mobile: phone,
        password: password,
        role: widget.role,
      );
      if (!mounted) return;
      setState(() => _isLoading = false);

      if (res.success && res.data != null) {
        _lockTimer?.cancel();
        _lockRemainingSeconds = 0;
        final userMap = res.data!['user'] as Map<String, dynamic>?;
        final roleStr = userMap?['role']?.toString().toUpperCase();
        final resolvedRole = roleStr == 'ADMIN' ? UserRole.admin : (widget.role ?? UserRole.student);
        final acctTypeStr = res.data!['accountType']?.toString().toLowerCase();
        final accountType = acctTypeStr == 'returning' ? AccountType.returning : AccountType.firstTime;
        widget.onLoginSuccess(resolvedRole, accountType);
      } else {
        if (res.retryAfterSeconds != null && res.retryAfterSeconds! > 0) {
          _startLockCountdown(res.retryAfterSeconds!);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Too many attempts. Please wait ${_formatCountdown(res.retryAfterSeconds!)}.'),
              backgroundColor: AppColors.rose600,
            ),
          );
        } else {
          setState(() => _passwordError = res.message ?? 'Invalid mobile number or password.');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message ?? 'Invalid mobile number or password.'),
              backgroundColor: AppColors.rose600,
            ),
          );
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _passwordError = 'Connection failed. Please check network and retry.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Connection failed. Please retry.'),
          backgroundColor: AppColors.rose600,
        ),
      );
    }
  }

  void _showForgotPasswordDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Row(
          children: [
            Icon(Icons.lock_reset_rounded, color: AppColors.primary, size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Forgot Password?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.slate900),
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'You can easily recover or reset your password using your linked Google account:',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.slate700, height: 1.45),
            ),
            SizedBox(height: 12),
            Text(
              '1. Go back and log in with Google.\n2. Open your Profile tab and tap the Settings (⚙️) icon.\n3. Select "Reset Password" to set a new strong password.',
              style: TextStyle(fontSize: 12.5, color: AppColors.slate600, height: 1.5),
            ),
            SizedBox(height: 12),
            Text(
              'Still unable to log in? Contact our support team via the Enquiry link available on the login screen.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.slate600, height: 1.45),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EnquiryScreen()),
              );
            },
            child: const Text('Enquiry / Contact Us', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.onBack();
            },
            child: const Text(
              'Login with Google',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.role == UserRole.admin;
    final hasPhoneError = _phoneError != null && _phoneError!.isNotEmpty;
    final hasPasswordError = _passwordError != null && _passwordError!.isNotEmpty;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          behavior: HitTestBehavior.opaque,
          child: Column(
            children: [
              BackBar(onBack: widget.onBack, step: 'Password Login'),
              Expanded(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const BrandLogo(height: 38),
                    const SizedBox(height: 20),
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        widget.role == null
                            ? Icons.lock_outline_rounded
                            : (isAdmin ? Icons.apartment : Icons.school_outlined),
                        size: 24,
                        color: AppColors.indigo950,
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'Welcome back',
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate900,
                        height: 1.15,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.role == null
                          ? 'Sign in with your registered mobile number and password.'
                          : 'Enter your registered mobile number and password for your ${isAdmin ? "library owner" : "student"} account.',
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppColors.slate500,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Phone input label
                    Text(
                      'Mobile number',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: hasPhoneError ? AppColors.rose600 : AppColors.slate700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: hasPhoneError ? AppColors.rose500 : AppColors.slate200,
                          width: hasPhoneError ? 1.5 : 1.2,
                        ),
                        boxShadow: hasPhoneError
                            ? [
                                BoxShadow(
                                  color: AppColors.rose500.withOpacity(0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            decoration: BoxDecoration(
                              border: Border(
                                right: BorderSide(
                                  color: hasPhoneError ? AppColors.rose500.withOpacity(0.3) : AppColors.slate200,
                                ),
                              ),
                            ),
                            child: const Text(
                              '+91',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.slate800,
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _phoneController,
                              autofocus: true,
                              keyboardType: TextInputType.phone,
                              textInputAction: TextInputAction.next,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(10),
                              ],
                              maxLength: 10,
                              onChanged: (val) {
                                if (_phoneError != null) {
                                  setState(() => _phoneError = null);
                                }
                              },
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                                color: AppColors.slate900,
                              ),
                              decoration: const InputDecoration(
                                hintText: '98765 43210',
                                hintStyle: TextStyle(
                                  color: AppColors.slate300,
                                  fontWeight: FontWeight.w700,
                                ),
                                contentPadding: EdgeInsets.symmetric(horizontal: 16),
                                border: InputBorder.none,
                                counterText: '',
                              ),
                            ),
                          ),
                          if (_phoneController.text.length == 10 && RegExp(r'^[6-9]\d{9}$').hasMatch(_phoneController.text))
                            const Padding(
                              padding: EdgeInsets.only(right: 14),
                              child: Icon(Icons.check_circle_rounded, color: AppColors.secondary, size: 22),
                            ),
                        ],
                      ),
                    ),
                    if (hasPhoneError) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.error_outline_rounded, size: 14, color: AppColors.rose600),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _phoneError!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.rose600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 18),
                    FormFieldWidget(
                      controller: _passwordController,
                      label: 'Password',
                      placeholder: 'Enter your password',
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _handlePasswordLogin(),
                      errorText: _lockRemainingSeconds > 0 ? null : (hasPasswordError ? _passwordError : null),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                          size: 19,
                          color: AppColors.slate500,
                        ),
                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                      ),
                      onChanged: (_) {
                        if (_passwordError != null && _lockRemainingSeconds == 0) {
                          setState(() => _passwordError = null);
                        }
                      },
                    ),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _showForgotPasswordDialog,
                        child: const Text(
                          'Forgot Password?',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),

                    if (_lockRemainingSeconds > 0) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFFECDD3), width: 1.2),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFE4E6),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.lock_clock_rounded, color: AppColors.rose600, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Security Lock Active (1 min cooldown)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.rose600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Unlocks in ${_formatCountdown(_lockRemainingSeconds)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.rose600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppColors.rose600,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                _formatCountdown(_lockRemainingSeconds),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
                    CustomButton(
                      label: _lockRemainingSeconds > 0
                          ? 'Locked • Wait ${_formatCountdown(_lockRemainingSeconds)}'
                          : (_isLoading ? 'Signing in...' : 'Login'),
                      trailing: _lockRemainingSeconds > 0
                          ? const Icon(Icons.timer_outlined, size: 16, color: Colors.white)
                          : (_isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward_ios, size: 16, color: Colors.white)),
                      onPressed: (_isLoading || _lockRemainingSeconds > 0) ? null : _handlePasswordLogin,
                    ),

                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.slate100),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.shield, color: AppColors.secondary, size: 18),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'New user? Sign up with Google',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.slate800,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'New accounts are created exclusively via Google Sign-In, where you set your mobile number and password during setup.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.slate500,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),
                    // Want to list your library / Enquiry Contact Us Banner
                    InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const EnquiryScreen(),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.22),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.add_business_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Want to list your library in your city?',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.slate900,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  RichText(
                                    text: const TextSpan(
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppColors.slate600,
                                        fontFamily: 'Plus Jakarta Sans',
                                      ),
                                      children: [
                                        TextSpan(text: 'Or have any enquiry? '),
                                        TextSpan(
                                          text: 'Contact Us →',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                            decoration: TextDecoration.underline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 13,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InkWell(
                          onTap: () => _showTermsModal(context),
                          child: const Text(
                            'Terms of Service',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.slate400,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                        const Text(
                          '  •  ',
                          style: TextStyle(fontSize: 10.5, color: AppColors.slate400),
                        ),
                        InkWell(
                          onTap: () => _showPrivacyModal(context),
                          child: const Text(
                            'Privacy Policy',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AppColors.slate400,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  void _showTermsModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.9,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ListView(
                controller: scrollCtrl,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.slate300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.article_outlined, color: AppColors.primary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Terms & Conditions',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppColors.slate900,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Welcome to Jodo Library. By logging in and using this platform, you agree to comply with and be bound by the following terms of service:',
                    style: TextStyle(fontSize: 13, color: AppColors.slate600, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  _buildLegalPoint('1. Library Membership & Seat Allocation',
                      'Seats and study spaces are allocated based on active subscription plans. Allotment is non-transferable without written consent from the library administration.'),
                  _buildLegalPoint('2. Digital Attendance QR',
                      'Members must scan the digital attendance QR standee at entry and exit. Any fraudulent attendance punching may lead to immediate suspension of library access.'),
                  _buildLegalPoint('3. Code of Conduct & Study Decorum',
                      'Libraries are silent study zones. Members must maintain strict silence, keep mobile phones in silent mode, avoid loud phone calls, and respect the study environment of fellow aspirants.'),
                  _buildLegalPoint('4. Fees, Validity & Renewals',
                      'Subscription fees must be settled prior to or on the due date. Expired memberships release the reserved seat for other waitlisted students.'),
                  _buildLegalPoint('5. Property & Safety',
                      'Members are responsible for their personal belongings (laptops, books, chargers). Library administration is not liable for unattended items.'),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () => _openLegalUrl('https://www.jodolibrary.in/terms'),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('View Full Terms Online'),
                  ),
                  const SizedBox(height: 8),
                  CustomButton(
                    label: 'I Understand & Agree',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showPrivacyModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.9,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ListView(
                controller: scrollCtrl,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.slate300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.privacy_tip_outlined, color: AppColors.secondary, size: 22),
                          SizedBox(width: 8),
                          Text(
                            'Privacy Policy',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppColors.slate900,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'At Jodo Library, safeguarding your privacy and personal data is our foundational commitment:',
                    style: TextStyle(fontSize: 13, color: AppColors.slate600, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  _buildLegalPoint('1. Information We Collect',
                      'We collect your name, email and profile photo (via Google Sign-In), mobile number, target exam, emergency contact, uploaded library/QR images, and attendance timestamps.'),
                  _buildLegalPoint('2. Device Permissions (Camera, Location & Notifications)',
                      'Camera permission is used to scan library QR standees and upload photos. Approximate/precise GPS location is verified strictly at QR punch-in/out against the library geofence (150m). Push notifications alert you about fee receipts, renewals, and announcements.'),
                  _buildLegalPoint('3. Data Protection & Multi-Tenant Security',
                      'All API traffic uses HTTPS encryption, tokens are stored in encrypted device storage, EXIF/GPS metadata is stripped from uploaded images, and we never sell or rent your personal data.'),
                  _buildLegalPoint('4. Account & Data Deletion Rights',
                      'You can permanently delete your account and associated personal data & uploaded images anytime from Profile Settings -> Delete Account (or via jodolibrary.in).'),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () => _openLegalUrl('https://www.jodolibrary.in/privacy-policy'),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Read Full Privacy Policy Online'),
                  ),
                  const SizedBox(height: 8),
                  CustomButton(
                    label: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openLegalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _buildLegalPoint(String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            description,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.slate600,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
