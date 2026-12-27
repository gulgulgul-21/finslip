class BudgetModel {
  final String id;
  final String? categoryId; // null means overall monthly budget
  final double monthlyLimit;
  final int alertThresholdPercent; // e.g. 80%
  final bool isActive;

  const BudgetModel({
    required this.id,
    this.categoryId,
    required this.monthlyLimit,
    this.alertThresholdPercent = 80,
    this.isActive = true,
  });

  BudgetModel copyWith({
    String? id,
    String? categoryId,
    double? monthlyLimit,
    int? alertThresholdPercent,
    bool? isActive,
  }) {
    return BudgetModel(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      monthlyLimit: monthlyLimit ?? this.monthlyLimit,
      alertThresholdPercent:
          alertThresholdPercent ?? this.alertThresholdPercent,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'category_id': categoryId,
    'monthly_limit': monthlyLimit,
    'alert_threshold_percent': alertThresholdPercent,
    'is_active': isActive ? 1 : 0,
  };

  factory BudgetModel.fromMap(Map<String, dynamic> map) => BudgetModel(
    id: map['id'] as String,
    categoryId: map['category_id'] as String?,
    monthlyLimit: (map['monthly_limit'] as num?)?.toDouble() ?? 0.0,
    alertThresholdPercent: map['alert_threshold_percent'] as int? ?? 80,
    isActive: (map['is_active'] as int? ?? 1) == 1,
  );
}
