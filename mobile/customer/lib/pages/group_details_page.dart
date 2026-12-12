import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/pages/group_tracking_page.dart';

class GroupDetailsPage extends StatefulWidget {
  const GroupDetailsPage({
    super.key,
    required this.groupId,
  });

  final String groupId;

  @override
  State<GroupDetailsPage> createState() => _GroupDetailsPageState();
}

class _GroupDetailsPageState extends State<GroupDetailsPage> {
  final _service = ShipmentGroupService();
  ShipmentGroup? _group;
  bool _isLoading = true;
  String? _error;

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

  Future<void> _showCancellationDialog() async {
    if (_group == null) return;

    try {
      final preview = await _service.previewCancellation(
        groupId: widget.groupId,
        reason: 'Customer cancelled via app',
      );
      if (!mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cancel Group Order'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Are you sure you want to cancel this group order?'),
              const SizedBox(height: 16),
              if (preview.willBeCancelled) ...[
                Text(
                  'Cancellation fee: ${preview.cancellationFee}',
                  style: AppTypography.bodyMd.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
                if (preview.penaltyAmount != null && preview.penaltyAmount!.isNotEmpty)
                  Text(
                    'Penalty: ${preview.penaltyAmount}',
                    style: AppTypography.bodySm.copyWith(color: Colors.red),
                  ),
                if (preview.cancellationReason != null)
                  Text(
                    'Reason: ${preview.cancellationReason}',
                    style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                  ),
              ] else ...[
                Text(
                  'No cancellation fee will be charged.',
                  style: AppTypography.bodyMd.copyWith(color: AppColors.darkGreen),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep Order'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Confirm Cancellation', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (confirmed != true) return;

      setState(() => _isLoading = true);
      try {
        final result = await _service.cancelGroup(
          groupId: widget.groupId,
          reason: 'Customer cancelled via app',
          acceptFee: true,
        );
        if (!mounted) return;
        if (result.success) {
          _loadGroup();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result.message), backgroundColor: AppColors.darkGreen),
          );
        } else {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(result.message), backgroundColor: Colors.red),
          );
        }
      } on ShipmentGroupException catch (e) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        if (e.code == 'CANCEL_FEE') {
          // Retry with explicit user confirmation for cancellation fee
          final acceptFeeRetry = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Cancellation Fee Required'),
              content: Text(e.message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('No, Keep Order'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  child: const Text('Accept Fee & Cancel', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );
          if (acceptFeeRetry == true) {
            setState(() => _isLoading = true);
            final retryResult = await _service.cancelGroup(
              groupId: widget.groupId,
              reason: 'Customer cancelled via app (fee accepted)',
              acceptFee: true,
            );
            if (!mounted) return;
            if (retryResult.success) {
              _loadGroup();
            } else {
              setState(() => _isLoading = false);
            }
          }
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to cancel: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Group Order Details',
              trailing: _group?.isCancellable == true
                  ? TextButton(
                      onPressed: _showCancellationDialog,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Cancel',
                        style: AppTypography.bodyMd.copyWith(
                          color: Colors.red,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: _buildBody(isArabic),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(bool isArabic) {
    if (_isLoading && _group == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.accent));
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
        message: isArabic ? 'لم يتم العثور على هذا الطلب' : 'This order could not be found',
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
                    valueStyle: AppTypography.bodyMd.copyWith(color: AppColors.accent),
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
                title: '${isArabic ? 'محطات التوصيل' : 'Delivery Stops'} (${_group!.stops.length})',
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
                    value: _group!.acceptedPrice!.vehicleTypeNameEn ?? _group!.acceptedPrice!.vehicleTypeId,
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
                      value: _formatDateTime(_group!.acceptedPrice!.acceptedAt!),
                    ),
                  if (_group!.acceptedPrice!.expiresAt != null)
                    _InfoRow(
                      label: isArabic ? 'تاريخ انتهاء الصلاحية' : 'Expires At',
                      value: _formatDateTime(_group!.acceptedPrice!.expiresAt!),
                    ),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.trip != null)
              _InfoSection(
                title: isArabic ? 'معلومات الرحلة' : 'Trip Information',
                children: [
                  _InfoRow(
                    label: isArabic ? 'حالة الرحلة' : 'Trip Status',
                    value: _group!.trip!.status,
                  ),
                  if (_group!.trip!.driverName != null)
                    _InfoRow(
                      label: isArabic ? 'اسم السائق' : 'Driver Name',
                      value: _group!.trip!.driverName!,
                    ),
                  if (_group!.trip!.driverPhone != null)
                    _InfoRow(
                      label: isArabic ? 'هاتف السائق' : 'Driver Phone',
                      value: _group!.trip!.driverPhone!,
                    ),
                  if (_group!.trip!.vehicleTypeId != null)
                    _InfoRow(
                      label: isArabic ? 'نوع المركبة' : 'Vehicle Type',
                      value: _group!.trip!.vehicleTypeId!,
                    ),
                  if (_group!.trip!.plateNumber != null)
                    _InfoRow(
                      label: isArabic ? 'لوحة المركبة' : 'Plate Number',
                      value: _group!.trip!.plateNumber!,
                    ),
                ],
              ),
            const SizedBox(height: 24),
            if (_group!.canTrack)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GroupTrackingPage(groupId: widget.groupId),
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
            Icon(icon, size: 80, color: AppColors.darkGreen.withValues(alpha: 0.3)),
            const SizedBox(height: 24),
            Text(title, style: AppTypography.headingSm.copyWith(color: AppColors.darkGreen), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Text(message, style: AppTypography.bodyMd.copyWith(color: AppColors.gray), textAlign: TextAlign.center),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    elevation: 0,
                  ),
                  child: Text(isArabic ? 'إعادة المحاولة' : 'Retry', style: AppTypography.buttonLabel),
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
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.valueStyle,
  });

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
            child: Text(
              value,
              style: valueStyle ?? AppTypography.bodyMd,
            ),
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
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
                      style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '← ${entry.from}',
                      style: AppTypography.bodySm.copyWith(color: AppColors.gray),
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