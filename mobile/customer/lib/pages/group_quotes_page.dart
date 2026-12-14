import 'package:flutter/material.dart';
import 'package:main/components/cargo_components.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/shipment_group.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_group_service.dart';
import 'package:main/theme/app_theme.dart';

class GroupQuotesPage extends StatefulWidget {
  const GroupQuotesPage({
    super.key,
    required this.groupId,
    this.pickupType = 'now',
    this.pickupAt,
    this.onQuoteAccepted,
    this.onDriverRequested,
  });

  final String groupId;
  final String pickupType;
  final DateTime? pickupAt;
  final ValueChanged<GroupQuote>? onQuoteAccepted;
  final VoidCallback? onDriverRequested;

  @override
  State<GroupQuotesPage> createState() => _GroupQuotesPageState();
}

class _GroupQuotesPageState extends State<GroupQuotesPage> {
  final _service = ShipmentGroupService();
  List<GroupQuote> _quotes = [];
  bool _isLoading = true;
  String? _error;
  GroupQuote? _acceptedQuote;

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
      // Use 'now' as default pickupType per API contract
      final group = await _service.getQuotes(
        groupId: widget.groupId,
        pickupType: widget.pickupType,
        pickupAt: widget.pickupType == 'scheduled'
            ? widget.pickupAt?.toUtc().toIso8601String()
            : null,
      );
      if (!mounted) return;
      setState(() {
        _quotes = group.quotes;
        _acceptedQuote = group.acceptedPrice;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _getErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  String _getErrorMessage(dynamic error) {
    if (error is ShipmentGroupException) {
      return error.message;
    }
    return error.toString();
  }

  Future<void> _acceptQuote(GroupQuote quote) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accept Quote'),
        content: Text(
          'Are you sure you want to accept this quote for ${quote.customerAmount}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accent),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      // Accept quote by vehicleTypeId, not quote.id per API contract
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
      widget.onQuoteAccepted?.call(acceptedPrice);
      setState(() {
        _acceptedQuote = acceptedPrice;
        _quotes = group.quotes;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to accept quote: ${_getErrorMessage(e)}'),
        ),
      );
    }
  }

  Future<void> _requestDriver() async {
    if (_acceptedQuote == null || _isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final group = await _service.requestDriver(widget.groupId);
      if (!mounted) return;
      Navigator.of(context).pop(group);
      widget.onDriverRequested?.call();
    } on ShipmentGroupException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _isLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = LanguageService.isArabic;

    return CargoPageScaffold(
      title: isArabic ? 'عروض الأسعار المتاحة' : 'Available Quotes',
      step: 0,
      buttonText: isArabic ? 'تحديث' : 'Refresh',
      onContinue: _loadQuotes,
      isLoading: _isLoading,
      child: _buildBody(isArabic),
    );
  }

  Widget _buildBody(bool isArabic) {
    if (_isLoading && _quotes.isEmpty) {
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
        title: isArabic ? 'تعذر تحميل عروض الأسعار' : 'Could not load quotes',
        message: _error!,
        onRetry: _loadQuotes,
      );
    }

    if (_quotes.isEmpty) {
      return _emptyState(
        isArabic: isArabic,
        icon: Icons.local_offer_outlined,
        title: isArabic ? 'لا توجد عروض أسعار' : 'No quotes available',
        message: isArabic
            ? 'لم يستلم أي سائق طلبك بعد'
            : 'No drivers have quoted on your group order yet',
        onRetry: _loadQuotes,
      );
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_acceptedQuote != null) ...[
            _AcceptedQuoteBanner(
              quote: _acceptedQuote!,
              onRequestDriver: _requestDriver,
            ),
            const SizedBox(height: 24),
          ],
          Text(
            _acceptedQuote != null
                ? (isArabic ? 'عروض أسعار أخرى' : 'Other Quotes')
                : (isArabic ? 'العروض المتاحة' : 'Available Quotes'),
            style: AppTypography.headingSm,
          ),
          const SizedBox(height: 16),
          for (final quote in _quotes)
            if (quote.vehicleTypeId != _acceptedQuote?.vehicleTypeId)
              _QuoteCard(
                quote: quote,
                isRecommended: quote.recommended,
                onAccept: _acceptedQuote == null
                    ? () => _acceptQuote(quote)
                    : null,
                isExpired: quote.isExpired,
              ),
          if (_acceptedQuote == null && _quotes.any((q) => !q.isExpired)) ...[
            const SizedBox(height: 24),
            NoticePanel(
              icon: Icons.info_outline,
              text: isArabic
                  ? 'اختر عرضاً للمتابعة. العروض تنتهي في الوقت المحدد.'
                  : 'Select a quote to proceed. Quotes expire at the time shown.',
            ),
          ],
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
}

class _AcceptedQuoteBanner extends StatelessWidget {
  const _AcceptedQuoteBanner({required this.quote, this.onRequestDriver});

  final GroupQuote quote;
  final VoidCallback? onRequestDriver;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent, width: 2),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check,
                  color: AppColors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quote Accepted',
                      style: AppTypography.bodyMd.copyWith(
                        color: AppColors.darkGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Amount: ${quote.customerAmount}',
                      style: AppTypography.bodySm.copyWith(
                        color: AppColors.darkGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (onRequestDriver != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: MainButton(text: 'اطلب سواق', onPressed: onRequestDriver!),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard({
    required this.quote,
    required this.isRecommended,
    this.onAccept,
    required this.isExpired,
  });

  final GroupQuote quote;
  final bool isRecommended;
  final VoidCallback? onAccept;
  final bool isExpired;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isRecommended ? AppColors.accent : AppColors.borderLight,
          width: isRecommended ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (isRecommended)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Recommended',
                      style: AppTypography.bodyXs.copyWith(
                        color: AppColors.white,
                      ),
                    ),
                  ),
                if (isRecommended) const SizedBox(width: 8),
                if (isExpired)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'Expired',
                      style: AppTypography.bodyXs.copyWith(color: Colors.red),
                    ),
                  ),
                const Spacer(),
                if (quote.vehicleTypeImageUrl != null &&
                    quote.vehicleTypeImageUrl!.isNotEmpty)
                  Image.network(
                    quote.vehicleTypeImageUrl!,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      width: 48,
                      height: 48,
                      color: AppColors.light,
                      child: const Icon(
                        Icons.local_shipping,
                        color: AppColors.gray,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        quote.vehicleTypeNameEn ?? quote.vehicleTypeId,
                        style: AppTypography.bodyMd.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      quote.customerAmount,
                      style: AppTypography.headingMd.copyWith(
                        color: AppColors.darkGreen,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (quote.expiresAt != null)
                      Text(
                        _formatExpiry(quote.expiresAt),
                        style: AppTypography.bodyXs.copyWith(
                          color: isExpired ? Colors.red : AppColors.gray,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (onAccept != null && !isExpired) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: MainButton(text: 'Accept Quote', onPressed: onAccept!),
              ),
            ] else if (isExpired) ...[
              const SizedBox(height: 16),
              const Text(
                'This quote has expired and cannot be accepted.',
                style: TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatExpiry(DateTime? expiresAt) {
    if (expiresAt == null) return 'No expiry';
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return 'Expired';
    if (diff.inHours > 24) {
      return 'Expires in ${diff.inDays} day${diff.inDays > 1 ? 's' : ''}';
    }
    return 'Expires in ${diff.inHours}h ${diff.inMinutes % 60}m';
  }
}
