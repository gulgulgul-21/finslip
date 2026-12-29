import 'transaction_model.dart';

enum SlipStatus {
  pending,
  approved,
  ignored;

  static SlipStatus fromString(String value) {
    return SlipStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SlipStatus.pending,
    );
  }
}

class PendingSlipModel {
  final String id;
  final String? mediaAssetId;
  final String imagePath;
  final double amount;
  final TransactionType suggestedType;
  final String suggestedCategoryId;
  final String suggestedAccountId;
  final String? suggestedToAccountId;
  final String? classificationReason;
  final DateTime transactionDate;
  final String? bankCode;
  final String? bankName;
  final String? slipRefId;
  final String? merchantOrRecipient;
  final String? foreignCurrency;
  final double? foreignAmount;
  final double? exchangeRate;
  final String rawOcrText;
  final String? rawQrPayload;
  final double confidence; // 0.0 - 1.0
  final bool isPossibleDuplicate;
  final SlipStatus status;
  final DateTime detectedAt;

  const PendingSlipModel({
    required this.id,
    this.mediaAssetId,
    required this.imagePath,
    required this.amount,
    this.suggestedType = TransactionType.expense,
    required this.suggestedCategoryId,
    required this.suggestedAccountId,
    this.suggestedToAccountId,
    this.classificationReason,
    required this.transactionDate,
    this.bankCode,
    this.bankName,
    this.slipRefId,
    this.merchantOrRecipient,
    this.foreignCurrency,
    this.foreignAmount,
    this.exchangeRate,
    this.rawOcrText = '',
    this.rawQrPayload,
    this.confidence = 0.0,
    this.isPossibleDuplicate = false,
    this.status = SlipStatus.pending,
    required this.detectedAt,
  });

  PendingSlipModel copyWith({
    String? id,
    String? mediaAssetId,
    String? imagePath,
    double? amount,
    TransactionType? suggestedType,
    String? suggestedCategoryId,
    String? suggestedAccountId,
    String? suggestedToAccountId,
    String? classificationReason,
    DateTime? transactionDate,
    String? bankCode,
    String? bankName,
    String? slipRefId,
    String? merchantOrRecipient,
    String? foreignCurrency,
    double? foreignAmount,
    double? exchangeRate,
    String? rawOcrText,
    String? rawQrPayload,
    double? confidence,
    bool? isPossibleDuplicate,
    SlipStatus? status,
    DateTime? detectedAt,
  }) {
    return PendingSlipModel(
      id: id ?? this.id,
      mediaAssetId: mediaAssetId ?? this.mediaAssetId,
      imagePath: imagePath ?? this.imagePath,
      amount: amount ?? this.amount,
      suggestedType: suggestedType ?? this.suggestedType,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
      suggestedAccountId: suggestedAccountId ?? this.suggestedAccountId,
      suggestedToAccountId: suggestedToAccountId ?? this.suggestedToAccountId,
      classificationReason: classificationReason ?? this.classificationReason,
      transactionDate: transactionDate ?? this.transactionDate,
      bankCode: bankCode ?? this.bankCode,
      bankName: bankName ?? this.bankName,
      slipRefId: slipRefId ?? this.slipRefId,
      merchantOrRecipient: merchantOrRecipient ?? this.merchantOrRecipient,
      foreignCurrency: foreignCurrency ?? this.foreignCurrency,
      foreignAmount: foreignAmount ?? this.foreignAmount,
      exchangeRate: exchangeRate ?? this.exchangeRate,
      rawOcrText: rawOcrText ?? this.rawOcrText,
      rawQrPayload: rawQrPayload ?? this.rawQrPayload,
      confidence: confidence ?? this.confidence,
      isPossibleDuplicate: isPossibleDuplicate ?? this.isPossibleDuplicate,
      status: status ?? this.status,
      detectedAt: detectedAt ?? this.detectedAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'media_asset_id': mediaAssetId,
    'image_path': imagePath,
    'amount': amount,
    'suggested_type': suggestedType.name,
    'suggested_category_id': suggestedCategoryId,
    'suggested_account_id': suggestedAccountId,
    'suggested_to_account_id': suggestedToAccountId,
    'classification_reason': classificationReason,
    'transaction_date': transactionDate.millisecondsSinceEpoch,
    'bank_code': bankCode,
    'bank_name': bankName,
    'slip_ref_id': slipRefId,
    'merchant_or_recipient': merchantOrRecipient,
    'foreign_currency': foreignCurrency,
    'foreign_amount': foreignAmount,
    'exchange_rate': exchangeRate,
    'raw_ocr_text': rawOcrText,
    'raw_qr_payload': rawQrPayload,
    'confidence': confidence,
    'is_possible_duplicate': isPossibleDuplicate ? 1 : 0,
    'status': status.name,
    'detected_at': detectedAt.millisecondsSinceEpoch,
  };

  factory PendingSlipModel.fromMap(Map<String, dynamic> map) => PendingSlipModel(
    id: map['id'] as String,
    mediaAssetId: map['media_asset_id'] as String?,
    imagePath: map['image_path'] as String,
    amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    suggestedType: TransactionType.fromString(
      map['suggested_type'] as String? ?? 'expense',
    ),
    suggestedCategoryId:
        map['suggested_category_id'] as String? ?? 'cat_other_exp',
    suggestedAccountId: map['suggested_account_id'] as String? ?? 'acc_kbank',
    suggestedToAccountId: map['suggested_to_account_id'] as String?,
    classificationReason: map['classification_reason'] as String?,
    transactionDate: DateTime.fromMillisecondsSinceEpoch(
      map['transaction_date'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
    bankCode: map['bank_code'] as String?,
    bankName: map['bank_name'] as String?,
    slipRefId: map['slip_ref_id'] as String?,
    merchantOrRecipient: map['merchant_or_recipient'] as String?,
    foreignCurrency: map['foreign_currency'] as String?,
    foreignAmount: (map['foreign_amount'] as num?)?.toDouble(),
    exchangeRate: (map['exchange_rate'] as num?)?.toDouble(),
    rawOcrText: map['raw_ocr_text'] as String? ?? '',
    rawQrPayload: map['raw_qr_payload'] as String?,
    confidence: (map['confidence'] as num?)?.toDouble() ?? 0.0,
    isPossibleDuplicate: (map['is_possible_duplicate'] as int? ?? 0) == 1,
    status: SlipStatus.fromString(map['status'] as String? ?? 'pending'),
    detectedAt: DateTime.fromMillisecondsSinceEpoch(
      map['detected_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
  );
}
