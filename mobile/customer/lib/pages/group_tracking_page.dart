import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';

class GroupTrackingPage extends StatefulWidget {
  const GroupTrackingPage({
    super.key,
    required this.groupId,
  });

  final String groupId;

  @override
  State<GroupTrackingPage> createState() => _GroupTrackingPageState();
}

class _GroupTrackingPageState extends State<GroupTrackingPage> {
  final _service = ShipmentGroupService();
  GroupTracking? _tracking;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTracking();
  }

  Future<void> _loadTracking() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final tracking = await _service.getTracking(widget.groupId);
      if (!mounted) return;
      setState(() {
        _tracking = tracking;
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
      body: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: isArabic ? 'تتبع الطلب' : 'Track Order',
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
    if (_isLoading && _tracking == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.accent));
    }

    if (_error != null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.cloud_off_outlined,
        title: isArabic ? 'تعذر تحميل التتبع' : 'Could not load tracking',
        message: isArabic ? 'يرجى المحاولة مرة أخرى' : 'Please try again',
        onRetry: _loadTracking,
      );
    }

    if (_tracking == null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.gps_off_outlined,
        title: isArabic ? 'لا توجد بيانات تتبع' : 'No tracking data',
        message: isArabic ? 'معلومات التتبع غير متاحة حالياً' : 'Tracking information is currently unavailable',
      );
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: RefreshIndicator(
        onRefresh: _loadTracking,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          children: [
            _TrackingHeader(
              groupStatus: _tracking!.groupStatus,
              tripStatus: _tracking!.tripStatus,
              signal: _tracking!.signal,
              nextStop: _tracking!.nextStop,
              isArabic: isArabic,
            ),
            const SizedBox(height: 24),
            if (_tracking!.driverLocation != null)
              _DriverLocationCard(
                location: _tracking!.driverLocation!,
                accuracyM: _tracking!.driverAccuracyM,
                distanceToNextStopM: _tracking!.distanceToNextStopM,
                isArabic: isArabic,
              ),
            const SizedBox(height: 24),
            if (_tracking!.stops.isNotEmpty)
              _StopsProgressCard(
                stops: _tracking!.stops,
                isArabic: isArabic,
              ),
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
}

class _TrackingHeader extends StatelessWidget {
  const _TrackingHeader({
    required this.groupStatus,
    required this.tripStatus,
    required this.signal,
    required this.nextStop,
    required this.isArabic,
  });

  final String groupStatus;
  final String? tripStatus;
  final String? signal;
  final String? nextStop;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _statusColor(groupStatus).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _statusColor(groupStatus)),
                ),
                child: Text(
                  _statusLabel(groupStatus, isArabic),
                  style: AppTypography.bodySm.copyWith(
                    color: _statusColor(groupStatus),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (tripStatus != null && tripStatus!.isNotEmpty) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _tripStatusColor(tripStatus!).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _tripStatusColor(tripStatus!)),
                  ),
                  child: Text(
                    _tripStatusLabel(tripStatus!, isArabic),
                    style: AppTypography.bodySm.copyWith(
                      color: _tripStatusColor(tripStatus!),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (signal != null && signal!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  signal == 'online' ? Icons.wifi : Icons.wifi_off,
                  size: 16,
                  color: signal == 'online' ? AppColors.darkGreen : Colors.red,
                ),
                const SizedBox(width: 8),
                Text(
                  signal == 'online'
                      ? (isArabic ? 'السائق متصل' : 'Driver Online')
                      : (isArabic ? 'السائق غير متصل' : 'Driver Offline'),
                  style: AppTypography.bodySm.copyWith(
                    color: signal == 'online' ? AppColors.darkGreen : Colors.red,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
          if (nextStop != null && nextStop!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 16, color: AppColors.darkGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${isArabic ? 'المحطة التالية' : 'Next Stop'}: $nextStop',
                    style: AppTypography.bodyMd.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'draft':
        return AppColors.gray;
      case 'searching_driver':
        return Colors.orange;
      case 'driver_assigned':
        return Colors.blue;
      case 'in_progress':
        return AppColors.accent;
      case 'loaded':
        return Colors.purple;
      case 'delivered':
        return AppColors.darkGreen;
      case 'cancelled':
        return Colors.red;
      default:
        return AppColors.gray;
    }
  }

  Color _tripStatusColor(String status) {
    switch (status) {
      case 'assigned':
        return Colors.blue;
      case 'en_route_pickup':
        return Colors.orange;
      case 'at_pickup':
        return Colors.purple;
      case 'loaded':
        return AppColors.accent;
      case 'en_route_dropoff':
        return Colors.teal;
      case 'delivered':
        return AppColors.darkGreen;
      case 'cancelled':
        return Colors.red;
      default:
        return AppColors.gray;
    }
  }

  String _statusLabel(String status, bool isArabic) {
    if (isArabic) {
      switch (status) {
        case 'draft':
          return 'مسودة';
        case 'searching_driver':
          return 'البحث عن سائق';
        case 'driver_assigned':
          return 'تم تعيين سائق';
        case 'in_progress':
          return 'قيد التنفيذ';
        case 'loaded':
          return 'تم التحميل';
        case 'delivered':
          return 'تم التوصيل';
        case 'cancelled':
          return 'ملغي';
        default:
          return status;
      }
    }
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

  String _tripStatusLabel(String status, bool isArabic) {
    if (isArabic) {
      switch (status) {
        case 'assigned':
          return 'تم التعيين';
        case 'en_route_pickup':
          return 'في الطريق للاستلام';
        case 'at_pickup':
          return 'عند الاستلام';
        case 'loaded':
          return 'تم التحميل';
        case 'en_route_dropoff':
          return 'في الطريق للتسليم';
        case 'delivered':
          return 'تم التسليم';
        case 'cancelled':
          return 'ملغي';
        default:
          return status;
      }
    }
    switch (status) {
      case 'assigned':
        return 'Assigned';
      case 'en_route_pickup':
        return 'En Route to Pickup';
      case 'at_pickup':
        return 'At Pickup';
      case 'loaded':
        return 'Loaded';
      case 'en_route_dropoff':
        return 'En Route to Dropoff';
      case 'delivered':
        return 'Delivered';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status;
    }
  }
}

class _DriverLocationCard extends StatelessWidget {
  const _DriverLocationCard({
    required this.location,
    this.accuracyM,
    this.distanceToNextStopM,
    required this.isArabic,
  });

  final GroupLocation location;
  final double? accuracyM;
  final int? distanceToNextStopM;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person_pin_circle, color: AppColors.accent, size: 24),
              ),
              const SizedBox(width: 12),
              Text(
                isArabic ? 'موقع السائق' : 'Driver Location',
                style: AppTypography.headingSm,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (location.address.isNotEmpty) ...[
            Row(
              children: [
                const Icon(Icons.location_on_outlined, size: 18, color: AppColors.gray),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    location.address,
                    style: AppTypography.bodyMd,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              const Icon(Icons.gps_fixed, size: 18, color: AppColors.gray),
              const SizedBox(width: 8),
              Text(
                'Lat: ${location.latitude.toStringAsFixed(6)}, Lng: ${location.longitude.toStringAsFixed(6)}',
                style: AppTypography.bodySm.copyWith(color: AppColors.gray),
              ),
            ],
          ),
          if (accuracyM != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.radar, size: 18, color: AppColors.gray),
                const SizedBox(width: 8),
                Text(
                  '${isArabic ? 'الدقة' : 'Accuracy'}: ${accuracyM!.toStringAsFixed(1)} ${isArabic ? 'متر' : 'm'}',
                  style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                ),
              ],
            ),
          ],
          if (distanceToNextStopM != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.directions_car, size: 18, color: AppColors.darkGreen),
                const SizedBox(width: 8),
                Text(
                  '${isArabic ? 'المسافة للمحطة التالية' : 'Distance to next stop'}: ${_formatDistance(distanceToNextStopM!)}',
                  style: AppTypography.bodyMd.copyWith(
                    color: AppColors.darkGreen,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatDistance(int meters) {
    if (meters < 1000) {
      return '$meters ${isArabic ? 'م' : 'm'}';
    }
    return '${(meters / 1000).toStringAsFixed(1)} ${isArabic ? 'كم' : 'km'}';
  }
}

class _StopsProgressCard extends StatelessWidget {
  const _StopsProgressCard({
    required this.stops,
    required this.isArabic,
  });

  final List<GroupStopTracking> stops;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isArabic ? 'تقدم المحطات' : 'Stops Progress',
            style: AppTypography.headingSm,
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < stops.length; i++)
            _StopProgressItem(
              stop: stops[i],
              index: stops[i].sequence ?? (i + 1),
              isLast: i == stops.length - 1,
              isArabic: isArabic,
            ),
        ],
      ),
    );
  }
}

class _StopProgressItem extends StatelessWidget {
  const _StopProgressItem({
    required this.stop,
    required this.index,
    required this.isLast,
    required this.isArabic,
  });

  final GroupStopTracking stop;
  final int index;
  final bool isLast;
  final bool isArabic;

  @override
  Widget build(BuildContext context) {
    final isCompleted = stop.status == 'completed';
    final isCurrent = stop.status == 'in_progress';

    Color statusColor;
    IconData statusIcon;
    String statusLabel;

    if (isCompleted) {
      statusColor = AppColors.darkGreen;
      statusIcon = Icons.check_circle;
      statusLabel = isArabic ? 'مكتمل' : 'Completed';
    } else if (isCurrent) {
      statusColor = AppColors.accent;
      statusIcon = Icons.local_shipping;
      statusLabel = isArabic ? 'قيد التنفيذ' : 'In Progress';
    } else if (stop.status == 'cancelled') {
      statusColor = Colors.red;
      statusIcon = Icons.cancel;
      statusLabel = isArabic ? 'ملغي' : 'Cancelled';
    } else {
      statusColor = AppColors.gray;
      statusIcon = Icons.radio_button_unchecked;
      statusLabel = isArabic ? 'في الانتظار' : 'Pending';
    }

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Timeline indicator
            Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: statusColor.withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(
                      statusIcon,
                      color: AppColors.white,
                      size: 16,
                    ),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: isCompleted ? statusColor : AppColors.borderLight,
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            // Stop info
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '$index',
                            style: AppTypography.bodyXs.copyWith(
                              color: statusColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          statusLabel,
                          style: AppTypography.bodySm.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      stop.address,
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
                        color: isCurrent ? AppColors.accent : AppColors.darkGreen,
                      ),
                    ),
                    if (stop.estimatedArrival != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_outlined,
                            size: 14,
                            color: AppColors.gray,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${isArabic ? 'الوصول المتوقع' : 'Est. Arrival'}: ${_formatDateTime(stop.estimatedArrival!)}',
                            style: AppTypography.bodySm.copyWith(color: AppColors.gray),
                          ),
                        ],
                      ),
                    ],
                    if (stop.actualArrival != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.check_circle_outline,
                            size: 14,
                            color: AppColors.darkGreen,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${isArabic ? 'وصل في' : 'Arrived at'}: ${_formatDateTime(stop.actualArrival!)}',
                            style: AppTypography.bodySm.copyWith(color: AppColors.darkGreen),
                          ),
                        ],
                      ),
                    ],
                    if (stop.distanceFromDriverM != null && isCurrent) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.near_me_outlined,
                            size: 14,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${isArabic ? 'يبعد' : 'Away'}: ${_formatDistance(stop.distanceFromDriverM!)}',
                            style: AppTypography.bodySm.copyWith(
                              color: AppColors.accent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _formatDateTime(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  String _formatDistance(int meters) {
    if (meters < 1000) {
      return '$meters ${isArabic ? 'م' : 'm'}';
    }
    return '${(meters / 1000).toStringAsFixed(1)} ${isArabic ? 'كم' : 'km'}';
  }
}