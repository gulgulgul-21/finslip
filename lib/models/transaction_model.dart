enum TransactionType {
  expense,
  income,
  invest,
  transfer;

  static TransactionType fromString(String value) {
    return TransactionType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TransactionType.expense,
    );
  }
}

class TransactionModel {
  final String id;
  final TransactionType type;
  final double amount;
  final String categoryId;
  final String accountId;
  final String? toAccountId;
  final DateTime dateTime;
  final String note;
  final String? merchantName;
  final String? slipImagePath;
  final String? slipRefId;
  final String? bankCode;
  final String? bankName;
  final bool isAutoDetected;
  final String tags;
  final String? folderId;
  final String? foreignCurrency;
  final double? foreignAmount;
  final double? exchangeRate;
  final String? assetSymbol;
  final DateTime createdAt;

  const TransactionModel({
    required this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.accountId,
    this.toAccountId,
    required this.dateTime,
    this.note = '',
    this.merchantName,
    this.slipImagePath,
    this.slipRefId,
    this.bankCode,
    this.bankName,
    this.isAutoDetected = false,
    this.tags = '',
    this.folderId,
    this.foreignCurrency,
    this.foreignAmount,
    this.exchangeRate,
    this.assetSymbol,
    required this.createdAt,
  });

  bool get hasForeignCurrency =>
      foreignCurrency != null &&
      foreignCurrency!.isNotEmpty &&
      foreignCurrency != 'THB' &&
      (foreignAmount ?? 0) > 0;

  TransactionModel copyWith({
    String? id,
    TransactionType? type,
    double? amount,
    String? categoryId,
    String? accountId,
    String? toAccountId,
    DateTime? dateTime,
    String? note,
    String? merchantName,
    String? slipImagePath,
    String? slipRefId,
    String? bankCode,
    String? bankName,
    bool? isAutoDetected,
    String? tags,
    String? folderId,
    bool clearFolder = false,
    String? foreignCurrency,
    double? foreignAmount,
    double? exchangeRate,
    String? assetSymbol,
    bool clearForeign = false,
    DateTime? createdAt,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      dateTime: dateTime ?? this.dateTime,
      note: note ?? this.note,
      merchantName: merchantName ?? this.merchantName,
      slipImagePath: slipImagePath ?? this.slipImagePath,
      slipRefId: slipRefId ?? this.slipRefId,
      bankCode: bankCode ?? this.bankCode,
      bankName: bankName ?? this.bankName,
      isAutoDetected: isAutoDetected ?? this.isAutoDetected,
      tags: tags ?? this.tags,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      foreignCurrency:
          clearForeign ? null : (foreignCurrency ?? this.foreignCurrency),
      foreignAmount:
          clearForeign ? null : (foreignAmount ?? this.foreignAmount),
      exchangeRate: clearForeign ? null : (exchangeRate ?? this.exchangeRate),
      assetSymbol: clearForeign ? null : (assetSymbol ?? this.assetSymbol),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type.name,
    'amount': amount,
    'category_id': categoryId,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'date_time': dateTime.millisecondsSinceEpoch,
    'note': note,
    'merchant_name': merchantName,
    'slip_image_path': slipImagePath,
    'slip_ref_id': slipRefId,
    'bank_code': bankCode,
    'bank_name': bankName,
    'is_auto_detected': isAutoDetected ? 1 : 0,
    'tags': tags,
    'folder_id': folderId,
    'foreign_currency': foreignCurrency,
    'foreign_amount': foreignAmount,
    'exchange_rate': exchangeRate,
    'asset_symbol': assetSymbol,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory TransactionModel.fromMap(Map<String, dynamic> map) => TransactionModel(
    id: map['id'] as String,
    type: TransactionType.fromString(map['type'] as String? ?? 'expense'),
    amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    categoryId: map['category_id'] as String? ?? 'cat_other_exp',
    accountId: map['account_id'] as String? ?? 'acc_cash',
    toAccountId: map['to_account_id'] as String?,
    dateTime: DateTime.fromMillisecondsSinceEpoch(
      map['date_time'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
    note: map['note'] as String? ?? '',
    merchantName: map['merchant_name'] as String?,
    slipImagePath: map['slip_image_path'] as String?,
    slipRefId: map['slip_ref_id'] as String?,
    bankCode: map['bank_code'] as String?,
    bankName: map['bank_name'] as String?,
    isAutoDetected: (map['is_auto_detected'] as int? ?? 0) == 1,
    tags: map['tags'] as String? ?? '',
    folderId: map['folder_id'] as String?,
    foreignCurrency: map['foreign_currency'] as String?,
    foreignAmount: (map['foreign_amount'] as num?)?.toDouble(),
    exchangeRate: (map['exchange_rate'] as num?)?.toDouble(),
    assetSymbol: map['asset_symbol'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
  );
}
