import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_haptics.dart';
import 'whatsapp_icon.dart';

class DeleteAccountTile extends StatelessWidget {
  final bool isOwner;
  final VoidCallback onDeleted;
  final Future<ApiResponse<Map<String, dynamic>>> Function()? eligibilityChecker;
  final Future<ApiResponse<Map<String, dynamic>>> Function(String reason)? deleteSubmitter;

  const DeleteAccountTile({
    super.key,
    required this.isOwner,
    required this.onDeleted,
    this.eligibilityChecker,
    this.deleteSubmitter,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showDeleteAccountSheet(
        context,
        isOwner: isOwner,
        onDeleted: onDeleted,
        eligibilityChecker: eligibilityChecker,
        deleteSubmitter: deleteSubmitter,
      ),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.rose200),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: AppColors.rose50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.delete_forever_rounded, size: 20, color: AppColors.rose600),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Delete Account',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.rose700,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Permanently delete your account and data',
                    style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.rose400),
          ],
        ),
      ),
    );
  }
}

Future<void> showDeleteAccountSheet(
  BuildContext context, {
  required bool isOwner,
  required VoidCallback onDeleted,
  Future<ApiResponse<Map<String, dynamic>>> Function()? eligibilityChecker,
  Future<ApiResponse<Map<String, dynamic>>> Function(String reason)? deleteSubmitter,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DeleteAccountSheet(
      isOwner: isOwner,
      onDeleted: onDeleted,
      eligibilityChecker: eligibilityChecker,
      deleteSubmitter: deleteSubmitter,
    ),
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  final bool isOwner;
  final VoidCallback onDeleted;
  final Future<ApiResponse<Map<String, dynamic>>> Function()? eligibilityChecker;
  final Future<ApiResponse<Map<String, dynamic>>> Function(String reason)? deleteSubmitter;

  const _DeleteAccountSheet({
    required this.isOwner,
    required this.onDeleted,
    this.eligibilityChecker,
    this.deleteSubmitter,
  });

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _selectedPreset;
  String? _reasonError;
  bool _isDeleting = false;
  bool _checkingEligibility = false;
  Map<String, dynamic>? _blockedInfo;

  @override
  void initState() {
    super.initState();
    _loadEligibility();
  }

  Future<void> _loadEligibility() async {
    if (widget.eligibilityChecker == null) {
      final token = await AuthStorage.getToken();
      if (token == null || token.isEmpty) return;
    }
    if (!mounted) return;
    setState(() => _checkingEligibility = true);
    try {
      final res = widget.eligibilityChecker != null
          ? await widget.eligibilityChecker!()
          : await ApiService.checkDeleteAccountEligibility();
      if (!mounted) return;
      if (res.success && res.data != null && res.data!['canDelete'] == false) {
        setState(() => _blockedInfo = res.data);
      }
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _checkingEligibility = false);
      }
    }
  }

  Future<void> _launchSupportUri(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  String _digitsOnly(String raw) => raw.replaceAll(RegExp(r'[^0-9]'), '');

  List<String> get _presets => widget.isOwner
      ? const [
          'Closing my library',
          'Switching to another app',
          'Missing required features',
          'Privacy concerns',
          'Other',
        ]
      : const [
          'Completed exam preparation',
          'Left the library',
          'Switching to another app',
          'Privacy concerns',
          'Other',
        ];

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _selectPreset(String preset) {
    AppHaptics.selection();
    setState(() {
      _selectedPreset = preset;
      _reasonError = null;
      if (preset == 'Other') {
        if (_presets.contains(_reasonCtrl.text.trim())) {
          _reasonCtrl.clear();
        }
      } else {
        _reasonCtrl.text = preset;
      }
    });
  }

  Future<void> _submitDelete() async {
    FocusScope.of(context).unfocus();
    final reason = _reasonCtrl.text.trim();
    if (reason.length < 3 || reason.toLowerCase() == 'other') {
      AppHaptics.warning();
      setState(() {
        _reasonError = _selectedPreset == 'Other'
            ? 'Please enter your specific reason for deleting your account.'
            : 'Please select or enter a reason for deleting your account (min 3 characters).';
      });
      return;
    }

    setState(() => _reasonError = null);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.rose600),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Confirm Account Deletion',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to delete your account permanently?\n\nAll your profile, memberships, attendance logs, and library/payment data will be permanently deleted and cannot be recovered.',
          style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.slate700),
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
            child: const Text(
              'Yes, Delete Permanently',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isDeleting = true;
      _reasonError = null;
    });

    if (widget.deleteSubmitter == null) {
      try {
        final libId = NotificationService.instance.subscribedLibraryId;
        if (libId != null && libId.isNotEmpty) {
          await NotificationService.instance.unsubscribeFromLibrary(libId);
        }
      } catch (_) {}
    }

    final res = widget.deleteSubmitter != null
        ? await widget.deleteSubmitter!(reason)
        : await ApiService.deleteAccount(reason: reason);
    if (!mounted) return;
    setState(() => _isDeleting = false);

    if (res.success) {
      AppHaptics.success();
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(res.message ?? 'Your account has been permanently deleted.'),
          backgroundColor: AppColors.emerald600,
          behavior: SnackBarBehavior.floating,
        ),
      );
      widget.onDeleted();
    } else if (res.code == 'ACTIVE_MEMBERS_EXIST' || res.code == 'ACTIVE_LIBRARY_MEMBERSHIP') {
      AppHaptics.warning();
      await _loadEligibility();
      if (mounted && _blockedInfo == null) {
        setState(() => _reasonError = res.message ?? 'Please clear active memberships before deleting.');
      }
    } else {
      AppHaptics.warning();
      setState(() {
        _reasonError = res.message ?? 'Could not delete account. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.slate300,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.rose50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.delete_forever_rounded, color: AppColors.rose600, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delete Account',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.slate900),
                      ),
                      Text(
                        'Permanent & irreversible action',
                        style: TextStyle(fontSize: 12, color: AppColors.rose600, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: AppColors.slate500),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_checkingEligibility)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.rose600),
                ),
              )
            else if (_blockedInfo != null) ...[
              _buildBlockedSection(),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.rose50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.rose200),
                ),
                child: Text(
                  widget.isOwner
                      ? 'Deleting your Library Owner account permanently removes your library profile, seat map, membership plans, fee records, and login credentials. This cannot be undone.'
                      : 'Deleting your Student account permanently removes your profile, memberships, attendance history, and payment receipts. This cannot be undone.',
                  style: const TextStyle(fontSize: 12, color: AppColors.rose700, height: 1.4, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Why are you deleting your account? *',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.slate800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  final selected = _selectedPreset == preset;
                  return ChoiceChip(
                    label: Text(preset),
                    selected: selected,
                    onSelected: _isDeleting ? null : (_) => _selectPreset(preset),
                    selectedColor: AppColors.rose100,
                    backgroundColor: AppColors.slate50,
                    side: BorderSide(color: selected ? AppColors.rose600 : AppColors.slate200),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected ? AppColors.rose700 : AppColors.slate700,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _reasonCtrl,
                maxLines: 3,
                minLines: 2,
                enabled: !_isDeleting,
                maxLength: 500,
                onChanged: (_) {
                  if (_reasonError != null) {
                    setState(() => _reasonError = null);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Reason for deleting account *',
                  hintText: 'Please tell us why you are leaving...',
                  errorText: _reasonError,
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: AppColors.slate50,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: AppColors.slate200),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'Keep Account',
                        style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.slate700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isDeleting ? null : _submitDelete,
                      icon: _isDeleting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.delete_forever_rounded, size: 18),
                      label: Text(
                        _isDeleting ? 'Deleting...' : 'Delete Permanently',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.rose600,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBlockedSection() {
    final info = _blockedInfo!;
    final isStudentBlocked = info['blockerRole'] == 'STUDENT' || info['code'] == 'ACTIVE_LIBRARY_MEMBERSHIP';
    final libraryName = info['libraryName']?.toString() ?? 'your library';
    final ownerName = info['ownerName']?.toString() ?? 'Library Owner';
    final ownerPhone = info['ownerPhone']?.toString() ?? '';
    final activeMembers = (info['activeMemberCount'] as num?)?.toInt() ?? 0;
    final adminEmail = info['adminEmail']?.toString() ?? 'support@jodolibrary.in';
    final adminPhone = info['adminPhone']?.toString() ?? '+918171683939';
    final adminUrl = info['adminContactUrl']?.toString() ?? 'https://www.jodolibrary.in';
    final message = info['message']?.toString() ??
        (isStudentBlocked
            ? 'You are currently joined in $libraryName. Please ask the library owner to remove your membership first or contact Admin support.'
            : 'Remove all members first before deleting your account.');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.orange50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.orange200),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.lock_outline_rounded, color: AppColors.orange600, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isStudentBlocked
                          ? 'Active Membership in $libraryName'
                          : '$activeMembers Active Member(s) Remaining',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (isStudentBlocked && ownerPhone.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Contact Library Owner ($ownerName)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.slate700),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launchSupportUri('tel:$ownerPhone'),
                  icon: const Icon(Icons.call_rounded, size: 16, color: AppColors.indigo600),
                  label: const Text('Call Owner', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: AppColors.indigo200),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    final digits = _digitsOnly(ownerPhone);
                    final waDigits = digits.length == 10 ? '91$digits' : digits;
                    _launchSupportUri(
                      'https://wa.me/$waDigits?text=${Uri.encodeComponent("Hi $ownerName, please send a membership removal request for my account on JodoLibrary so I can leave $libraryName.")}',
                    );
                  },
                  icon: const WhatsAppIcon(size: 16, color: Colors.white),
                  label: const Text('WhatsApp Owner', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Text(
          isStudentBlocked
              ? 'Need help? Contact Admin Support'
              : 'If any member is unresponsive to your removal request, contact Admin Support:',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.slate600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.email_outlined, size: 16, color: AppColors.indigo600),
              label: Text(adminEmail, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              onPressed: () => _launchSupportUri(
                'mailto:$adminEmail?subject=${Uri.encodeComponent("JodoLibrary Account Deletion Support")}',
              ),
            ),
            ActionChip(
              avatar: const Icon(Icons.support_agent_rounded, size: 16, color: AppColors.emerald600),
              label: const Text('Call Support', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              onPressed: () => _launchSupportUri('tel:$adminPhone'),
            ),
            ActionChip(
              avatar: const Icon(Icons.language_rounded, size: 16, color: AppColors.slate700),
              label: const Text('jodolibrary.in', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              onPressed: () => _launchSupportUri(adminUrl),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.slate900,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Text('Understood', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
  }
}
