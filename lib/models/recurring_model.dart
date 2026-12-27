import 'transaction_model.dart';

enum RecurringFrequency {
  daily,
  weekly,
  monthly,
  yearly;

  static RecurringFrequency fromString(String value) {
    return RecurringFrequency.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RecurringFrequency.monthly,
    );
  }
}

class RecurringModel {
  final String id;
  final String title;
  final TransactionType type;
  final double amount;
  final String categoryId;
  final String accountId;
  final RecurringFrequency frequency;
  final DateTime nextDueDate;
  final bool isActive;
  final bool autoPost;
  final String note;

  const RecurringModel({
    required this.id,
    required this.title,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.accountId,
    required this.frequency,
    required this.nextDueDate,
    this.isActive = true,
    this.autoPost = true,
    this.note = '',
  });

  DateTime calculateNextDate([DateTime? from]) {
    final base = from ?? nextDueDate;
    switch (frequency) {
      case RecurringFrequency.daily:
        return base.add(const Duration(days: 1));
      case RecurringFrequency.weekly:
        return base.add(const Duration(days: 7));
      case RecurringFrequency.monthly:
        final nextMonth = base.month == 12 ? 1 : base.month + 1;
        final nextYear = base.month == 12 ? base.year + 1 : base.year;
        final lastDayOfMonth = DateTime(nextYear, nextMonth + 1, 0).day;
        final clampedDay =
            base.day > lastDayOfMonth ? lastDayOfMonth : base.day;
        return DateTime(nextYear, nextMonth, clampedDay, base.hour, base.minute);
      case RecurringFrequency.yearly:
        return DateTime(base.year + 1, base.month, base.day, base.hour, base.minute);
    }
  }

  RecurringModel copyWith({
    String? id,
    String? title,
    TransactionType? type,
    double? amount,
    String? categoryId,
    String? accountId,
    RecurringFrequency? frequency,
    DateTime? nextDueDate,
    bool? isActive,
    bool? autoPost,
    String? note,
  }) {
    return RecurringModel(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      accountId: accountId ?? this.accountId,
      frequency: frequency ?? this.frequency,
      nextDueDate: nextDueDate ?? this.nextDueDate,
      isActive: isActive ?? this.isActive,
      autoPost: autoPost ?? this.autoPost,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'type': type.name,
    'amount': amount,
    'category_id': categoryId,
    'account_id': accountId,
    'frequency': frequency.name,
    'next_due_date': nextDueDate.millisecondsSinceEpoch,
    'is_active': isActive ? 1 : 0,
    'auto_post': autoPost ? 1 : 0,
    'note': note,
  };

  factory RecurringModel.fromMap(Map<String, dynamic> map) => RecurringModel(
    id: map['id'] as String,
    title: map['title'] as String,
    type: TransactionType.fromString(map['type'] as String? ?? 'expense'),
    amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    categoryId: map['category_id'] as String? ?? 'cat_bills',
    accountId: map['account_id'] as String? ?? 'acc_kbank',
    frequency: RecurringFrequency.fromString(
      map['frequency'] as String? ?? 'monthly',
    ),
    nextDueDate: DateTime.fromMillisecondsSinceEpoch(
      map['next_due_date'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
    isActive: (map['is_active'] as int? ?? 1) == 1,
    autoPost: (map['auto_post'] as int? ?? 1) == 1,
    note: map['note'] as String? ?? '',
  );
}
