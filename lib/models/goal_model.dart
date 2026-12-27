class GoalModel {
  final String id;
  final String name;
  final double targetAmount;
  final double currentAmount;
  final DateTime? targetDate;
  final String iconKey;
  final int colorValue;
  final String note;

  const GoalModel({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.currentAmount = 0,
    this.targetDate,
    this.iconKey = 'savings',
    this.colorValue = 0xFF10B981,
    this.note = '',
  });

  double get progress =>
      targetAmount <= 0 ? 0.0 : (currentAmount / targetAmount).clamp(0.0, 1.0);

  bool get isCompleted => targetAmount > 0 && currentAmount >= targetAmount;

  GoalModel copyWith({
    String? id,
    String? name,
    double? targetAmount,
    double? currentAmount,
    DateTime? targetDate,
    String? iconKey,
    int? colorValue,
    String? note,
  }) {
    return GoalModel(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      targetDate: targetDate ?? this.targetDate,
      iconKey: iconKey ?? this.iconKey,
      colorValue: colorValue ?? this.colorValue,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'target_amount': targetAmount,
    'current_amount': currentAmount,
    'target_date': targetDate?.millisecondsSinceEpoch,
    'icon_key': iconKey,
    'color_value': colorValue,
    'note': note,
  };

  factory GoalModel.fromMap(Map<String, dynamic> map) => GoalModel(
    id: map['id'] as String,
    name: map['name'] as String,
    targetAmount: (map['target_amount'] as num?)?.toDouble() ?? 0.0,
    currentAmount: (map['current_amount'] as num?)?.toDouble() ?? 0.0,
    targetDate: map['target_date'] != null
        ? DateTime.fromMillisecondsSinceEpoch(map['target_date'] as int)
        : null,
    iconKey: map['icon_key'] as String? ?? 'savings',
    colorValue: map['color_value'] as int? ?? 0xFF10B981,
    note: map['note'] as String? ?? '',
  );
}
