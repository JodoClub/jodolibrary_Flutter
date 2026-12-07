import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/api_service.dart';
import '../services/google_auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class RoleSelectionScreen extends StatefulWidget {
  final GoogleAuthResult googleUser;
  final VoidCallback onBack;
  final void Function(UserRole role, AccountType accountType) onRoleConfirmed;

  const RoleSelectionScreen({
    super.key,
    required this.googleUser,
    required this.onBack,
    required this.onRoleConfirmed,
  });

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  UserRole _selectedRole = UserRole.student;
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _confirmRole() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final res = await ApiService.googleLogin(
        idToken: widget.googleUser.idToken,
        role: _selectedRole,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (res.success && res.data != null) {
        final accountTypeStr = res.data!['accountType']?.toString() ?? 'new';
        final accountType = accountTypeStr == 'returning' ? AccountType.returning : AccountType.firstTime;
        final userMap = res.data!['user'] as Map<String, dynamic>?;
        final roleStr = userMap?['role']?.toString().toUpperCase();
        final resolvedRole = roleStr == 'ADMIN' ? UserRole.admin : _selectedRole;
        widget.onRoleConfirmed(resolvedRole, accountType);
      } else {
        setState(() {
          _errorMessage = res.message ?? 'Could not create profile with this Google account.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Connection error. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = widget.googleUser.displayName.trim().isNotEmpty
        ? widget.googleUser.displayName.trim()
        : 'Google User';
    final email = widget.googleUser.email.trim();
    final initial = displayName[0].toUpperCase();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            BackBar(onBack: widget.onBack, step: 'Step 1 of 2'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Signed-in Gmail summary row
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppColors.indigo950,
                            backgroundImage: widget.googleUser.photoUrl.trim().isNotEmpty
                                ? NetworkImage(widget.googleUser.photoUrl.trim())
                                : null,
                            child: widget.googleUser.photoUrl.trim().isEmpty
                                ? Text(
                                    initial,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.slate900,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (email.isNotEmpty)
                                  Text(
                                    email,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: AppColors.slate500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.emerald50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.emerald200),
                            ),
                            child: const Text(
                              'Verified',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.emerald700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 26),
                    const Text(
                      'Choose your profile type',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate900,
                        letterSpacing: -0.7,
                        height: 1.18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'No existing profile was found for this email. Select how you want to set up your account.',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.slate600,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 24),

                    _ProfileTypeCard(
                      title: 'As Student',
                      subtitle: 'Find nearby study libraries, scan daily QR attendance, and track fee receipts.',
                      icon: Icons.school_outlined,
                      selected: _selectedRole == UserRole.student,
                      onTap: _isSubmitting ? null : () => setState(() => _selectedRole = UserRole.student),
                    ),
                    const SizedBox(height: 14),
                    _ProfileTypeCard(
                      title: 'As Library Owner',
                      subtitle: 'Register your study hall, manage seats & shifts, approve requests, and collect fees.',
                      icon: Icons.storefront_outlined,
                      selected: _selectedRole == UserRole.admin,
                      onTap: _isSubmitting ? null : () => setState(() => _selectedRole = UserRole.admin),
                    ),

                    if (_errorMessage != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFECDD3)),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.rose600,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 28),
                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _confirmRole,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.indigo950,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                _selectedRole == UserRole.student
                                    ? 'Continue as Student'
                                    : 'Continue as Library Owner',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Note: One mobile number or Gmail can only be linked to a single Student or Library Owner account.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.slate500,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTypeCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  const _ProfileTypeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: selected ? AppColors.indigo50.withValues(alpha: 0.45) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppColors.indigo950 : AppColors.slate200,
            width: selected ? 1.8 : 1.2,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: selected ? AppColors.indigo950 : AppColors.slate100,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: 22,
                color: selected ? Colors.white : AppColors.slate700,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.slate600,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 22,
              height: 22,
              margin: const EdgeInsets.only(top: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.indigo950 : AppColors.slate300,
                  width: selected ? 6 : 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
