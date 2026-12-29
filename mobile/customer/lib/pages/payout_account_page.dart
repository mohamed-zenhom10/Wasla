import 'package:flutter/material.dart';
import 'package:main/components/app_page_header.dart';
import 'package:main/components/main_button.dart';
import 'package:main/models/wallet.dart';
import 'package:main/services/wallet_service.dart';
import 'package:main/theme/app_theme.dart';

String _normalizePayoutAccountNumber(String value) =>
    value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

bool _validPayoutAccountNumber(String value) =>
    RegExp(r'^\+?[A-Z0-9]{6,34}$').hasMatch(value);

class PayoutAccountPage extends StatefulWidget {
  const PayoutAccountPage({super.key});

  @override
  State<PayoutAccountPage> createState() => _PayoutAccountPageState();
}

class _PayoutAccountPageState extends State<PayoutAccountPage> {
  final _service = WalletService();
  final _formKey = GlobalKey<FormState>();
  final _holderNameController = TextEditingController();
  final _bankNameController = TextEditingController();
  final _accountNumberController = TextEditingController();
  String _method = 'bank_account';
  WalletPayoutAccount? _account;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _holderNameController.dispose();
    _bankNameController.dispose();
    _accountNumberController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_isLoading) setState(() => _isLoading = true);
    setState(() => _error = null);
    try {
      final account = await _service.getPayoutAccount();
      if (!mounted) return;
      setState(() {
        _account = account;
        if (account != null) {
          _method =
              account.method == 'wallet' ? 'wallet' : 'bank_account';
          _holderNameController.text = account.holderName;
          _bankNameController.text = account.bankName;
          _accountNumberController.clear();
        }
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = WalletService.readableError(error));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final account = await _service.savePayoutAccount(
        method: _method,
        holderName: _holderNameController.text.trim(),
        bankName: _bankNameController.text.trim(),
        accountNumber: _normalizePayoutAccountNumber(
          _accountNumberController.text,
        ),
      );
      if (!mounted) return;
      setState(() {
        _account = account;
        _accountNumberController.clear();
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Payout account saved. It will be reviewed by an admin.',
          ),
        ),
      );
    } catch (error) {
      final message = WalletService.readableError(error);
      if (mounted) setState(() => _error = message);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _statusLabel(String? status) {
    switch (status?.trim().toLowerCase()) {
      case 'approved':
        return 'Approved';
      case 'pending':
        return 'Pending admin approval';
      case 'rejected':
        return 'Rejected';
      default:
        return _account == null ? 'Not submitted' : 'Status unavailable';
    }
  }

  Color _statusColor(String? status) {
    switch (status?.trim().toLowerCase()) {
      case 'approved':
        return AppColors.darkGreen;
      case 'pending':
        return const Color(0xFFB7791F);
      case 'rejected':
        return AppColors.accent;
      default:
        return AppColors.gray;
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = _statusLabel(_account?.status);
    final statusColor = _statusColor(_account?.status);

    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        foregroundColor: AppColors.darkGreen,
        elevation: 0,
        leading: const BackButton(),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                constraints.maxWidth > 600 ? 48 : 24,
                16,
                constraints.maxWidth > 600 ? 48 : 24,
                24,
              ),
              children: [
                const AppPageHeader(title: 'Payout account'),
                const SizedBox(height: 18),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (_error != null) ...[
                    _ErrorBanner(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  _StatusCard(
                    statusLabel: statusLabel,
                    statusColor: statusColor,
                    account: _account,
                  ),
                  const SizedBox(height: 16),
                  _ApprovalNotice(),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.borderLight),
                      boxShadow: const [AppShadows.card],
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _account == null
                                ? 'Add payout account'
                                : 'Update payout account',
                            style: AppTypography.headingSm,
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<String>(
                            initialValue: _method,
                            isExpanded: true,
                            isDense: true,
                            menuMaxHeight: 240,
                            decoration: _decoration(
                              label: 'Payout method',
                              hint: 'Choose how you receive payouts',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'bank_account',
                                child: Text(
                                  'Bank account',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'wallet',
                                child: Text(
                                  'Mobile wallet',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            onChanged: _isSaving
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    setState(() {
                                      _method = value;
                                      if (value == 'wallet') {
                                        _bankNameController.clear();
                                      }
                                    });
                                  },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _holderNameController,
                            enabled: !_isSaving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: _decoration(
                              label: 'Account holder name',
                              hint: 'Full name shown on the account',
                            ),
                            validator: (value) {
                              final holderName = (value ?? '').trim();
                              if (holderName.isEmpty) {
                                return 'Enter the account holder name.';
                              }
                              if (holderName.length > 100) {
                                return 'Holder name must be 100 characters or fewer.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _bankNameController,
                            enabled: !_isSaving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: _decoration(
                              label: _method == 'bank_account'
                                  ? 'Bank name'
                                  : 'Wallet provider (optional)',
                              hint: _method == 'bank_account'
                                  ? 'For example: National Bank'
                                  : 'For example: Vodafone Cash',
                            ),
                            validator: (value) {
                              final bankName = (value ?? '').trim();
                              if (_method == 'bank_account' &&
                                  bankName.isEmpty) {
                                return 'Enter the bank name.';
                              }
                              if (bankName.length > 100) {
                                return 'Bank or provider name must be 100 characters or fewer.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _accountNumberController,
                            enabled: !_isSaving,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.done,
                            decoration: _decoration(
                              label: _method == 'bank_account'
                                  ? 'Bank account number'
                                  : 'Wallet account number',
                              hint: _method == 'bank_account'
                                  ? 'Enter the full account or IBAN'
                                  : 'Enter the full wallet account number',
                            ),
                            validator: (value) {
                              final normalized =
                                  _normalizePayoutAccountNumber(value ?? '');
                              if (normalized.isEmpty) {
                                return _method == 'bank_account'
                                    ? 'Enter the bank account number.'
                                    : 'Enter the wallet account number.';
                              }
                              if (!_validPayoutAccountNumber(normalized)) {
                                return 'Account number must be 6 to 34 letters or numbers.';
                              }
                              return null;
                            },
                            onFieldSubmitted: (_) => _submit(),
                          ),
                          const SizedBox(height: 20),
                          MainButton(
                            text: _isSaving
                                ? 'Saving...'
                                : 'Save payout account',
                            isLoading: _isSaving,
                            onPressed: _isSaving ? null : _submit,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  InputDecoration _decoration({
    required String label,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppColors.light,
      labelStyle: AppTypography.labelMd,
      hintStyle: AppTypography.bodySm.copyWith(color: AppColors.gray),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 16,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: AppColors.borderLight),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: AppColors.borderLight),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.darkGreen, width: 1.5),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.statusLabel,
    required this.statusColor,
    required this.account,
  });

  final String statusLabel;
  final Color statusColor;
  final WalletPayoutAccount? account;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.light,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: statusColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(statusLabel, style: AppTypography.bodyMd),
            ],
          ),
          if (account != null) ...[
            const SizedBox(height: 12),
            Text(
              account!.method == 'wallet'
                  ? 'Mobile wallet'
                  : 'Bank account',
              style: AppTypography.labelMd,
            ),
            const SizedBox(height: 4),
            Text(
              '${account!.holderName} · Account ending ${account!.accountLast4}',
              style: AppTypography.bodySm,
            ),
            if (account!.bankName.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(account!.bankName, style: AppTypography.bodySm),
            ],
            if (account!.status?.toLowerCase() == 'rejected' &&
                account!.rejectionReason != null &&
                account!.rejectionReason!.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Reason: ${account!.rejectionReason}',
                style: AppTypography.bodySm.copyWith(color: AppColors.accent),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ApprovalNotice extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.success,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.admin_panel_settings_outlined,
            color: AppColors.darkGreen,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'A new or replaced payout account requires admin approval before withdrawals are allowed.',
              style: AppTypography.bodySm,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2EF),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.accent),
      ),
      child: Text(
        message,
        style: AppTypography.bodySm.copyWith(color: AppColors.accent),
      ),
    );
  }
}
