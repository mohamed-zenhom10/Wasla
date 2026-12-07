import 'package:flutter/material.dart';
import 'package:main/components/main_button.dart';
import 'package:main/components/second_button.dart';
import 'package:main/models/shipment.dart';
import 'package:main/pages/shipment_details_page.dart';
import 'package:main/screens/home_screen.dart';
import 'package:main/services/cargo_order_service.dart';
import 'package:main/services/language_service.dart';
import 'package:main/services/shipment_service.dart';
import 'package:main/services/wallet_service.dart';
import 'package:main/theme/app_theme.dart';

class VehiclesSmallPage extends StatefulWidget {
  const VehiclesSmallPage({super.key, required this.draft});

  final CargoOrderDraft draft;

  @override
  State<VehiclesSmallPage> createState() => _VehiclesSmallPageState();
}

class _VehiclesSmallPageState extends State<VehiclesSmallPage> {
  final _service = ShipmentService();
  final _walletService = WalletService();
  String? _selectedQuoteId;
  String? _errorMessage;
  String? _errorCode;
  bool _isLoading = false;
  String? _walletBalance;

  Shipment? get _shipment => widget.draft.shipment;

  @override
  void initState() {
    super.initState();
    _autoSelectRecommended();
    _loadWalletBalance();
  }

  Future<void> _loadWalletBalance() async {
    try {
      final wallet = await _walletService.getWallet();
      if (mounted) {
        setState(() {
          _walletBalance = wallet.balance;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _walletBalance = '0';
        });
      }
    }
  }

  void _autoSelectRecommended() {
    final shipment = _shipment;
    if (shipment == null || shipment.acceptedQuote != null) return;
    if (_selectedQuoteId != null) return;
    final aiVehicleTypeId = widget.draft.aiRecommendedVehicleTypeId;
    if (aiVehicleTypeId != null) {
      for (final quote in shipment.quotes) {
        if (quote.vehicleTypeId == aiVehicleTypeId &&
            quote.status == 'offered' &&
            !quote.isExpired) {
          _selectedQuoteId = quote.id;
          widget.draft.selectedQuote = quote;
          return;
        }
      }
    }
    for (final quote in shipment.quotes) {
      if (quote.recommended && quote.status == 'offered' && !quote.isExpired) {
        _selectedQuoteId = quote.id;
        widget.draft.selectedQuote = quote;
        return;
      }
    }
  }

  void _viewTrips() {
    final navigator = Navigator.of(context);
    final homeState = HomeScreenState.instance;
    if (homeState == null) {
      navigator.pop();
      return;
    }
    final homeRoute = ModalRoute.of(homeState.context);
    navigator.popUntil((route) => route == homeRoute);
    homeState.setTab(1);
  }

  bool _isAiRecommended(ShipmentQuote quote) =>
      quote.vehicleTypeId == widget.draft.aiRecommendedVehicleTypeId;

  String _vehicleName(String id) {
    final catalog = widget.draft.catalog;
    for (final vehicle
        in catalog?.vehicleTypes ?? const <ShipmentVehicleType>[]) {
      if (vehicle.id == id) {
        return vehicle.nameEn.isNotEmpty
            ? LanguageService.displayName(vehicle.nameAr, vehicle.nameEn)
            : vehicle.code ?? 'Vehicle';
      }
    }
    return 'Vehicle type $id';
  }

  Future<void> _acceptSelectedQuote() async {
    final shipment = _shipment;
    if (shipment == null || _selectedQuoteId == null || _isLoading) return;
    ShipmentQuote? selected;
    for (final quote in shipment.quotes) {
      if (quote.id == _selectedQuoteId) selected = quote;
    }
    if (selected == null) {
      _showError('Select an available price.');
      return;
    }
    if (!await _walletService.hasUsableBalance()) {
      _showError(
        'Your wallet balance is negative. Top up your wallet before accepting this price.',
      );
      return;
    }
    if (widget.draft.paymentMethod == 'wallet') {
      final wallet = await _walletService.getWallet();
      final balance =
          double.tryParse(wallet.available) ??
          double.tryParse(wallet.balance) ??
          0;
      final fare = double.tryParse(selected.customerAmount) ?? 0;
      if (balance < fare) {
        _showError(
          'The wallet balance is insufficient for this price. Top up your wallet or choose cash for the recipient to pay.',
        );
        return;
      }
    }
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _errorCode = null;
    });
    try {
      final updated = await _service.acceptQuote(
        shipment: shipment,
        quote: selected,
      );
      widget.draft.shipment = updated;
      if (updated.acceptedQuote == null) {
        _showError(
          'The server response did not include an accepted price. Refresh shipment details before continuing.',
        );
        return;
      }
      widget.draft.selectedQuote = updated.acceptedQuote;
      if (widget.draft.paymentMethod == 'wallet') {
        await _walletService.getWallet();
      }
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ShipmentDetailsPage(
            shipmentId: updated.id,
            initialShipment: updated,
          ),
        ),
      );
    } on ShipmentApiException catch (error) {
      if (error.code == 'QUOTE_EXPIRED' ||
          error.code == 'QUOTE_OUTDATED' ||
          error.code == 'QUOTE_NOT_AVAILABLE') {
        widget.draft.selectedQuote = null;
        _selectedQuoteId = null;
      }
      _showError(
        error.code == 'WALLET_NEGATIVE'
            ? 'Your wallet balance is negative. Top up your wallet before requesting a shipment.'
            : error.code == 'WALLET_TOO_LOW'
            ? 'The wallet balance is too low for this shipment. Top up your wallet or choose cash for the recipient to pay.'
            : error.message,
        code: error.code,
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message, {String? code}) {
    if (mounted) {
      setState(() {
        _errorMessage = message;
        _errorCode = code;
      });
    }
  }

  Future<void> _changePickupTime() async {
    final shipment = _shipment;
    if (shipment == null || _isLoading) return;
    final now = DateTime.now();
    final lead = widget.draft.catalog?.minScheduleLeadMinutes ?? 30;
    final earliest = now.add(Duration(minutes: lead + 2));
    final date = await showDatePicker(
      context: context,
      initialDate: earliest,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(earliest),
    );
    if (time == null || !mounted) return;
    final pickupAt = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _errorCode = null;
    });
    try {
      final updated = await _service.updateDraft(shipment, {
        'pickupType': 'scheduled',
        'pickupAt': pickupAt.toUtc().toIso8601String(),
      });
      widget.draft
        ..shipment = updated
        ..pickupType = 'scheduled'
        ..scheduledAt = pickupAt;
      widget.draft.shipment = await _service.requestQuotes(updated);
      widget.draft.selectedQuote = null;
      _selectedQuoteId = null;
      _autoSelectRecommended();
    } on ShipmentApiException catch (error) {
      _showError(error.message, code: error.code);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shipment = _shipment;
    final quotes = shipment?.quotes ?? const <ShipmentQuote>[];
    final paymentMethod = widget.draft.paymentMethod ?? 'cash';
    final isWallet = paymentMethod == 'wallet';
    final balance = double.tryParse(_walletBalance ?? '0') ?? 0;
    final isNegative = balance < 0;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  const SizedBox(height: 16),
                  Text(
                    shipment?.acceptedQuote == null
                        ? 'Available vehicle prices'
                        : 'Accepted vehicle price',
                    style: AppTypography.headingSm,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Shipment #${shipment?.id ?? '—'} · ${shipment?.status ?? 'unknown'}',
                    style: AppTypography.bodySm,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  // Wallet balance indicator at price selection stage
                  if (isWallet) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: isNegative ? const Color(0xFFFFF2EF) : AppColors.light,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isNegative ? AppColors.accent : AppColors.borderLight,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.account_balance_wallet,
                            size: 16,
                            color: isNegative ? AppColors.accent : AppColors.darkGreen,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isNegative
                                  ? 'Wallet balance: $_walletBalance EGP (negative) — Top up before confirming price'
                                  : 'Wallet balance: $_walletBalance EGP',
                              style: AppTypography.bodySm.copyWith(
                                color: isNegative ? AppColors.accent : AppColors.darkGreen,
                                fontWeight: isNegative ? FontWeight.w600 : FontWeight.normal,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  const SizedBox(height: 16),
                  if (_errorMessage != null) ...[
                    _errorCard(_errorMessage!),
                    if (_errorCode == 'SCHEDULE_TOO_SOON')
                      TextButton.icon(
                        onPressed: _isLoading ? null : _changePickupTime,
                        icon: const Icon(Icons.schedule),
                        label: const Text('Choose a new pickup time'),
                      ),
                  ],
                  if (quotes.isEmpty)
                    _emptyQuotes()
                  else
                    for (final quote in quotes)
                      _quoteCard(quote, selected: _selectedQuoteId == quote.id),
                  if (shipment?.acceptedQuote != null)
                    _quoteCard(shipment!.acceptedQuote!, selected: true),
                  const SizedBox(height: 20),
                ],
              ),
            ),
            if (shipment?.acceptedQuote == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  children: [
                    WaslaButton(
                      text: 'Confirm selected price',
                      variant: WaslaButtonVariant.primary,
                      isLoading: _isLoading,
                      onPressed: _selectedQuoteId == null || _isLoading
                          ? null
                          : _acceptSelectedQuote,
                    ),
                    const SizedBox(height: 8),
                    WaslaButtonTwo(
                      text: 'View trips',
                      onPressed: _viewTrips,
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: WaslaButton(
                  text: 'View shipment details',
                  variant: WaslaButtonVariant.primary,
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ShipmentDetailsPage(
                        shipmentId: shipment!.id,
                        initialShipment: shipment,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
    child: Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, size: 24),
        ),
        const Spacer(),
        Text('WASLA', style: AppTypography.eyebrow),
        const SizedBox(width: 48),
      ],
    ),
  );

  Widget _emptyQuotes() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'There are no current prices. Request prices again when the shipment is ready.',
      style: AppTypography.bodySm,
      textAlign: TextAlign.center,
    ),
  );

  Widget _errorCard(String message) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.light,
      border: Border.all(color: AppColors.accent),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(message, style: AppTypography.bodySm),
  );

  Widget _quoteCard(ShipmentQuote quote, {required bool selected}) {
    final vehicle = widget.draft.catalog?.vehicleTypes
        .where((item) => item.id == quote.vehicleTypeId)
        .firstOrNull;
    final isAccepted =
        widget.draft.shipment?.acceptedQuote?.id == quote.id ||
        quote.status == 'accepted';

    // Check wallet balance for this quote if wallet payment is selected
    final paymentMethod = widget.draft.paymentMethod ?? 'cash';
    final isWallet = paymentMethod == 'wallet';
    final balance = double.tryParse(_walletBalance ?? '0') ?? 0;
    final fare = double.tryParse(quote.customerAmount) ?? 0;
    final isWalletInsufficient = isWallet && balance < fare && balance >= 0;
    final isWalletNegative = isWallet && balance < 0;

    return Card(
      color:
          isWalletInsufficient
              ? const Color(0xFFFFF2EF)
              : selected
              ? const Color(0xFFFFF2EF)
              : AppColors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color:
              isWalletInsufficient
                  ? AppColors.accent
                  : selected
                  ? AppColors.accent
                  : AppColors.light,
          width: isWalletInsufficient || selected ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap:
            _isLoading ||
                isAccepted ||
                quote.isExpired ||
                widget.draft.shipment?.acceptedQuote != null
            ? null
            : () => setState(() {
                _selectedQuoteId = quote.id;
                widget.draft.selectedQuote = quote;
              }),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (vehicle?.imageUrl case final imageUrl?)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        imageUrl,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _vehicleIcon(),
                      ),
                    )
                  else
                    _vehicleIcon(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _vehicleName(quote.vehicleTypeId),
                      style: AppTypography.bodyMd.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  if (_isAiRecommended(quote))
                    const Chip(
                      label: Text('AI suggested'),
                      visualDensity: VisualDensity.compact,
                    )
                  else if (quote.recommended)
                    const Chip(
                      label: Text('Recommended'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                quote.customerAmount.isEmpty
                    ? 'Customer price unavailable'
                    : quote.customerAmount,
                style: AppTypography.headingSm.copyWith(
                  color: AppColors.darkGreen,
                ),
              ),
              if (quote.helpersCount > 0) ...[
                const SizedBox(height: 4),
                Text(
                  '${quote.helpersCount} helper(s) · ${quote.helpersAmount}',
                  style: AppTypography.bodyXs,
                ),
              ],
              const SizedBox(height: 4),
              Text(
                quote.expiresAt == null
                    ? 'Expiry time unavailable'
                    : quote.isExpired
                    ? 'Expired'
                    : 'Valid until ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(quote.expiresAt!.toLocal()))}',
                style: AppTypography.bodyXs,
              ),
              if (isAccepted) ...[
                const SizedBox(height: 8),
                Text('Accepted by server', style: AppTypography.labelSm),
              ],
              // Wallet balance warning on quote card
              if (isWalletInsufficient) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF2EF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.accent),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Wallet balance (${_walletBalance ?? '0'} EGP) is lower than this price. Top up or choose cash.',
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (isWalletNegative) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF2EF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.accent),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 14,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Wallet balance is negative (${_walletBalance ?? '0'} EGP). Top up before confirming any price.',
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _vehicleIcon() => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      color: AppColors.light,
      borderRadius: BorderRadius.circular(8),
    ),
    child: const Icon(
      Icons.local_shipping_outlined,
      color: AppColors.darkGreen,
    ),
  );
}
