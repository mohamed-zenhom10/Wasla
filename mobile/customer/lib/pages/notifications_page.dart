import 'package:flutter/material.dart';
import 'package:main/models/notification.dart';
import 'package:main/pages/rating_page.dart';
import 'package:main/pages/tracking_screen.dart';
import 'package:main/pages/group_details_page.dart';
import 'package:main/routing/app_route.dart';
import 'package:main/services/notification_service.dart';
import 'package:main/theme/app_theme.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _service = NotificationService();
  final List<NotificationItem> _notifications = [];
  int _page = 1;
  bool _hasMore = false;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
      if (refresh) {
        _page = 1;
        _notifications.clear();
      }
    });

    try {
      final pageData = await _service.getNotifications(page: _page);
      if (!mounted) return;
      setState(() {
        _notifications.addAll(pageData.notifications);
        _hasMore = pageData.hasMore;
        _page++;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _markAllAsRead() async {
    try {
      await _service.markAllAsRead();
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _notifications.length; i++) {
          _notifications[i] = NotificationItem(
            id: _notifications[i].id,
            type: _notifications[i].type,
            title: _notifications[i].title,
            body: _notifications[i].body,
            data: _notifications[i].data,
            read: true,
            createdAt: _notifications[i].createdAt,
          );
        }
      });
    } catch (_) {}
  }

  void _handleNotificationTap(NotificationItem item) async {
    if (!item.read) {
      try {
        await _service.markAsRead(item.id);
        if (mounted) {
          setState(() {
            final index = _notifications.indexWhere((n) => n.id == item.id);
            if (index != -1) {
              _notifications[index] = NotificationItem(
                id: item.id,
                type: item.type,
                title: item.title,
                body: item.body,
                data: item.data,
                read: true,
                createdAt: item.createdAt,
              );
            }
          });
        }
      } catch (_) {}
    }

    if (!mounted) return;

    final data = item.data;
    final groupId = data['groupId']?.toString();
    final shipmentId = data['shipmentId']?.toString() ?? data['id']?.toString();

    // Navigation logic based on notification type and data
    if (groupId != null && groupId.isNotEmpty) {
      if (item.type.contains('review') || item.type.contains('rating')) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                RatingPage(shipmentId: '', groupId: groupId, isGroup: true),
          ),
        );
      } else {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GroupDetailsPage(groupId: groupId),
          ),
        );
      }
    } else if (shipmentId != null) {
      if (item.type.contains('review') || item.type.contains('rating')) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RatingPage(shipmentId: shipmentId),
          ),
        );
      } else {
        Navigator.of(context).push(
          TAMaterialRoute<void>(
            builder: (_) => TrackingScreen(shipmentId: shipmentId),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showError = _error != null && _notifications.isEmpty;
    final showEmpty = _notifications.isEmpty && !_isLoading && !showError;

    if (widget.embedded) {
      // When embedded inside another scrollable (like ProfileSubpage),
      // don't use RefreshIndicator or another scrollable - just return a Column
      // that the parent can scroll
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
            )
          else if (showError)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
              child: _buildError(),
            )
          else if (showEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
              child: _buildEmpty(),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 16),
              itemCount: _notifications.length + (_hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, index) {
                if (index == _notifications.length) {
                  _load();
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                final item = _notifications[index];
                return _NotificationTile(
                  item: item,
                  onTap: () => _handleNotificationTap(item),
                );
              },
            ),
        ],
      );
    }

    // Standalone page with Scaffold and AppBar
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        elevation: 0,
        actions: [
          if (_notifications.any((n) => !n.read))
            TextButton(
              onPressed: _markAllAsRead,
              child: const Text('Mark all as read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(refresh: true),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return showError
                ? SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: constraints.maxHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 32,
                          horizontal: 24,
                        ),
                        child: Center(child: _buildError()),
                      ),
                    ),
                  )
                : showEmpty
                ? SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: constraints.maxHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 32,
                          horizontal: 24,
                        ),
                        child: Center(child: _buildEmpty()),
                      ),
                    ),
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    itemCount: _notifications.length + (_hasMore ? 1 : 0),
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 72),
                    itemBuilder: (context, index) {
                      if (index == _notifications.length) {
                        _load();
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      final item = _notifications[index];
                      return _NotificationTile(
                        item: item,
                        onTap: () => _handleNotificationTap(item),
                      );
                    },
                  );
          },
        ),
      ),
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline, size: 64, color: AppColors.accent),
        const SizedBox(height: 16),
        Text(
          'Failed to load notifications',
          textAlign: TextAlign.center,
          style: AppTypography.headingSm,
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            _error!,
            textAlign: TextAlign.center,
            style: AppTypography.bodySm.copyWith(color: AppColors.gray),
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => _load(refresh: true),
          child: const Text('Retry'),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.notifications_none, size: 64, color: AppColors.gray),
        const SizedBox(height: 16),
        Text(
          'No notifications yet',
          textAlign: TextAlign.center,
          style: AppTypography.headingSm,
        ),
        const SizedBox(height: 8),
        Text(
          'Updates about your account and trips will appear here.',
          textAlign: TextAlign.center,
          style: AppTypography.bodySm.copyWith(color: AppColors.gray),
        ),
      ],
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        color: item.read
            ? Colors.transparent
            : AppColors.accent.withValues(alpha: 0.05),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.light,
                shape: BoxShape.circle,
              ),
              child: Icon(
                _iconForType(item.type),
                color: AppColors.darkGreen,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTypography.labelMd.copyWith(
                            fontWeight: item.read
                                ? FontWeight.w500
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                      if (!item.read)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.body,
                    style: AppTypography.bodySm.copyWith(
                      color: item.read ? AppColors.gray : AppColors.darkGreen,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _formatDate(item.createdAt),
                    style: AppTypography.bodyXs.copyWith(color: AppColors.gray),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForType(String type) {
    if (type.contains('shipment')) {
      return Icons.local_shipping_outlined;
    }
    if (type.contains('payment') || type.contains('wallet')) {
      return Icons.account_balance_wallet_outlined;
    }
    if (type.contains('review') || type.contains('rating')) {
      return Icons.star_outline;
    }
    return Icons.notifications_none;
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${date.day}/${date.month}/${date.year}';
  }
}
