import 'package:flutter/material.dart';
import 'package:main/components/vehicle_price_card.dart';
import 'package:main/models/shipment.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/group_driver_matching_page.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

class GroupOrderReviewPage extends StatefulWidget {
  const GroupOrderReviewPage({super.key, required this.group});

  final ShipmentGroup group;

  @override
  State<GroupOrderReviewPage> createState() => _GroupOrderReviewPageState();
}

class _GroupOrderReviewPageState extends State<GroupOrderReviewPage> {
  final _groupService = ShipmentGroupService();
  final _shipmentService = ShipmentService();
  ShipmentCatalog? _catalog;
  String? _catalogError;
  bool _isRequesting = false;
  String? _error;

  ShipmentGroup get _group => widget.group;
  GroupQuote? get _acceptedPrice => _group.acceptedPrice;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    try {
      final catalog = await _shipmentService.getCatalog();
      if (mounted) setState(() => _catalog = catalog);
    } on ShipmentApiException catch (error) {
      if (mounted) setState(() => _catalogError = error.message);
    }
  }

  String _vehicleName(String id) {
    final vehicle = _catalog?.vehicleTypes
        .where((item) => item.id == id)
        .firstOrNull;
    if (vehicle == null) return id;
    return vehicle.displayName(LanguageService.isArabic ? 'ar' : 'en');
  }

  String _categoryName(String? id) {
    if (id == null) return '';
    final category = _catalog?.categories
        .where((item) => item.id == id)
        .firstOrNull;
    if (category == null) return id;
    return category.displayName(LanguageService.isArabic ? 'ar' : 'en');
  }

  String _sizeName(GroupStop stop) {
    final sizeId = stop.sizeOptionId;
    if (sizeId == null) return '';
    final category = _catalog?.categories
        .where((item) => item.id == stop.cargoCategoryId)
        .firstOrNull;
    final size = category?.sizes.where((item) => item.id == sizeId).firstOrNull;
    return size?.displayName(LanguageService.isArabic ? 'ar' : 'en') ?? sizeId;
  }

  Future<void> _requestDrivers() async {
    if (_isRequesting) return;
    if (_group.status != 'draft' || _acceptedPrice == null) {
      setState(() => _error = 'This group order has no accepted price.');
      return;
    }
    if (_group.stops.length < 2) {
      setState(() => _error = 'A group order needs at least two stops.');
      return;
    }

    setState(() {
      _isRequesting = true;
      _error = null;
    });
    try {
      final updated = await _groupService.requestDriver(_group.id);
      if (!mounted) return;
      if (updated.status != 'searching_driver') {
        throw const FormatException(
          'The server did not start group driver search.',
        );
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Driver search started')));
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GroupDriverMatchingPage(groupId: _group.id),
        ),
      );
    } on ShipmentGroupException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;
    final acceptedPrice = _acceptedPrice;
    final vehicle = acceptedPrice == null
        ? null
        : _catalog?.vehicleTypes
              .where((item) => item.id == acceptedPrice.vehicleTypeId)
              .firstOrNull;

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          backgroundColor: AppColors.white,
          foregroundColor: AppColors.darkGreen,
          elevation: 0,
          title: Text(_text('Review Group Order', 'مراجعة الطلب المجمع')),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  children: [
                    Text(
                      '${_text('Group Order', 'الطلب المجمع')} #${_group.id}',
                      style: AppTypography.headingSm,
                    ),
                    if (_catalogError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        isArabic
                            ? 'تعذر تحميل بيانات التصنيفات: $_catalogError'
                            : 'Catalog labels could not be loaded: $_catalogError',
                        style: AppTypography.bodyXs.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _section(
                      title: _text('Pickup', 'الاستلام'),
                      children: [
                        if (_group.pickup != null) ...[
                          _detail(
                            _text('Address', 'العنوان'),
                            _group.pickup!.address,
                          ),
                          if (_group.pickup!.notes?.isNotEmpty == true)
                            _detail(
                              _text('Notes', 'ملاحظات'),
                              _group.pickup!.notes!,
                            ),
                        ],
                        _detail(
                          _text('Helpers', 'المساعدون'),
                          '${_group.helpersCount ?? 0}',
                        ),
                        if (_group.pickupType != null)
                          _detail(
                            _text('Pickup time', 'موعد الاستلام'),
                            _group.pickupType == 'scheduled' &&
                                    _group.pickupWindowStart != null
                                ? _formatPickupTime(
                                    context,
                                    _group.pickupWindowStart!,
                                  )
                                : _text('Now', 'الآن'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    for (final (index, stop) in _orderedStops().indexed) ...[
                      _stopCard(index + 1, stop),
                      const SizedBox(height: 12),
                    ],
                    if (acceptedPrice != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _text(
                          'Selected vehicle and price',
                          'المركبة والسعر المحددان',
                        ),
                        style: AppTypography.headingSm,
                      ),
                      const SizedBox(height: 12),
                      VehiclePriceCard(
                        vehicleName:
                            vehicle?.displayName(
                              LanguageService.isArabic ? 'ar' : 'en',
                            ) ??
                            _vehicleName(acceptedPrice.vehicleTypeId),
                        imageUrl: vehicle?.imageUrl,
                        price: acceptedPrice.customerAmount,
                        selected: true,
                        details: [
                          if (acceptedPrice.transportAmount.isNotEmpty)
                            '${_text('Transport', 'النقل')}: ${acceptedPrice.transportAmount}',
                          if (acceptedPrice.helpersAmount.isNotEmpty)
                            '${_text('Helpers', 'المساعدون')}: ${acceptedPrice.helpersAmount}',
                          if (acceptedPrice.groupDiscountAmount.isNotEmpty)
                            '${_text('Group discount', 'خصم المجموعة')}: ${acceptedPrice.groupDiscountAmount}',
                          if (acceptedPrice.couponDiscountAmount?.isNotEmpty ==
                              true)
                            '${_text('Coupon discount', 'خصم القسيمة')}: ${acceptedPrice.couponDiscountAmount}',
                        ],
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF2EF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.accent),
                        ),
                        child: Text(
                          _error!,
                          style: AppTypography.bodySm.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isRequesting ? null : _requestDrivers,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    child: _isRequesting
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: AppColors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            _text('Request Drivers', 'طلب سائقين'),
                            style: AppTypography.buttonLabel.copyWith(
                              color: AppColors.white,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<GroupStop> _orderedStops() {
    final stops = [..._group.stops];
    stops.sort((a, b) => a.order.compareTo(b.order));
    return stops;
  }

  Widget _stopCard(int index, GroupStop stop) {
    final quoteStop = _acceptedPrice?.stops
        ?.where((item) => item.stopId == stop.id)
        .firstOrNull;
    final categoryName = _categoryName(stop.cargoCategoryId);
    final sizeName = _sizeName(stop);
    return _section(
      title:
          '${_text('Stop', 'المحطة')} $index${categoryName.isEmpty ? '' : ' · $categoryName'}',
      children: [
        _detail(_text('Address', 'العنوان'), stop.address),
        if (stop.notes?.isNotEmpty == true)
          _detail(_text('Notes', 'ملاحظات'), stop.notes!),
        if (stop.cargoDescription?.isNotEmpty == true)
          _detail(_text('Cargo', 'البضائع'), stop.cargoDescription!),
        if (stop.itemCount != null)
          _detail(_text('Item count', 'عدد القطع'), '${stop.itemCount}'),
        if (sizeName.isNotEmpty) _detail(_text('Size', 'الحجم'), sizeName),
        if (stop.weightKg != null)
          _detail(_text('Weight', 'الوزن'), '${stop.weightKg} kg'),
        if (stop.isFragile != null)
          _detail(
            _text('Fragile', 'قابل للكسر'),
            stop.isFragile! ? _text('Yes', 'نعم') : _text('No', 'لا'),
          ),
        if (stop.recipientName?.isNotEmpty == true)
          _detail(
            _text('Delivery recipient', 'مستلم التوصيل'),
            stop.recipientName!,
          ),
        if (stop.recipientPhone?.isNotEmpty == true)
          _detail(
            _text('Recipient phone', 'هاتف المستلم'),
            stop.recipientPhone!,
          ),
        if (stop.paymentMethod?.isNotEmpty == true)
          _detail(_text('Payment method', 'طريقة الدفع'), stop.paymentMethod!),
        if (stop.farePaidBy?.isNotEmpty == true)
          _detail(
            _text('Fare paid by', 'يدفع الأجرة'),
            stop.farePaidBy == 'sender'
                ? _text('Sender', 'المرسل')
                : _text('Recipient', 'المستلم'),
          ),
        if (quoteStop?.customerAmount != null)
          _detail(
            _text('Stop price', 'سعر المحطة'),
            quoteStop!.customerAmount!,
          ),
        if (stop.photos.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final photo in stop.photos)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    photo.url,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 72,
                      height: 72,
                      color: AppColors.light,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.broken_image_outlined,
                        color: AppColors.gray,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _section({required String title, required List<Widget> children}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        border: Border.all(color: AppColors.borderLight),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.labelMd),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 132,
          child: Text(
            label,
            style: AppTypography.bodySm.copyWith(color: AppColors.gray),
          ),
        ),
        Expanded(child: Text(value, style: AppTypography.bodySm)),
      ],
    ),
  );

  String _formatPickupTime(BuildContext context, DateTime pickupAt) {
    final local = pickupAt.toLocal();
    return '${MaterialLocalizations.of(context).formatMediumDate(local)} · '
        '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  String _text(String english, String arabic) =>
      LanguageService.isArabic ? arabic : english;
}
