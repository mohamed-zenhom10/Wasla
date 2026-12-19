import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:main/components/customer_tracking_map.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/pages/driver_matching_page.dart';
import 'package:main/routing/app_route.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';
import 'package:main/utils/pickup_time.dart';
import 'package:main/utils/restart_shipment_flow.dart';
import 'package:share_plus/share_plus.dart';

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, this.shipmentId});

  final String? shipmentId;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  final _service = ShipmentService();
  Shipment? _shipment;
  ShipmentTracking? _tracking;
  String? _errorMessage;
  bool _isLoading = true;
  Timer? _timer;
  String? _previousTripStatus;
  bool _isCancelling = false;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _refresh(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _shipmentStatus => _shipment?.status ?? '';
  String get _tripStatus =>
      _tracking?.tripStatus ?? _shipment?.trip?.status ?? '';

  bool get _canCancel =>
      _tripStatus == 'assigned' ||
      _tripStatus == 'heading_to_pickup' ||
      _tripStatus == 'arrived_at_pickup';

  Future<void> _refresh({bool silent = false}) async {
    if (widget.shipmentId == null || !mounted || _isRefreshing) return;
    _isRefreshing = true;
    if (!silent) setState(() => _isLoading = true);
    try {
      final tracking = await _service.getTracking(widget.shipmentId!);
      final previousTripStatus = _previousTripStatus;
      final tripStatusChanged =
          previousTripStatus != null &&
          previousTripStatus != tracking.tripStatus;
      if (!mounted) return;
      setState(() {
        _tracking = tracking;
        _previousTripStatus = tracking.tripStatus;
        _errorMessage = null;
      });
      // Only fetch full shipment on initial load or when trip status changes
      // to reduce API calls. The tracking endpoint provides all needed data
      // for real-time tracking (driverLocation, signal, nextStop, distance, etc.)
      if (silent && !tripStatusChanged) {
        return;
      }
      final shipment = await _service.getShipment(widget.shipmentId!);
      if (!mounted) return;
      setState(() => _shipment = shipment);
      if (shipment.status == 'delivered' || shipment.status == 'cancelled') {
        _timer?.cancel();
      }
      if (tripStatusChanged) {
        _showTripStatusNotification();
        _handleDriverCancelled(previousTripStatus);
      }
    } on ShipmentApiException catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } finally {
      _isRefreshing = false;
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  void _showTripStatusNotification() {
    final status = _tripStatus;
    final message = switch (status) {
      'searching_driver' => 'We are searching for a driver for your move.',
      'driver_assigned' => 'A driver has been assigned to your move.',
      'in_progress' =>
        'Your driver has started the move. We will keep you updated.',
      'delivered' =>
        'Your move has been delivered. We hope you received your goods safely.',
      'cancelled' => 'Your move has been cancelled.',
      _ => 'Your trip status has been updated.',
    };
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${TripStatusStyle.label(status)} — $message')),
    );
  }

  void _handleDriverCancelled(String? previousTripStatus) {
    final tracking = _tracking;
    final shipment = _shipment;
    if (tracking?.tripId != null) return;
    if (shipment?.status != 'searching_driver') return;
    if (previousTripStatus == null || previousTripStatus.trim().isEmpty) {
      return;
    }
    if (!mounted) return;
    _timer?.cancel();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'The driver cancelled. We are looking for another driver.',
        ),
      ),
    );
    Navigator.of(context).pushReplacement(
      TAMaterialRoute<void>(
        builder: (_) => DriverMatchingPage(shipmentId: widget.shipmentId),
      ),
    );
  }

  Future<bool?> _confirmCancelFee(String? fee) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancellation fee'),
        content: Text(
          fee == null
              ? 'A cancellation fee applies. Do you want to continue?'
              : 'A cancellation fee of $fee applies. Do you want to continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelShipment(
    Shipment shipment, {
    required bool acceptFee,
    bool feeResolved = false,
  }) async {
    setState(() => _isCancelling = true);
    try {
      await _service.cancelShipment(
        shipment,
        reason: 'Changed my mind',
        acceptFee: acceptFee,
      );
      if (!mounted) return;
      await _refresh(silent: true);
      if (!mounted) return;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shipment cancelled successfully.')),
        );
        await restartShipmentFlowFromFirstStep(
          context,
          onCatalogError: (message) {
            if (mounted) {
              setState(() => _errorMessage = message);
            }
          },
        );
      }
    } on ShipmentApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'CANCEL_FEE') {
        if (!feeResolved) {
          final fee = error.details?['fee']?.toString();
          final accepted = await _confirmCancelFee(fee);
          if (accepted == true) {
            await _cancelShipment(shipment, acceptFee: true, feeResolved: true);
          }
        }
        return;
      }
      if (error.code == 'CARGO_LOADED') {
        if (mounted) {
          setState(() => _errorMessage = error.message);
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
        return;
      }
      if (mounted) {
        setState(() => _errorMessage = error.message);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _isCancelling = false);
    }
  }

  String _formatDateTime(DateTime? value) => formatPickupTime(value) ?? '—';

  Widget _card({required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
    ),
    child: child,
  );

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back, size: 24),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          ),
          const Spacer(),
          Text('WASLA', style: AppTypography.eyebrow),
          const SizedBox(width: 48),
        ],
      ),
    );
  }

  List<Widget> _buildContent(
    Shipment? shipment,
    ShipmentTracking? tracking,
    String tripStatus,
  ) {
    final widgets = <Widget>[const SizedBox(height: 16)];
    final isAssigned = tripStatus == 'assigned';
    final isDelivered = _shipmentStatus == 'delivered';
    final isCancelled = _shipmentStatus == 'cancelled';
    final showMap =
        !isAssigned &&
        !isDelivered &&
        !isCancelled &&
        (tripStatus == 'heading_to_pickup' ||
            tripStatus == 'heading_to_dropoff');

    if (showMap && shipment != null) {
      widgets.add(
        CustomerTrackingMap(
          shipment: shipment,
          tracking: tracking,
          height: 260,
        ),
      );
      widgets.add(const SizedBox(height: 12));
    }
    widgets.add(_buildStatusCard(shipment, tracking, tripStatus));
    widgets.add(const SizedBox(height: 12));
    if (tripStatus == 'assigned' || tripStatus == 'arrived_at_pickup') {
      widgets.add(_buildDriverCard(shipment));
      widgets.add(const SizedBox(height: 12));
    }

    final showDeliveryCode =
        tripStatus == 'heading_to_dropoff' ||
        tripStatus == 'arrived_at_dropoff' ||
        isDelivered;
    if (showDeliveryCode && shipment != null) {
      widgets.add(_buildDeliveryCard(shipment, tripStatus));
      widgets.add(const SizedBox(height: 12));
    }

    if (tripStatus == 'heading_to_pickup' ||
        tripStatus == 'arrived_at_pickup' ||
        tripStatus == 'loaded') {
      widgets.add(_buildProgressCard(shipment, tripStatus));
      widgets.add(const SizedBox(height: 12));
    }

    widgets.add(_buildPaymentCard(shipment, tripStatus, isDelivered));
    if (_errorMessage != null) {
      widgets.add(const SizedBox(height: 12));
      widgets.add(
        Text(_errorMessage!, style: const TextStyle(color: AppColors.accent)),
      );
    }
    return widgets;
  }

  Widget _buildStatusCard(
    Shipment? shipment,
    ShipmentTracking? tracking,
    String tripStatus,
  ) {
    final status = _shipmentStatus;
    final title = TripStatusStyle.label(tripStatus);
    final subtitle = switch (tripStatus) {
      'assigned' => 'Awaiting driver pickup.',
      'heading_to_pickup' => 'The driver is heading to the pickup location.',
      'arrived_at_pickup' => 'The driver arrived at the pickup location.',
      'loaded' => 'The cargo has been loaded onto the delivery vehicle.',
      'heading_to_dropoff' =>
        'The delivery vehicle is heading to the drop-off.',
      'arrived_at_dropoff' => 'The delivery vehicle arrived at the drop-off.',
      'delivered' => 'Your shipment has been delivered.',
      _ =>
        status == 'cancelled'
            ? 'This shipment was cancelled.'
            : 'Searching for a driver.',
    };
    return _card(
      child: Column(
        children: [
          Text(
            title,
            style: AppTypography.headingSm.copyWith(
              fontWeight: FontWeight.w700,
              color: TripStatusStyle.color(tripStatus),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: AppTypography.bodyMd,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Shipment status: ${TripStatusStyle.label(status)}',
            style: AppTypography.bodySm.copyWith(
              fontWeight: FontWeight.w700,
              color: TripStatusStyle.color(status),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDriverCard(Shipment? shipment) {
    final trip = shipment?.trip;
    final driverName = trip?.driverName ?? 'Driver not assigned';
    final phone = trip?.driverPhone;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(driverName, style: AppTypography.bodyMd),
          if (phone != null && phone.trim().isNotEmpty)
            Text('Driver phone: $phone', style: AppTypography.bodyXs),
          if (trip?.vehicleTypeId != null) ...[
            Text(
              'Vehicle type: ${trip!.vehicleTypeId}',
              style: AppTypography.bodyXs,
            ),
            Text(
              [
                if (trip.make != null) trip.make,
                if (trip.model != null) trip.model,
                if (trip.plateNumber != null) 'Plate ${trip.plateNumber}',
                if (trip.color != null) 'Color ${trip.color}',
              ].whereType<String>().join(' · '),
              style: AppTypography.bodyXs,
            ),
          ],
          if (trip?.plannedStartAt != null) ...[
            Text(
              'Scheduled pickup: ${_formatDateTime(trip!.plannedStartAt)}',
              style: AppTypography.bodyXs,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDeliveryCard(Shipment? shipment, String tripStatus) {
    final code = shipment?.deliveryCode;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Delivery code', style: AppTypography.labelMd),
          const SizedBox(height: 8),
          Text(
            code ?? '—',
            style: AppTypography.headingMd.copyWith(fontSize: 32),
          ),
          const SizedBox(height: 8),
          Text(
            'Share or copy this delivery code with the recipient to complete the delivery.',
            style: AppTypography.bodySm,
          ),
          if (tripStatus == 'heading_to_dropoff' ||
              tripStatus == 'arrived_at_dropoff') ...[
            const SizedBox(height: 12),
            WaslaButton(
              text: 'Share delivery code',
              variant: WaslaButtonVariant.primary,
              height: 48,
              onPressed: () => _shareDeliveryCode(shipment),
            ),
            const SizedBox(height: 8),
            WaslaButton(
              text: 'Copy delivery code',
              variant: WaslaButtonVariant.secondary,
              height: 48,
              onPressed: () => _copyDeliveryCode(shipment),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _shareDeliveryCode(Shipment? shipment) async {
    final code = shipment?.deliveryCode;
    if (code == null || code.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Delivery code is not available yet.')),
        );
      }
      return;
    }
    await SharePlus.instance.share(
      ShareParams(text: 'Wasla delivery code: $code'),
    );
    if (!mounted) return;
  }

  Future<void> _copyDeliveryCode(Shipment? shipment) async {
    final code = shipment?.deliveryCode;
    if (code == null || code.trim().isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Delivery code is not available yet.')),
        );
      }
      return;
    }
    await Clipboard.setData(ClipboardData(text: 'Wasla delivery code: $code'));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Delivery code copied to clipboard.')),
    );
  }

  Widget _buildProgressCard(Shipment? shipment, String tripStatus) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Progress', style: AppTypography.labelMd),
          const SizedBox(height: 8),
          Text(
            'Trip status: ${TripStatusStyle.label(tripStatus)}',
            style: AppTypography.bodySm.copyWith(
              fontWeight: FontWeight.w700,
              color: TripStatusStyle.color(tripStatus),
            ),
          ),
          if (shipment?.pickup?.address != null)
            Text(
              'Pickup: ${shipment!.pickup!.address}',
              style: AppTypography.bodySm,
            ),
          if (shipment?.dropoff?.address != null)
            Text(
              'Drop-off: ${shipment!.dropoff!.address}',
              style: AppTypography.bodySm,
            ),
          if (shipment?.farePaidBy != null)
            Text(
              'Payment: ${shipment!.farePaidBy}',
              style: AppTypography.bodySm,
            ),
        ],
      ),
    );
  }

  Widget _buildPaymentCard(
    Shipment? shipment,
    String tripStatus,
    bool isDelivered,
  ) {
    final paymentMethod = shipment?.paymentMethod;
    final farePaidBy = shipment?.farePaidBy;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payment', style: AppTypography.labelMd),
          const SizedBox(height: 8),
          Text(
            paymentMethod == 'wallet'
                ? 'This shipment was paid through the wallet.'
                : 'Payment method: ${paymentMethod ?? 'cash'}',
            style: AppTypography.bodySm,
          ),
          if (farePaidBy != null && !isDelivered) ...[
            Text('Paid by: $farePaidBy', style: AppTypography.bodySm),
          ],
          if (farePaidBy == 'sender' &&
              (tripStatus == 'assigned' ||
                  tripStatus == 'heading_to_pickup' ||
                  tripStatus == 'arrived_at_pickup')) ...[
            Text(
              'Prepare cash of ${shipment?.acceptedQuote?.customerAmount ?? '0.00'} for the driver at pickup.',
              style: AppTypography.bodySm.copyWith(color: AppColors.accent),
            ),
          ],
          if (farePaidBy == 'recipient' && !isDelivered) ...[
            Text(
              'The recipient pays at delivery.',
              style: AppTypography.bodySm,
            ),
          ],
          if (isDelivered) ...[
            Text(
              'Final payment completed.',
              style: AppTypography.bodySm.copyWith(color: AppColors.darkGreen),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActions(String tripStatus) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          if (_canCancel && _shipment != null)
            WaslaButton(
              text: 'Cancel shipment',
              variant: WaslaButtonVariant.secondary,
              isLoading: _isCancelling,
              onPressed: _isCancelling
                  ? null
                  : () => _cancelShipment(_shipment!, acceptFee: false),
            ),
          const SizedBox(height: 8),
          WaslaButton(
            text: 'Refresh',
            variant: WaslaButtonVariant.secondary,
            onPressed: () => _refresh(),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shipment = _shipment;
    final tracking = _tracking;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading && shipment == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      children: _buildContent(shipment, tracking, _tripStatus),
                    ),
            ),
            _buildActions(_tripStatus),
          ],
        ),
      ),
    );
  }
}
