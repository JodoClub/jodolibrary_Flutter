import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_button.dart';

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String type;
  final Map<String, dynamic> data;
  final bool isRead;
  final DateTime createdAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.data,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawCreated = json['createdAt']?.toString();
    final parsed = rawCreated != null ? DateTime.tryParse(rawCreated)?.toLocal() : null;
    final rawData = json['data'];
    return AppNotification(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Notification',
      body: json['body']?.toString() ?? '',
      type: (json['type']?.toString() ?? 'GENERAL').toUpperCase(),
      data: rawData is Map<String, dynamic> ? rawData : const {},
      isRead: json['isRead'] == true,
      createdAt: parsed ?? DateTime.now(),
    );
  }

  AppNotification copyWith({bool? isRead}) => AppNotification(
        id: id,
        title: title,
        body: body,
        type: type,
        data: data,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );
}

class NotificationBellButton extends StatelessWidget {
  final int unreadCount;
  final VoidCallback onTap;

  const NotificationBellButton({
    super.key,
    required this.unreadCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            const Icon(Icons.notifications_none_rounded, color: Colors.white, size: 22),
            if (unreadCount > 0)
              Positioned(
                right: unreadCount > 9 ? -2 : 1,
                top: -1,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: unreadCount > 9 ? 4 : 0,
                    vertical: 1,
                  ),
                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                  decoration: BoxDecoration(
                    color: AppColors.orange500,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.indigo950, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showNotificationsModal(
  BuildContext context, {
  ValueChanged<int>? onUnreadCountChanged,
}) async {
  await showDialog(
    context: context,
    builder: (ctx) => _NotificationsDialog(
      onUnreadCountChanged: onUnreadCountChanged,
    ),
  );
}

class _NotificationsDialog extends StatefulWidget {
  final ValueChanged<int>? onUnreadCountChanged;

  const _NotificationsDialog({this.onUnreadCountChanged});

  @override
  State<_NotificationsDialog> createState() => _NotificationsDialogState();
}

class _NotificationsDialogState extends State<_NotificationsDialog> {
  bool _loading = true;
  bool _markingAll = false;
  String? _error;
  List<AppNotification> _items = [];
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    _fetchNotifications();
  }

  Future<void> _fetchNotifications() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ApiService.getNotifications(limit: 40);
    if (!mounted) return;
    if (res.success && res.data != null) {
      final rawList = res.data!['notifications'] as List<dynamic>? ?? const [];
      final list = rawList
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList();
      final unread = (res.data!['unreadCount'] as num?)?.toInt() ??
          list.where((n) => !n.isRead).length;
      setState(() {
        _items = list;
        _unreadCount = unread;
        _loading = false;
      });
      widget.onUnreadCountChanged?.call(unread);
    } else {
      setState(() {
        _error = res.message ?? 'Could not load notifications';
        _loading = false;
      });
    }
  }

  Future<void> _markItemRead(AppNotification item) async {
    if (item.isRead || item.id.isEmpty) return;
    final idx = _items.indexWhere((e) => e.id == item.id);
    if (idx != -1) {
      setState(() {
        _items[idx] = item.copyWith(isRead: true);
        _unreadCount = (_unreadCount - 1).clamp(0, 999);
      });
      widget.onUnreadCountChanged?.call(_unreadCount);
    }
    final res = await ApiService.markNotificationRead(item.id);
    if (!mounted) return;
    if (res.success && res.data != null) {
      final serverUnread = (res.data!['unreadCount'] as num?)?.toInt();
      if (serverUnread != null) {
        setState(() => _unreadCount = serverUnread);
        widget.onUnreadCountChanged?.call(serverUnread);
      }
    }
  }

  Future<void> _markAllRead() async {
    if (_markingAll || _unreadCount == 0) return;
    setState(() => _markingAll = true);
    final res = await ApiService.markAllNotificationsRead();
    if (!mounted) return;
    setState(() {
      _markingAll = false;
      if (res.success) {
        _items = _items.map((n) => n.copyWith(isRead: true)).toList();
        _unreadCount = 0;
      }
    });
    if (res.success) {
      widget.onUnreadCountChanged?.call(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.65;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Notifications',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.slate900,
                    ),
                  ),
                ),
                if (_unreadCount > 0)
                  TextButton(
                    onPressed: _markingAll ? null : _markAllRead,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _markingAll ? 'Marking...' : 'Mark all read',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.indigo600,
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (_unreadCount > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '$_unreadCount unread notification${_unreadCount == 1 ? '' : 's'}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.orange600,
                  ),
                ),
              )
            else
              const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight, minHeight: 140),
              child: _buildBody(),
            ),
            const SizedBox(height: 14),
            CustomButton(
              label: 'Dismiss',
              variant: ButtonVariant.ghost,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: CircularProgressIndicator(color: AppColors.indigo600),
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded, size: 36, color: AppColors.slate400),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.slate600),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _fetchNotifications,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 28, horizontal: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.notifications_paused_outlined, size: 40, color: AppColors.slate300),
              SizedBox(height: 10),
              Text(
                'No notifications yet',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate800,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Check-ins, fee receipts, admission updates, and reminders will appear here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.slate500, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchNotifications,
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _buildItem(_items[index]),
      ),
    );
  }

  Widget _buildItem(AppNotification item) {
    final style = _styleForType(item.type);
    final bgColor = item.isRead ? AppColors.slate50 : style.bg;
    final borderColor = item.isRead
        ? AppColors.slate200
        : style.iconColor.withOpacity(0.28);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _markItemRead(item),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: style.iconColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(style.icon, size: 17, color: style.iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: item.isRead ? FontWeight.w700 : FontWeight.w900,
                            color: AppColors.slate900,
                          ),
                        ),
                      ),
                      if (!item.isRead)
                        Container(
                          width: 7,
                          height: 7,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: const BoxDecoration(
                            color: AppColors.orange500,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.body,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.slate600,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _formatTimestamp(item.createdAt),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static _NotifStyle _styleForType(String type) {
    switch (type) {
      case 'CHECK_IN':
      case 'STUDENT_CHECK_IN':
        return const _NotifStyle(
          Icons.check_circle_outline_rounded,
          AppColors.emerald50,
          AppColors.emerald600,
        );
      case 'CHECK_OUT':
      case 'STUDENT_CHECK_OUT':
        return const _NotifStyle(
          Icons.logout_rounded,
          AppColors.indigo50,
          AppColors.indigo600,
        );
      case 'PAYMENT_RECEIVED':
      case 'PAYMENT_SUCCESS':
        return const _NotifStyle(
          Icons.payments_outlined,
          AppColors.emerald50,
          AppColors.emerald600,
        );
      case 'PAYMENT_REQUEST':
        return const _NotifStyle(
          Icons.qr_code_scanner_rounded,
          AppColors.indigo50,
          AppColors.indigo600,
        );
      case 'PAYMENT_REJECTED':
        return const _NotifStyle(
          Icons.error_outline_rounded,
          AppColors.rose50,
          AppColors.rose600,
        );
      case 'FEE_REMINDER':
      case 'SYSTEM_ALERT':
        return const _NotifStyle(
          Icons.schedule_rounded,
          AppColors.amber50,
          AppColors.amber500,
        );
      case 'NEW_STUDENT':
      case 'ADMISSION_CONFIRMED':
      case 'ADMISSION_INVITE':
        return const _NotifStyle(
          Icons.school_outlined,
          AppColors.indigo50,
          AppColors.indigo600,
        );
      case 'ADMISSION_DECLINED':
      case 'MEMBERSHIP_STATUS':
        return const _NotifStyle(
          Icons.info_outline_rounded,
          AppColors.orange50,
          AppColors.orange600,
        );
      case 'ANNOUNCEMENT':
        return const _NotifStyle(
          Icons.campaign_rounded,
          AppColors.primaryLight,
          AppColors.primary,
        );
      case 'SEAT_CHANGED':
        return const _NotifStyle(
          Icons.event_seat_outlined,
          AppColors.indigo50,
          AppColors.indigo600,
        );
      default:
        return const _NotifStyle(
          Icons.notifications_none_rounded,
          AppColors.slate50,
          AppColors.slate600,
        );
    }
  }

  static String _formatTimestamp(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final min = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '${dt.day} ${months[dt.month - 1]} · $hour:$min $ampm';
  }
}

class _NotifStyle {
  final IconData icon;
  final Color bg;
  final Color iconColor;
  const _NotifStyle(this.icon, this.bg, this.iconColor);
}
