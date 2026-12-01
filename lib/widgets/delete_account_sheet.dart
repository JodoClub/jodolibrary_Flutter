import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_haptics.dart';

class DeleteAccountTile extends StatelessWidget {
  final bool isOwner;
  final VoidCallback onDeleted;

  const DeleteAccountTile({
    super.key,
    required this.isOwner,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => showDeleteAccountSheet(
        context,
        isOwner: isOwner,
        onDeleted: onDeleted,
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
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DeleteAccountSheet(
      isOwner: isOwner,
      onDeleted: onDeleted,
    ),
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  final bool isOwner;
  final VoidCallback onDeleted;

  const _DeleteAccountSheet({
    required this.isOwner,
    required this.onDeleted,
  });

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _selectedPreset;
  String? _reasonError;
  bool _isDeleting = false;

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

    setState(() {
      _isDeleting = true;
      _reasonError = null;
    });

    final libId = NotificationService.instance.subscribedLibraryId;
    if (libId != null && libId.isNotEmpty) {
      await NotificationService.instance.unsubscribeFromLibrary(libId);
    }

    final res = await ApiService.deleteAccount(reason: reason);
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
        ),
      ),
    );
  }
}
