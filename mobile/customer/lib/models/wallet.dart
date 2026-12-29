class WalletPendingTopups {
  const WalletPendingTopups({required this.count, required this.amount});

  final int count;
  final String amount;

  factory WalletPendingTopups.fromJson(Map<String, dynamic> json) =>
      WalletPendingTopups(
        count: (json['count'] as num?)?.toInt() ?? 0,
        amount: _money(json['amount']),
      );
}

String _money(Object? value) {
  final parsed = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
  if (parsed == null) return '0.00';
  return parsed.toStringAsFixed(2);
}

class WalletPendingWithdrawal {
  const WalletPendingWithdrawal({required this.amount});

  final String amount;

  factory WalletPendingWithdrawal.fromJson(dynamic json) {
    if (json is Map) {
      return WalletPendingWithdrawal(
        amount: Map<String, dynamic>.from(json)['amount']?.toString() ?? '0.00',
      );
    }
    final parsed = json is num ? json.toDouble() : double.tryParse(json?.toString() ?? '');
    return WalletPendingWithdrawal(amount: (parsed ?? 0).toStringAsFixed(2));
  }
}

class Wallet {
  const Wallet({
    required this.balance,
    required this.available,
    required this.pendingTopups,
    this.pendingWithdrawal,
    this.defaultPaymentMethod,
  });

  final String balance;
  final String available;
  final WalletPendingTopups pendingTopups;
  final WalletPendingWithdrawal? pendingWithdrawal;
  final String? defaultPaymentMethod;

  bool get isNegative => (double.tryParse(balance) ?? 0) < 0;

  double? get availableAmount => double.tryParse(available);

  bool get isAvailableNegative =>
      availableAmount != null && availableAmount! < 0;

  bool canAfford(double amount) {
    final spendable = availableAmount;
    return spendable != null && spendable >= amount;
  }

  factory Wallet.fromJson(Map<String, dynamic> json) {
    final pendingWithdrawalJson = json['pendingWithdrawal'];
    return Wallet(
      balance: _money(json['balance']),
      available: _money(json['available']),
      pendingTopups: json['pendingTopups'] is Map
          ? WalletPendingTopups.fromJson(
              Map<String, dynamic>.from(json['pendingTopups'] as Map),
            )
          : const WalletPendingTopups(count: 0, amount: '0.00'),
      pendingWithdrawal: pendingWithdrawalJson == null
          ? null
          : WalletPendingWithdrawal.fromJson(pendingWithdrawalJson),
      defaultPaymentMethod: json['defaultPaymentMethod']?.toString(),
    );
  }
}

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.type,
    required this.amount,
    this.balanceAfter,
    this.shipmentId,
    this.topupId,
    this.withdrawalId,
    this.note,
    this.createdAt,
  });

  final String id;
  final String type;
  final String amount;
  final String? balanceAfter;
  final String? shipmentId;
  final String? topupId;
  final String? withdrawalId;
  final String? note;
  final DateTime? createdAt;

  bool get isIncoming => (double.tryParse(amount) ?? 0) > 0;

  bool get isOutgoing => (double.tryParse(amount) ?? 0) < 0;

  factory WalletTransaction.fromJson(Map<String, dynamic> json) =>
      WalletTransaction(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        amount: _money(json['amount']),
        balanceAfter: json['balanceAfter'] == null ? null : _money(json['balanceAfter']),
        shipmentId: json['shipmentId']?.toString(),
        topupId: json['topupId']?.toString(),
        withdrawalId: json['withdrawalId']?.toString(),
        note: json['note']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      );
}

class WalletPayoutAccount {
  const WalletPayoutAccount({
    this.id,
    required this.method,
    required this.holderName,
    required this.bankName,
    required this.accountLast4,
    this.status,
    this.rejectionCode,
    this.rejectionReason,
    this.createdAt,
  });

  final String? id;
  final String method;
  final String holderName;
  final String bankName;
  final String accountLast4;
  final String? status;
  final String? rejectionCode;
  final String? rejectionReason;
  final DateTime? createdAt;

  factory WalletPayoutAccount.fromJson(Map<String, dynamic> json) =>
      WalletPayoutAccount(
        id: json['id']?.toString(),
        method: json['method']?.toString() ?? '',
        holderName: json['holderName']?.toString() ?? '',
        bankName: json['bankName']?.toString() ?? '',
        accountLast4:
            json['accountLast4']?.toString() ?? json['accountNumber']?.toString() ?? '',
        status: json['status']?.toString(),
        rejectionCode: json['rejectionCode']?.toString(),
        rejectionReason: json['rejectionReason']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      );
}

class WalletPayoutAccountResponse {
  const WalletPayoutAccountResponse({required this.payoutAccount});

  final WalletPayoutAccount? payoutAccount;

  factory WalletPayoutAccountResponse.fromJson(
    Map<String, dynamic> json,
  ) => WalletPayoutAccountResponse(
        payoutAccount: json['payoutAccount'] is Map
            ? WalletPayoutAccount.fromJson(
                Map<String, dynamic>.from(json['payoutAccount'] as Map),
              )
            : null,
      );
}

class WalletPageData {
  const WalletPageData({
    required this.items,
    required this.page,
    required this.hasMore,
  });

  final List<WalletTransaction> items;
  final int page;
  final bool hasMore;

  factory WalletPageData.fromJson(Map<String, dynamic> json, List<WalletTransaction> items) =>
      WalletPageData(
        items: items,
        page: (json['page'] as num?)?.toInt() ?? 1,
        hasMore: json['hasMore'] == true,
      );
}

class WalletTopup {
  const WalletTopup({
    required this.id,
    required this.amount,
    required this.status,
    this.reference,
    this.rejectionReason,
    this.proofUrl,
    this.createdAt,
    this.reviewedAt,
  });

  final String id;
  final String amount;
  final String status;
  final String? reference;
  final String? rejectionReason;
  final String? proofUrl;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  factory WalletTopup.fromJson(Map<String, dynamic> json) => WalletTopup(
        id: json['id']?.toString() ?? '',
        amount: _money(json['amount']),
        status: json['status']?.toString() ?? '',
        reference: json['reference']?.toString(),
        rejectionReason: json['rejectionReason']?.toString(),
        proofUrl: json['proofUrl']?.toString(),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
        reviewedAt: DateTime.tryParse(json['reviewedAt']?.toString() ?? ''),
      );
}

class WalletWithdrawalAccount {
  const WalletWithdrawalAccount({
    this.method,
    this.holderName,
    this.bankName,
    this.accountLast4,
  });

  final String? method;
  final String? holderName;
  final String? bankName;
  final String? accountLast4;

  factory WalletWithdrawalAccount.fromJson(dynamic json) {
    if (json is! Map) return const WalletWithdrawalAccount();
    final map = Map<String, dynamic>.from(json);
    return WalletWithdrawalAccount(
      method: map['method']?.toString(),
      holderName: map['holderName']?.toString(),
      bankName: map['bankName']?.toString(),
      accountLast4: map['accountLast4']?.toString(),
    );
  }
}

class WalletWithdrawal {
  const WalletWithdrawal({
    required this.id,
    required this.amount,
    required this.status,
    this.reference,
    this.rejectionReason,
    this.account,
    this.createdAt,
    this.processedAt,
  });

  final String id;
  final String amount;
  final String status;
  final String? reference;
  final String? rejectionReason;
  final WalletWithdrawalAccount? account;
  final DateTime? createdAt;
  final DateTime? processedAt;

  factory WalletWithdrawal.fromJson(Map<String, dynamic> json) =>
      WalletWithdrawal(
        id: json['id']?.toString() ?? '',
        amount: _money(json['amount']),
        status: json['status']?.toString() ?? '',
        reference: json['reference']?.toString(),
        rejectionReason: json['rejectionReason']?.toString(),
        account: json['account'] == null
            ? null
            : WalletWithdrawalAccount.fromJson(json['account']),
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
        processedAt: DateTime.tryParse(json['processedAt']?.toString() ?? ''),
      );
}
