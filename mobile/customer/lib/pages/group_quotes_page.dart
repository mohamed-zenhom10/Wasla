import 'package:flutter/material.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/components/vehicle_price_card.dart';
import 'package:main/models/shipment.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/pages/group_details_page.dart';
import 'package:main/pages/group_driver_matching_page.dart';
import 'package:main/pages/group_order_review_page.dart';
import 'package:main/pages/group_tracking_page.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/theme/app_theme.dart';

class GroupQuotesPage extends StatefulWidget {
  const GroupQuotesPage({
    super.key,
    required this.groupId,
    this.pickupType = 'now',
    this.pickupAt,
    this.onQuoteAccepted,
  });

  final String groupId;
  final String pickupType;
  final DateTime? pickupAt;
  final ValueChanged<GroupQuote>? onQuoteAccepted;

  @override
  State<GroupQuotesPage> createState() => _GroupQuotesPageState();
}

class _GroupQuotesPageState extends State<GroupQuotesPage> {
  final _service = ShipmentGroupService();
  final _shipmentService = ShipmentService();
  List<GroupQuote> _quotes = [];
  ShipmentCatalog? _catalog;
  bool _isLoading = true;
  bool _isAccepting = false;
  String? _error;
  GroupQuote? _selectedQuote;

  @override
  void initState() {
    super.initState();
    _loadQuotes();
  }

  Future<void> _loadQuotes() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final current = await _service.getGroup(widget.groupId);
      if (!mounted) return;
      if (current.status == 'searching_driver') {
        await _showSearchingPage();
        return;
      }
      if (current.status == 'driver_assigned' ||
          current.status == 'in_progress' ||
          current.status == 'delivered' ||
          current.status == 'cancelled') {
        await _showGroupDetails(current.status);
        return;
      }
      if (current.acceptedPrice != null) {
        await _showReview(current);
        return;
      }

      final group = await _service.getQuotes(
        groupId: widget.groupId,
        pickupType: widget.pickupType,
        pickupAt: widget.pickupType == 'scheduled'
            ? widget.pickupAt?.toUtc().toIso8601String()
            : null,
        currentGroup: current,
      );
      ShipmentCatalog? catalog;
      try {
        catalog = await _shipmentService.getCatalog();
      } on ShipmentApiException {
        catalog = null;
      }
      if (!mounted) return;

      final available = group.quotes
          .where((quote) => !quote.isExpired)
          .toList();
      final recommended = available
          .where((quote) => quote.recommended)
          .toList();
      setState(() {
        _quotes = group.quotes;
        _catalog = catalog;
        _selectedQuote = recommended.isNotEmpty
            ? recommended.first
            : (available.isNotEmpty ? available.first : null);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ShipmentGroupException
            ? error.message
            : error.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _showSearchingPage() async {
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GroupDriverMatchingPage(groupId: widget.groupId),
      ),
    );
  }

  Future<void> _showGroupDetails(String status) async {
    if (!mounted) return;
    if (status == 'in_progress' || status == 'delivered') {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GroupTrackingPage(groupId: widget.groupId),
        ),
      );
    } else {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GroupDetailsPage(groupId: widget.groupId),
        ),
      );
    }
  }

  Future<void> _showReview(ShipmentGroup group) async {
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => GroupOrderReviewPage(group: group),
      ),
    );
  }

  Future<void> _acceptSelectedPrice() async {
    final quote = _selectedQuote;
    if (quote == null || quote.isExpired || _isAccepting) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a valid price first')),
      );
      return;
    }

    setState(() {
      _isAccepting = true;
      _error = null;
    });
    try {
      final group = await _service.acceptQuote(
        groupId: widget.groupId,
        vehicleTypeId: quote.vehicleTypeId,
      );
      if (!mounted) return;
      final acceptedPrice = group.acceptedPrice;
      if (acceptedPrice == null) {
        throw const FormatException(
          'Group response did not contain the accepted price.',
        );
      }
      if (group.stops.length < 2) {
        throw const FormatException(
          'Accepted group response did not include its Stops.',
        );
      }
      widget.onQuoteAccepted?.call(acceptedPrice);
      await _showReview(group);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ShipmentGroupException
                ? 'Failed to accept price: ${error.message}'
                : error.toString(),
          ),
        ),
      );
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isAccepting = false);
    }
  }

  String _vehicleName(GroupQuote quote) {
    final vehicle = _catalog?.vehicleTypes
        .where((item) => item.id == quote.vehicleTypeId)
        .firstOrNull;
    if (vehicle != null) {
      return vehicle.displayName(LanguageService.isArabic ? 'ar' : 'en');
    }
    return LanguageService.isArabic
        ? quote.vehicleTypeNameAr ??
              quote.vehicleTypeNameEn ??
              quote.vehicleTypeId
        : quote.vehicleTypeNameEn ?? quote.vehicleTypeId;
  }

  String? _vehicleImage(GroupQuote quote) {
    return _catalog?.vehicleTypes
            .where((item) => item.id == quote.vehicleTypeId)
            .firstOrNull
            ?.imageUrl ??
        quote.vehicleTypeImageUrl;
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;
    final canAccept =
        _selectedQuote != null && !_selectedQuote!.isExpired && !_isAccepting;

    return CargoPageScaffold(
      title: isArabic ? 'السعر المتاح' : 'Price',
      step: 0,
      buttonText: isArabic ? 'قبول السعر' : 'Accept Price',
      onContinue: canAccept ? _acceptSelectedPrice : null,
      isLoading: _isAccepting,
      child: _buildBody(isArabic),
    );
  }

  Widget _buildBody(bool isArabic) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }
    if (_error != null) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.cloud_off_outlined,
        title: isArabic ? 'تعذر تحميل السعر' : 'Could not load prices',
        message: _error!,
        onRetry: _loadQuotes,
      );
    }
    if (_quotes.isEmpty) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.local_offer_outlined,
        title: isArabic ? 'لا توجد أسعار متاحة' : 'No prices available',
        message: isArabic
            ? 'لم يتم إرجاع أسعار متاحة لطلبك بعد'
            : 'No available prices have been returned for your group order yet',
        onRetry: _loadQuotes,
      );
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isArabic ? 'اختر السعر والمركبة' : 'Select a price and vehicle',
            style: AppTypography.headingSm,
          ),
          const SizedBox(height: 16),
          for (final quote in _quotes)
            VehiclePriceCard(
              vehicleName: _vehicleName(quote),
              imageUrl: _vehicleImage(quote),
              price: quote.customerAmount,
              selected:
                  _selectedQuote?.vehicleTypeId == quote.vehicleTypeId &&
                  !quote.isExpired,
              recommended: quote.recommended,
              warning: quote.isExpired,
              expiryText: quote.expiresAt == null
                  ? null
                  : _formatExpiry(quote.expiresAt!, isArabic),
              expiryIsWarning: quote.isExpired,
              statusText: quote.isExpired
                  ? (isArabic
                        ? 'انتهت صلاحية هذا السعر'
                        : 'This price has expired')
                  : null,
              details: [
                if (quote.transportAmount != '0')
                  '${isArabic ? 'النقل' : 'Transport'}: ${quote.transportAmount}',
                if (quote.helpersAmount != '0')
                  '${isArabic ? 'المساعدون' : 'Helpers'}: ${quote.helpersAmount}',
                if (quote.groupDiscountAmount != '0')
                  '${isArabic ? 'خصم المجموعة' : 'Group discount'}: ${quote.groupDiscountAmount}',
                if (quote.couponDiscountAmount != null &&
                    quote.couponDiscountAmount != '0')
                  '${isArabic ? 'خصم القسيمة' : 'Coupon discount'}: ${quote.couponDiscountAmount}',
              ],
              onTap: quote.isExpired
                  ? null
                  : () => setState(() => _selectedQuote = quote),
            ),
          if (_quotes.every((quote) => quote.isExpired))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: NoticePanel(
                icon: Icons.info_outline,
                text: isArabic
                    ? 'انتهت صلاحية جميع الأسعار. أعد المحاولة لطلب أسعار جديدة.'
                    : 'All prices have expired. Retry to request updated prices.',
              ),
            ),
        ],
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

  String _formatExpiry(DateTime expiresAt, bool isArabic) {
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return isArabic ? 'منتهي' : 'Expired';
    if (diff.inHours > 24) {
      final days = diff.inDays;
      return isArabic
          ? 'ينتهي خلال $days يوم'
          : 'Expires in $days day${days > 1 ? 's' : ''}';
    }
    return isArabic
        ? 'ينتهي خلال ${diff.inHours} س ${diff.inMinutes % 60} د'
        : 'Expires in ${diff.inHours}h ${diff.inMinutes % 60}m';
  }
}
