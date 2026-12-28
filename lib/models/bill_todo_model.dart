class BillTodoModel {
  final String id;
  final String title;
  final double amount;
  final String categoryId;
  final bool isInstallment;
  final int totalInstallments;
  final int initialPaidInstallments;
  final int dueDay; // 1..28
  final bool isActive;
  final DateTime createdAt;

  const BillTodoModel({
    required this.id,
    required this.title,
    required this.amount,
    this.categoryId = 'cat_bills',
    this.isInstallment = false,
    this.totalInstallments = 0,
    this.initialPaidInstallments = 0,
    this.dueDay = 1,
    this.isActive = true,
    required this.createdAt,
  });

  double get totalInstallmentAmount =>
      isInstallment && totalInstallments > 0 ? amount * totalInstallments : amount;

  BillTodoModel copyWith({
    String? id,
    String? title,
    double? amount,
    String? categoryId,
    bool? isInstallment,
    int? totalInstallments,
    int? initialPaidInstallments,
    int? dueDay,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return BillTodoModel(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      isInstallment: isInstallment ?? this.isInstallment,
      totalInstallments: totalInstallments ?? this.totalInstallments,
      initialPaidInstallments:
          initialPaidInstallments ?? this.initialPaidInstallments,
      dueDay: dueDay ?? this.dueDay,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'amount': amount,
    'category_id': categoryId,
    'is_installment': isInstallment ? 1 : 0,
    'total_installments': totalInstallments,
    'initial_paid_installments': initialPaidInstallments,
    'due_day': dueDay,
    'is_active': isActive ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory BillTodoModel.fromMap(Map<String, dynamic> map) => BillTodoModel(
    id: map['id'] as String,
    title: map['title'] as String,
    amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    categoryId: map['category_id'] as String? ?? 'cat_bills',
    isInstallment: (map['is_installment'] as int? ?? 0) == 1,
    totalInstallments: map['total_installments'] as int? ?? 0,
    initialPaidInstallments: map['initial_paid_installments'] as int? ?? 0,
    dueDay: map['due_day'] as int? ?? 1,
    isActive: (map['is_active'] as int? ?? 1) == 1,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
    ),
  );
}

class BillTodoPaymentModel {
  final String id;
  final String todoId;
  final String cycleKey; // e.g. '2026-12'
  final String? linkedTransactionId;
  final bool createdTransaction; // true if checking off created the tx (not a bank slip)
  final double paidAmount;
  final DateTime paidAt;

  const BillTodoPaymentModel({
    required this.id,
    required this.todoId,
    required this.cycleKey,
    this.linkedTransactionId,
    this.createdTransaction = false,
    required this.paidAmount,
    required this.paidAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'todo_id': todoId,
    'cycle_key': cycleKey,
    'linked_transaction_id': linkedTransactionId,
    'created_transaction': createdTransaction ? 1 : 0,
    'paid_amount': paidAmount,
    'paid_at': paidAt.millisecondsSinceEpoch,
  };

  factory BillTodoPaymentModel.fromMap(Map<String, dynamic> map) =>
      BillTodoPaymentModel(
        id: map['id'] as String,
        todoId: map['todo_id'] as String,
        cycleKey: map['cycle_key'] as String,
        linkedTransactionId: map['linked_transaction_id'] as String?,
        createdTransaction: (map['created_transaction'] as int? ?? 0) == 1,
        paidAmount: (map['paid_amount'] as num?)?.toDouble() ?? 0.0,
        paidAt: DateTime.fromMillisecondsSinceEpoch(
          map['paid_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
}
