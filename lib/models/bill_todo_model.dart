enum BillFrequency {
  monthly,
  installment,
  annual;

  static BillFrequency fromString(String? raw, {bool isInstallment = false}) {
    if (raw == 'annual') return BillFrequency.annual;
    if (raw == 'installment' || isInstallment) return BillFrequency.installment;
    return BillFrequency.monthly;
  }
}

class BillTodoModel {
  final String id;
  final String title;
  final double amount;
  final String categoryId;
  final BillFrequency frequency;
  final bool isInstallment;
  final int totalInstallments;
  final int initialPaidInstallments;
  final int dueMonth; // 1..12 (used for annual bills)
  final int dueDay; // 1..28
  final bool logAsInvest; // true = log as Investment/Saving (e.g. saving life insurance)
  final bool isActive;
  final DateTime createdAt;

  const BillTodoModel({
    required this.id,
    required this.title,
    required this.amount,
    this.categoryId = 'cat_bills',
    BillFrequency? frequency,
    this.isInstallment = false,
    this.totalInstallments = 0,
    this.initialPaidInstallments = 0,
    this.dueMonth = 1,
    this.dueDay = 1,
    this.logAsInvest = false,
    this.isActive = true,
    required this.createdAt,
  }) : frequency = frequency ??
            (isInstallment ? BillFrequency.installment : BillFrequency.monthly);

  bool get isAnnual => frequency == BillFrequency.annual;

  bool get isInstallmentPlan =>
      frequency == BillFrequency.installment ||
      (isInstallment && frequency != BillFrequency.annual);

  /// Sinking fund monthly set-aside amount (`amount / 12` for annual bills).
  double get monthlyReserve => isAnnual ? amount / 12.0 : amount;

  double get totalInstallmentAmount =>
      isInstallmentPlan && totalInstallments > 0
          ? amount * totalInstallments
          : amount;

  /// Exact annual due date clamped to valid calendar days in `year`.
  DateTime annualDueDateForYear(int year) {
    final m = dueMonth.clamp(1, 12);
    final maxDay = DateTime(year, m + 1, 0).day;
    final d = dueDay.clamp(1, maxDay);
    return DateTime(year, m, d);
  }

  /// Returns the annual due date if it falls inside `[cycleStart, cycleEndExclusive)`.
  /// Checks both `cycleStart.year` and `cycleEndExclusive.year` so payday cycles
  /// spanning Dec–Jan match cleanly.
  DateTime? annualDueDateInCycle(
    DateTime cycleStart,
    DateTime cycleEndExclusive,
  ) {
    if (!isAnnual) return null;
    final candidateYears = <int>{cycleStart.year, cycleEndExclusive.year};
    for (final y in candidateYears) {
      final dt = annualDueDateForYear(y);
      if (!dt.isBefore(cycleStart) && dt.isBefore(cycleEndExclusive)) {
        return dt;
      }
    }
    return null;
  }

  /// Nearest upcoming annual due date relative to `referenceDate` (inclusive of today).
  DateTime nextAnnualDueDate(DateTime referenceDate) {
    final refDay =
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    final thisYear = annualDueDateForYear(refDay.year);
    if (!thisYear.isBefore(refDay)) return thisYear;
    return annualDueDateForYear(refDay.year + 1);
  }

  /// Whole months remaining until next annual due date (0..12).
  int monthsUntilDue(DateTime referenceDate) {
    final next = nextAnnualDueDate(referenceDate);
    final months =
        (next.year - referenceDate.year) * 12 + (next.month - referenceDate.month);
    return months.clamp(0, 12);
  }

  BillTodoModel copyWith({
    String? id,
    String? title,
    double? amount,
    String? categoryId,
    BillFrequency? frequency,
    bool? isInstallment,
    int? totalInstallments,
    int? initialPaidInstallments,
    int? dueMonth,
    int? dueDay,
    bool? logAsInvest,
    bool? isActive,
    DateTime? createdAt,
  }) {
    final nextFreq = frequency ?? this.frequency;
    return BillTodoModel(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      frequency: nextFreq,
      isInstallment: isInstallment ?? (nextFreq == BillFrequency.installment),
      totalInstallments: totalInstallments ?? this.totalInstallments,
      initialPaidInstallments:
          initialPaidInstallments ?? this.initialPaidInstallments,
      dueMonth: dueMonth ?? this.dueMonth,
      dueDay: dueDay ?? this.dueDay,
      logAsInvest: logAsInvest ?? this.logAsInvest,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'amount': amount,
    'category_id': categoryId,
    'frequency': frequency.name,
    'is_installment': isInstallmentPlan ? 1 : 0,
    'total_installments': totalInstallments,
    'initial_paid_installments': initialPaidInstallments,
    'due_month': dueMonth.clamp(1, 12),
    'due_day': dueDay.clamp(1, 28),
    'log_as_invest': logAsInvest ? 1 : 0,
    'is_active': isActive ? 1 : 0,
    'created_at': createdAt.millisecondsSinceEpoch,
  };

  factory BillTodoModel.fromMap(Map<String, dynamic> map) {
    final isInstFlag = (map['is_installment'] as int? ?? 0) == 1;
    final freq = BillFrequency.fromString(
      map['frequency'] as String?,
      isInstallment: isInstFlag,
    );
    return BillTodoModel(
      id: map['id'] as String,
      title: map['title'] as String,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      categoryId: map['category_id'] as String? ?? 'cat_bills',
      frequency: freq,
      isInstallment: freq == BillFrequency.installment,
      totalInstallments: map['total_installments'] as int? ?? 0,
      initialPaidInstallments: map['initial_paid_installments'] as int? ?? 0,
      dueMonth: (map['due_month'] as int? ?? 1).clamp(1, 12),
      dueDay: (map['due_day'] as int? ?? 1).clamp(1, 28),
      logAsInvest: (map['log_as_invest'] as int? ?? 0) == 1,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class BillTodoPaymentModel {
  final String id;
  final String todoId;
  final String cycleKey; // e.g. '2026-12' for monthly, 'annual-2027' for annual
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
