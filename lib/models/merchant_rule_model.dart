class MerchantRuleModel {
  final String id;
  final String keyword;
  final String categoryId;
  final String? preferredAccountId;
  final bool isBuiltIn;

  const MerchantRuleModel({
    required this.id,
    required this.keyword,
    required this.categoryId,
    this.preferredAccountId,
    this.isBuiltIn = false,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'keyword': keyword,
    'category_id': categoryId,
    'preferred_account_id': preferredAccountId,
    'is_built_in': isBuiltIn ? 1 : 0,
  };

  factory MerchantRuleModel.fromMap(Map<String, dynamic> map) =>
      MerchantRuleModel(
        id: map['id'] as String,
        keyword: map['keyword'] as String,
        categoryId: map['category_id'] as String,
        preferredAccountId: map['preferred_account_id'] as String?,
        isBuiltIn: (map['is_built_in'] as int? ?? 0) == 1,
      );
}
