import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_haptics.dart';
import 'custom_button.dart';

/// Opens the dedicated Library Notice & Announcement Sender full page for Owners.
Future<void> openOwnerAnnouncementsPage(
  BuildContext context, {
  List<Map<String, dynamic>>? initialAnnouncements,
}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => OwnerAnnouncementsScreen(
        initialAnnouncements: initialAnnouncements,
      ),
    ),
  );
}

class OwnerAnnouncementsScreen extends StatefulWidget {
  final List<Map<String, dynamic>>? initialAnnouncements;

  const OwnerAnnouncementsScreen({
    super.key,
    this.initialAnnouncements,
  });

  @override
  State<OwnerAnnouncementsScreen> createState() => _OwnerAnnouncementsScreenState();
}

class _OwnerAnnouncementsScreenState extends State<OwnerAnnouncementsScreen> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _msgCtrl = TextEditingController();

  List<Map<String, dynamic>> _announcements = [];
  bool _loading = true;
  bool _sending = false;
  String? _errorText;

  static const List<Map<String, String>> _presets = [
    {
      'label': 'Holiday / Closed',
      'title': 'Library Holiday Notice',
      'message': 'Our library will remain closed tomorrow. Normal study hours will resume the next day.',
    },
    {
      'label': 'Timing Change',
      'title': 'Updated Opening Hours',
      'message': 'Please note the updated library timings effective from tomorrow. Plan your study schedule accordingly.',
    },
    {
      'label': 'Maintenance',
      'title': 'Maintenance & Wi-Fi Notice',
      'message': 'Scheduled AC / Wi-Fi maintenance will take place today for 1 hour. Sorry for the inconvenience.',
    },
    {
      'label': 'Fee Reminder',
      'title': 'Monthly Fee Renewal Notice',
      'message': 'Members whose monthly seat validity is expiring this week are requested to renew on time to keep their desk.',
    },
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialAnnouncements != null) {
      _announcements = List<Map<String, dynamic>>.from(widget.initialAnnouncements!);
      _loading = false;
    } else {
      _loadAnnouncements();
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAnnouncements() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final res = await ApiService.getOwnerAnnouncements();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res.success && res.data != null) {
        _announcements = res.data!;
      }
    });
  }

  void _applyPreset(Map<String, String> preset) {
    AppHaptics.selection();
    setState(() {
      _titleCtrl.text = preset['title'] ?? '';
      _msgCtrl.text = preset['message'] ?? '';
      _errorText = null;
    });
  }

  Future<void> _sendNotice() async {
    FocusScope.of(context).unfocus();
    final title = _titleCtrl.text.trim();
    final msg = _msgCtrl.text.trim();
    if (title.length < 3) {
      AppHaptics.warning();
      setState(() => _errorText = 'Please enter a notice title (minimum 3 characters).');
      return;
    }
    if (msg.length < 5) {
      AppHaptics.warning();
      setState(() => _errorText = 'Please enter the notice message for students (minimum 5 characters).');
      return;
    }

    setState(() {
      _sending = true;
      _errorText = null;
    });

    final res = await ApiService.sendOwnerAnnouncement(title: title, message: msg);
    if (!mounted) return;
    setState(() => _sending = false);

    if (res.success) {
      AppHaptics.success();
      _titleCtrl.clear();
      _msgCtrl.clear();
      final created = res.data?['announcement'];
      if (created is Map<String, dynamic>) {
        setState(() {
          _announcements = [created, ..._announcements];
        });
      } else {
        await _loadAnnouncements();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message ?? 'Notice broadcast to enrolled students!'),
          backgroundColor: AppColors.emerald600,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      AppHaptics.warning();
      setState(() => _errorText = res.message ?? 'Could not send notice. Please try again.');
    }
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'Just now';
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} · $h:$m $ampm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.slate900,
        elevation: 0,
        surfaceTintColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Library Notices & Announcements',
              style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
            ),
            Text(
              'Send push & inbox alerts to active students',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: AppColors.slate500),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAnnouncements,
        color: AppColors.primary,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Container(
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
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.campaign_rounded, size: 20, color: AppColors.primary),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Send New Notice',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.slate900),
                            ),
                            Text(
                              'Reaches all active enrolled students instantly',
                              style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'QUICK TEMPLATES',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.slate400, letterSpacing: 0.8),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _presets.map((p) {
                      return ActionChip(
                        label: Text(p['label']!),
                        onPressed: _sending ? null : () => _applyPreset(p),
                        backgroundColor: AppColors.slate50,
                        side: const BorderSide(color: AppColors.slate200),
                        labelStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate700),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _titleCtrl,
                    enabled: !_sending,
                    maxLength: 120,
                    onChanged: (_) {
                      if (_errorText != null) setState(() => _errorText = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Notice Title *',
                      hintText: 'e.g. Library Closed Tomorrow',
                      filled: true,
                      fillColor: AppColors.slate50,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _msgCtrl,
                    enabled: !_sending,
                    maxLines: 4,
                    minLines: 3,
                    maxLength: 1000,
                    onChanged: (_) {
                      if (_errorText != null) setState(() => _errorText = null);
                    },
                    decoration: InputDecoration(
                      labelText: 'Notice Message *',
                      hintText: 'Write details students need to know...',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: AppColors.slate50,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _errorText!,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.rose600),
                    ),
                  ],
                  const SizedBox(height: 14),
                  CustomButton(
                    label: _sending ? 'Sending Notice...' : 'Send Notice to Students',
                    leading: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, size: 17),
                    onPressed: _sending ? null : _sendNotice,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'SENT NOTICES HISTORY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.slate500, letterSpacing: 0.8),
                ),
                Text(
                  '${_announcements.length} sent',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.slate500),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
              )
            else if (_announcements.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.campaign_outlined, size: 36, color: AppColors.slate400),
                    SizedBox(height: 8),
                    Text(
                      'No Notices Sent Yet',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.slate700),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Your announcements to students will appear here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.slate500),
                    ),
                  ],
                ),
              )
            else
              ..._announcements.map((item) {
                final title = item['title']?.toString() ?? 'Announcement';
                final msg = item['message']?.toString() ?? '';
                final count = (item['recipientCount'] as num?)?.toInt() ?? 0;
                final createdAt = _formatDate(item['createdAt']?.toString());
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: AppColors.slate900),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.emerald50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count student${count == 1 ? '' : 's'}',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.emerald700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        msg,
                        style: const TextStyle(fontSize: 12, color: AppColors.slate600, height: 1.4),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        createdAt,
                        style: const TextStyle(fontSize: 10.5, color: AppColors.slate400, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
