import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/models/shipment.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/chat_page.dart';
import 'package:main/pages/driver_matching_page.dart';
import 'package:main/pages/group_details_page.dart';
import 'package:main/pages/group_driver_matching_page.dart';
import 'package:main/pages/shipment_details_page.dart';
import 'package:main/services/chat_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/utils/pickup_time.dart';

class TripsRefreshObserver extends NavigatorObserver {
  static Future<void> Function({required bool reset})? onDidPopNext;

  void didPopNext(Route<dynamic> nextRoute) {
    onDidPopNext?.call(reset: true);
  }
}

class YourActivityPage extends StatefulWidget {
  const YourActivityPage({super.key, this.isPreview = false});

  final bool isPreview;

  @override
  State<YourActivityPage> createState() => _YourActivityPageState();
}

class _YourActivityPageState extends State<YourActivityPage> {
  final _shipmentService = ShipmentService();
  final _groupService = ShipmentGroupService();
  static const _statuses = [
    'active',
    'draft',
    'searching_driver',
    'driver_assigned',
    'in_progress',
    'delivered',
    'cancelled',
  ];

  String _status = 'active';
  List<ShipmentListItem> _shipments = [];
  List<ShipmentGroupListItem> _groups = [];
  int _shipmentPage = 1;
  int _groupPage = 1;
  bool _shipmentHasMore = false;
  bool _groupHasMore = false;
  bool _isLoading = false;
  String? _errorMessage;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    TripsRefreshObserver.onDidPopNext = _load;
    if (!widget.isPreview) _load(reset: true);
  }

  @override
  void dispose() {
    TripsRefreshObserver.onDidPopNext = null;
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final shipmentPage = reset ? 1 : _shipmentPage + 1;
    final groupPage = reset ? 1 : _groupPage + 1;
    try {
      final shipmentResult = await _shipmentService.getShipments(
        status: _status,
        page: shipmentPage,
      );
      final groupResult = await _groupService.getMyGroups(
        page: groupPage,
        status: _status,
      );
      if (!mounted) return;
      setState(() {
        _shipments = reset
            ? shipmentResult.shipments
            : [..._shipments, ...shipmentResult.shipments];
        _groups = reset
            ? groupResult.groups
            : [..._groups, ...groupResult.groups];
        _shipmentPage = shipmentResult.page;
        _groupPage = groupResult.page;
        _shipmentHasMore = shipmentResult.hasMore;
        _groupHasMore = groupResult.hasMore;
        _loaded = true;
      });
    } on ShipmentApiException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on ShipmentGroupException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                children: [
                  const AppPageHeader(title: 'Your Activity'),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Shipment status',
                    ),
                    style: AppTypography.bodyMd,
                    items: [
                      for (final status in _statuses)
                        DropdownMenuItem(
                          value: status,
                          child: Text(_statusLabel(status)),
                        ),
                    ],
                    onChanged: widget.isPreview
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _status = value;
                              _shipments = [];
                              _groups = [];
                              _loaded = false;
                            });
                            _load(reset: true);
                          },
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Recent moves',
                    style: TextStyle(
                      color: AppColors.darkGreen,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (widget.isPreview)
                    const _EmptyActivity(
                      message: 'Preview only — shipment history is not loaded.',
                    )
                  else if (_errorMessage != null)
                    _ErrorActivity(
                      message: _errorMessage!,
                      onRetry: () => _load(reset: true),
                    )
                  else if (_loaded && _shipments.isEmpty && _groups.isEmpty)
                    const _EmptyActivity(
                      message: 'No shipments or group orders found.',
                    )
                  else if (_isLoading && _shipments.isEmpty && _groups.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    _ActivityList(shipments: _shipments, groups: _groups),
                  if (!widget.isPreview && (_shipmentHasMore || _groupHasMore))
                    TextButton(
                      onPressed: _isLoading ? null : () => _load(reset: false),
                      child: Text(_isLoading ? 'Loading...' : 'Load more'),
                    ),
                  if (_errorMessage != null &&
                      _errorMessage!.contains('Customer account'))
                    const Text(
                      'Sign in with a Customer account to view shipments.',
                      style: TextStyle(color: AppColors.darkGreen),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(String status) => TripStatusStyle.label(status);
}

class _ActivityList extends StatelessWidget {
  const _ActivityList({required this.shipments, required this.groups});

  final List<ShipmentListItem> shipments;
  final List<ShipmentGroupListItem> groups;

  @override
  Widget build(BuildContext context) {
    // Merge and sort by date (newest first)
    // Use pickupWindowStart for shipments, createdAt for groups
    final allItems = <_ActivityItem>[];
    for (final s in shipments) {
      allItems.add(_ActivityItem.shipment(s));
    }
    for (final g in groups) {
      allItems.add(_ActivityItem.group(g));
    }
    allItems.sort((a, b) => b.sortDate.compareTo(a.sortDate));

    return Column(
      children: [
        for (final item in allItems) ...[
          if (item.isShipment)
            _ShipmentCard(item: item.shipment!)
          else
            _GroupOrderCard(item: item.group!),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _ActivityItem {
  const _ActivityItem._({this.shipment, this.group});

  final ShipmentListItem? shipment;
  final ShipmentGroupListItem? group;

  factory _ActivityItem.shipment(ShipmentListItem item) =>
      _ActivityItem._(shipment: item);

  factory _ActivityItem.group(ShipmentGroupListItem item) =>
      _ActivityItem._(group: item);

  bool get isShipment => shipment != null;

  DateTime get sortDate {
    if (shipment != null) {
      return shipment!.pickupWindowStart ??
          DateTime.fromMillisecondsSinceEpoch(0);
    }
    if (group != null) {
      return group!.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }
}

class _ShipmentCard extends StatelessWidget {
  const _ShipmentCard({required this.item});

  final ShipmentListItem item;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShipmentDetailsPage(shipmentId: item.id),
      ),
    ),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4E6E3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.darkGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Shipment',
                  style: AppTypography.bodyXs.copyWith(
                    color: AppColors.darkGreen,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Shipment #${item.id}',
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(item.status, style: AppTypography.bodyXs),
            ],
          ),
          const SizedBox(height: 10),
          Text('From: ${item.pickupAddress ?? '—'}'),
          Text('To: ${item.dropoffAddress ?? '—'}'),
          if (item.pickupWindowStart != null)
            Text(
              'Pickup: ${formatPickupTime(item.pickupWindowStart) ?? '—'}',
              style: AppTypography.bodyXs,
            ),
          if (item.customerAmount != null)
            Text('Customer amount: ${item.customerAmount}'),
          const SizedBox(height: 10),
          Row(
            children: [
              if (item.status == 'searching_driver')
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DriverMatchingPage(shipmentId: item.id),
                    ),
                  ),
                  child: const Text('Resume search'),
                ),
              const Spacer(),
              _ChatBadgeButton(shipmentId: item.id, chat: item.chat),
            ],
          ),
        ],
      ),
    ),
  );
}

class _GroupOrderCard extends StatelessWidget {
  const _GroupOrderCard({required this.item});

  final ShipmentGroupListItem item;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupDetailsPage(groupId: item.id),
      ),
    ),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE4E6E3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Group Order',
                  style: AppTypography.bodyXs.copyWith(
                    color: AppColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Group #${item.id}',
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(item.status, style: AppTypography.bodyXs),
            ],
          ),
          const SizedBox(height: 10),
          Text('Pickup: ${item.pickupAddress ?? '—'}'),
          if (item.stopsCount != null && item.stopsCount! > 0)
            Text('${item.stopsCount} stop${item.stopsCount! > 1 ? 's' : ''}'),
          if (item.customerAmount != null)
            Text('Total: ${item.customerAmount}'),
          if (item.vehicleTypeId != null)
            Text('Vehicle type: ${item.vehicleTypeId}'),
          if (item.pickupWindowStart != null &&
              item.status != 'driver_assigned' &&
              item.status != 'in_progress' &&
              item.status != 'delivered' &&
              item.status != 'cancelled')
            const Text(
              'هنعيّنلك سواق قبل الميعاد',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (item.status == 'searching_driver')
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GroupDriverMatchingPage(groupId: item.id),
                    ),
                  ),
                  child: const Text('Resume search'),
                ),
              const Spacer(),
              Text(
                'Created: ${item.createdAt?.toLocal().toString().split(' ').first ?? '—'}',
                style: AppTypography.bodyXs.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ChatBadgeButton extends StatefulWidget {
  const _ChatBadgeButton({required this.shipmentId, this.chat});

  final String shipmentId;
  final Map<String, dynamic>? chat;

  @override
  State<_ChatBadgeButton> createState() => _ChatBadgeButtonState();
}

class _ChatBadgeButtonState extends State<_ChatBadgeButton> {
  final _chatService = ChatService();
  int _unreadCount = 0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // If chat metadata is available from shipment, use it immediately
    final chatUnreadCount = widget.chat?['unreadCount'];
    if (chatUnreadCount is int) {
      _unreadCount = chatUnreadCount;
      _loading = false;
    } else {
      _loadUnreadCount();
    }
  }

  Future<void> _loadUnreadCount() async {
    try {
      final meta = await _chatService.getShipmentChatMeta(widget.shipmentId);
      if (mounted) {
        setState(() {
          _unreadCount = meta.unreadCount;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _onChatOpened() async {
    // Wait for chat page to close and then refresh unread count
    await _loadUnreadCount();
  }

  @override
  Widget build(BuildContext context) {
    // Chat is null before driver accepts - no button
    final chat = widget.chat;
    if (chat == null) {
      return const SizedBox.shrink();
    }

    // Check if chat is open (driver accepted)
    final isOpen = chat['open'] == true;
    final label = _loading
        ? 'Chat'
        : _unreadCount > 0
        ? 'Chat ($_unreadCount)'
        : 'Chat';

    return OutlinedButton.icon(
      onPressed: _loading
          ? null
          : () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ChatPage(
                    shipmentId: widget.shipmentId,
                    readOnly: !isOpen, // read-only when chat.open == false
                  ),
                ),
              );
              // Refresh unread count after returning from chat
              await _onChatOpened();
            },
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.chat_bubble_outline),
          if (!_loading && _unreadCount > 0)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  _unreadCount > 9 ? '9+' : '$_unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
      label: Text(label),
    );
  }
}

class _EmptyActivity extends StatelessWidget {
  const _EmptyActivity({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        const Icon(Icons.route_outlined, size: 36, color: AppColors.darkGreen),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}

class _ErrorActivity extends StatelessWidget {
  const _ErrorActivity({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.accent),
    ),
    child: Column(
      children: [
        Text(message, textAlign: TextAlign.center),
        TextButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    ),
  );
}
