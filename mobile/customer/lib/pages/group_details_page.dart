import 'package:flutter/material.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/pages/chat_page.dart';
import 'package:main/pages/group_tracking_page.dart';
import 'package:main/pages/group_quotes_page.dart';
import 'package:main/pages/rating_page.dart';

class GroupDetailsPage extends StatefulWidget {
  const GroupDetailsPage({super.key, required this.groupId});

  final String groupId;

  @override
  State<GroupDetailsPage> createState() => _GroupDetailsPageState();
}

class _GroupDetailsPageState extends State<GroupDetailsPage> {
  final _service = ShipmentGroupService();
  ShipmentGroup? _group;
  bool _isLoading = true;
  String? _error;

  Future<void> _openQuotes() async {
    final group = _group;
    if (group == null || _isLoading) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupQuotesPage(
          groupId: group.id,
          pickupType: group.pickupType ?? 'now',
          pickupAt: group.pickupWindowStart,
          onDriverRequested: _loadGroup,
        ),
      ),
    );
  }

  Future<void> _requestDriver() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _service.requestDriver(widget.groupId);
      if (mounted) await _loadGroup();
    } on ShipmentGroupException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _withdrawPrice() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Withdraw accepted price?'),
        content: const Text(
          'Withdrawing the price lets you edit the group and request new quotes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep price'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw price'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      _group = await _service.withdrawPrice(widget.groupId);
    } on ShipmentGroupException catch (error) {
      _error = error.message;
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _cancelGroup() async {
    final group = _group;
    if (group == null || _isLoading || !group.isCancellable) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel group order?'),
        content: const Text(
          'This cancels the group order and all of its remaining stops.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep order'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _submitGroupCancellation();
  }

  Future<void> _submitGroupCancellation({bool acceptFee = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _service.cancelGroup(groupId: widget.groupId, acceptFee: acceptFee);
      if (mounted) await _loadGroup();
    } on ShipmentGroupException catch (error) {
      if (error.code == 'CANCEL_FEE' && !acceptFee && mounted) {
        setState(() => _isLoading = false);
        final fee = error.details?['fee']?.toString();
        final perStop = error.details?['feePerStop']?.toString();
        final stops = error.details?['stops']?.toString();
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Cancellation fee'),
            content: Text(
              'Cancelling now costs ${fee ?? 'an amount returned by the server'}'
              '${perStop == null ? '' : ' ($perStop per stop)'}'
              '${stops == null ? '' : ' for $stops stops'}. Continue?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep order'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Accept fee and cancel'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          await _submitGroupCancellation(acceptFee: true);
        }
      } else {
        if (mounted) {
          setState(() {
            _error = error.code == 'CARGO_LOADED'
                ? 'The cargo has been loaded. Please contact support to cancel this order.'
                : error.message;
            _isLoading = false;
          });
        }
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadGroup();
  }

  Future<void> _loadGroup() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final group = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      setState(() {
        _group = group;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        elevation: 0,
        leading: const BackButton(),
        title: const Text('Group Order Details'),
        actions: [
          IconButton(
            onPressed: _isLoading ? null : _loadGroup,
            tooltip: 'Refresh group order',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [Expanded(child: _buildBody(isArabic))]),
      ),
    );
  }

  Widget _buildBody(bool isArabic) {
    if (_isLoading && _group == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      );
    }

    if (_error != null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.cloud_off_outlined,
        title: isArabic ? 'تعذر تحميل الطلب' : 'Could not load order',
        message: isArabic ? 'يرجى المحاولة مرة أخرى' : 'Please try again',
        onRetry: _loadGroup,
      );
    }

    if (_group == null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.local_shipping_outlined,
        title: isArabic ? 'الطلب غير موجود' : 'Order not found',
        message: isArabic
            ? 'لم يتم العثور على هذا الطلب'
            : 'This order could not be found',
        onRetry: _loadGroup,
      );
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: RefreshIndicator(
        onRefresh: _loadGroup,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            _StatusBadge(status: _group!.status),
            if (_group!.pickupType == 'scheduled' && _group!.driver == null)
              Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'هنعيّنلك سواق قبل الميعاد',
                  textDirection: TextDirection.rtl,
                  style: AppTypography.bodyMd,
                  textAlign: TextAlign.right,
                ),
              ),
            const SizedBox(height: 24),
            _InfoSection(
              title: isArabic ? 'معلومات الطلب' : 'Order Information',
              children: [
                _InfoRow(
                  label: isArabic ? 'رقم الطلب' : 'Order ID',
                  value: _group!.id,
                ),
                _InfoRow(
                  label: isArabic ? 'الحالة' : 'Status',
                  value: _statusLabel(_group!.status),
                ),
                _InfoRow(
                  label: isArabic ? 'تاريخ الإنشاء' : 'Created',
                  value: _formatDate(_group!.createdAt),
                ),
                if (_group!.acceptedPrice != null)
                  _InfoRow(
                    label: isArabic ? 'المبلغ الإجمالي' : 'Total Amount',
                    value: _group!.acceptedPrice!.customerAmount,
                    valueStyle: AppTypography.bodyMd.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkGreen,
                    ),
                  ),
                if (_group!.groupDiscountAmount != null &&
                    (double.tryParse(_group!.groupDiscountAmount!) ?? 0) > 0)
                  _InfoRow(
                    label: isArabic ? 'خصم المجموعة' : 'Group Discount',
                    value: _group!.groupDiscountAmount!,
                    valueStyle: AppTypography.bodyMd.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            if (_group!.pickup != null)
              _InfoSection(
                title: isArabic ? 'موقع الاستلام' : 'Pickup Location',
                children: [
                  _InfoRow(
                    label: isArabic ? 'العنوان' : 'Address',
                    value: _group!.pickup!.address,
                  ),
                  if (_group!.pickup!.notes != null &&
                      _group!.pickup!.notes!.isNotEmpty)
                    _InfoRow(
                      label: isArabic ? 'ملاحظات' : 'Notes',
                      value: _group!.pickup!.notes!,
                    ),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.stops.isNotEmpty)
              _InfoSection(
                title:
                    '${isArabic ? 'محطات التوصيل' : 'Delivery Stops'} (${_group!.stops.length})',
                children: [
                  for (int i = 0; i < _group!.stops.length; i++)
                    _StopInfoRow(stop: _group!.stops[i], index: i + 1),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.acceptedPrice != null)
              _InfoSection(
                title: isArabic ? 'العرض المقبول' : 'Accepted Quote',
                children: [
                  _InfoRow(
                    label: isArabic ? 'نوع المركبة' : 'Vehicle Type',
                    value:
                        _group!.acceptedPrice!.vehicleTypeNameEn ??
                        _group!.acceptedPrice!.vehicleTypeId,
                  ),
                  _InfoRow(
                    label: isArabic ? 'المبلغ' : 'Amount',
                    value: _group!.acceptedPrice!.customerAmount,
                    valueStyle: AppTypography.bodyMd.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppColors.darkGreen,
                    ),
                  ),
                  if (_group!.acceptedPrice!.helpersAmount.isNotEmpty &&
                      _group!.acceptedPrice!.helpersAmount != '0')
                    _InfoRow(
                      label: isArabic ? 'رسوم المساعدين' : 'Helpers Fee',
                      value: _group!.acceptedPrice!.helpersAmount,
                    ),
                  if (_group!.acceptedPrice!.acceptedAt != null)
                    _InfoRow(
                      label: isArabic ? 'تاريخ القبول' : 'Accepted At',
                      value: _formatDateTime(
                        _group!.acceptedPrice!.acceptedAt!,
                      ),
                    ),
                  if (_group!.acceptedPrice!.expiresAt != null)
                    _InfoRow(
                      label: isArabic ? 'تاريخ انتهاء الصلاحية' : 'Expires At',
                      value: _formatDateTime(_group!.acceptedPrice!.expiresAt!),
                    ),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.driver != null || _group!.vehicle != null)
              _InfoSection(
                title: isArabic ? 'معلومات الرحلة' : 'Trip Information',
                children: [
                  if (_group!.driver?.name.isNotEmpty == true)
                    _InfoRow(
                      label: isArabic ? 'اسم السائق' : 'Driver Name',
                      value: _group!.driver!.name,
                    ),
                  if (_group!.driver?.phone != null)
                    _InfoRow(
                      label: isArabic ? 'هاتف السائق' : 'Driver Phone',
                      value: _group!.driver!.phone!,
                    ),
                  if (_group!.vehicle?.vehicleTypeId != null)
                    _InfoRow(
                      label: isArabic ? 'نوع المركبة' : 'Vehicle Type',
                      value: _group!.vehicle!.vehicleTypeId!,
                    ),
                  if (_group!.vehicle?.plateNumber != null)
                    _InfoRow(
                      label: isArabic ? 'لوحة المركبة' : 'Plate Number',
                      value: _group!.vehicle!.plateNumber!,
                    ),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.canTrack)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          GroupTrackingPage(groupId: widget.groupId),
                    ),
                  ),
                  icon: const Icon(Icons.gps_fixed),
                  label: Text(isArabic ? 'تتبع الطلب' : 'Track Order'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ),
            if (_group!.chat != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatPage(
                      shipmentId: '',
                      groupId: _group!.id,
                      readOnly: _group!.chat?['open'] != true,
                    ),
                  ),
                ),
                icon: const Icon(Icons.chat_bubble_outline),
                label: Text(isArabic ? 'محادثة السائق' : 'Group chat'),
              ),
            ],
            if (_group!.canReview && _group!.myReview == null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RatingPage(
                      shipmentId: '',
                      groupId: _group!.id,
                      isGroup: true,
                    ),
                  ),
                ),
                icon: const Icon(Icons.star_outline),
                label: Text(isArabic ? 'قيّم الطلب' : 'Review group order'),
              ),
            ],
            if (_group!.status == 'draft' &&
                _group!.acceptedPrice == null &&
                _group!.stops.length >= 2 &&
                _group!.stops.every((stop) => stop.photos.isNotEmpty)) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _openQuotes,
                icon: const Icon(Icons.local_offer_outlined),
                label: Text(isArabic ? 'طلب عروض أسعار' : 'Request quotes'),
              ),
            ],
            if (_group!.status == 'draft' && _group!.acceptedPrice != null) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _requestDriver,
                icon: const Icon(Icons.local_shipping_outlined),
                label: Text(isArabic ? 'اطلب سواق' : 'Request a driver'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _isLoading ? null : _withdrawPrice,
                child: Text(
                  isArabic ? 'سحب السعر المقبول' : 'Withdraw accepted price',
                ),
              ),
            ],
            if (_group!.isCancellable) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _cancelGroup,
                icon: const Icon(
                  Icons.cancel_outlined,
                  color: AppColors.accent,
                ),
                label: Text(
                  isArabic ? 'إلغاء الطلب المجمع' : 'Cancel group order',
                  style: const TextStyle(color: AppColors.accent),
                ),
              ),
            ],
            if (_group!.timeline.isNotEmpty) ...[
              const SizedBox(height: 24),
              _InfoSection(
                title: isArabic ? 'الجدول الزمني' : 'Timeline',
                children: [
                  for (final entry in _group!.timeline)
                    _TimelineRow(entry: entry, isArabic: isArabic),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _emptyState({
    required bool isArabic,
    required IconData icon,
    required String title,
    required String message,
    VoidCallback? onRetry,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 80,
              color: AppColors.darkGreen.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: AppTypography.headingSm.copyWith(
                color: AppColors.darkGreen,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: AppTypography.bodyMd.copyWith(color: AppColors.gray),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.darkGreen,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    isArabic ? 'إعادة المحاولة' : 'Retry',
                    style: AppTypography.buttonLabel,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'draft':
        return 'Draft';
      case 'searching_driver':
        return 'Searching Driver';
      case 'driver_assigned':
        return 'Driver Assigned';
      case 'in_progress':
        return 'In Progress';
      case 'loaded':
        return 'Loaded';
      case 'delivered':
        return 'Delivered';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  String _formatDateTime(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    Color color;
    String label;
    switch (status) {
      case 'draft':
        color = AppColors.gray;
        label = 'Draft';
        break;
      case 'searching_driver':
        color = Colors.orange;
        label = 'Searching Driver';
        break;
      case 'driver_assigned':
        color = Colors.blue;
        label = 'Driver Assigned';
        break;
      case 'in_progress':
        color = AppColors.accent;
        label = 'In Progress';
        break;
      case 'loaded':
        color = Colors.purple;
        label = 'Loaded';
        break;
      case 'delivered':
        color = AppColors.darkGreen;
        label = 'Delivered';
        break;
      case 'cancelled':
        color = Colors.red;
        label = 'Cancelled';
        break;
      default:
        color = AppColors.gray;
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: AppTypography.bodyMd.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoSection extends StatelessWidget {
  const _InfoSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.headingSm),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderLight),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.valueStyle});

  final String label;
  final String value;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: AppTypography.bodySm.copyWith(color: AppColors.gray),
            ),
          ),
          Expanded(
            child: Text(value, style: valueStyle ?? AppTypography.bodyMd),
          ),
        ],
      ),
    );
  }
}

class _StopInfoRow extends StatelessWidget {
  const _StopInfoRow({required this.stop, required this.index});

  final GroupStop stop;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$index',
                style: AppTypography.bodyXs.copyWith(
                  color: AppColors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stop.address, style: AppTypography.bodyMd),
                if (stop.notes != null && stop.notes!.isNotEmpty)
                  Text(
                    stop.notes!,
                    style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                  ),
                if (stop.status != null)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor(stop.status!).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      stop.status!,
                      style: AppTypography.bodyXs.copyWith(
                        color: _statusColor(stop.status!),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'in_progress':
        return Colors.blue;
      case 'completed':
        return AppColors.darkGreen;
      case 'cancelled':
        return Colors.red;
      default:
        return AppColors.gray;
    }
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.entry, required this.isArabic});

  final GroupTimelineEntry entry;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      entry.to,
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '← ${entry.from}',
                      style: AppTypography.bodySm.copyWith(
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
                if (entry.reason != null)
                  Text(
                    entry.reason!,
                    style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                  ),
                Text(
                  'By: ${entry.by}',
                  style: AppTypography.bodyXs.copyWith(color: AppColors.gray),
                ),
                Text(
                  _formatDateTime(entry.at),
                  style: AppTypography.bodyXs.copyWith(color: AppColors.gray),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}
