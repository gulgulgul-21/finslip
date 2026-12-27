import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../models/goal_model.dart';
import '../models/recurring_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';

class PlanningScreen extends StatelessWidget {
  const PlanningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.navPlanning),
          bottom: TabBar(
            tabs: [
              Tab(text: s.t('งบประมาณ', 'Budgets')),
              Tab(text: s.t('เป้าหมายออม', 'Goals')),
              Tab(text: s.t('รายการประจำ', 'Recurring')),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _BudgetsTab(),
            _GoalsTab(),
            _RecurringTab(),
          ],
        ),
      ),
    );
  }
}

class _BudgetsTab extends StatelessWidget {
  const _BudgetsTab();

  void _showAddBudget(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final limitCtrl = TextEditingController();
    String? selectedCategoryId;

    final expenseCats = provider.categories
        .where((c) => c.kind == CategoryKind.expense)
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('ตั้งงบประมาณรายเดือน', 'Set Monthly Budget'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String?>(
                initialValue: selectedCategoryId,
                decoration: InputDecoration(
                  labelText: s.t('ขอบเขตงบประมาณ', 'Scope'),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(s.t('งบรวมทั้งเดือน (ทุกหมวดหมู่)',
                        'Overall Monthly Budget')),
                  ),
                  ...expenseCats.map(
                    (c) => DropdownMenuItem<String?>(
                      value: c.id,
                      child: Text(c.displayName(provider.isThai)),
                    ),
                  ),
                ],
                onChanged: (v) => setModalState(() => selectedCategoryId = v),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: limitCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.t('วงเงินต่อเดือน (บาท)', 'Monthly Limit (THB)'),
                  prefixText: '฿ ',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final amt = double.tryParse(
                      limitCtrl.text.replaceAll(',', '').trim(),
                    );
                    if (amt == null || amt <= 0) return;
                    await provider.saveBudget(
                      BudgetModel(
                        id: const Uuid().v4(),
                        categoryId: selectedCategoryId,
                        monthlyLimit: amt,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(s.save),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      children: [
        OutlinedButton.icon(
          onPressed: () => _showAddBudget(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.add_rounded),
          label: Text(s.t('เพิ่มงบประมาณรายเดือน', 'Add Monthly Budget')),
        ),
        const SizedBox(height: 14),
        if (provider.budgets.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  s.t('ยังไม่ได้ตั้งงบประมาณเดือนนี้', 'No budgets configured yet'),
                  style: TextStyle(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ),
            ),
          )
        else
          ...provider.budgets.map((budget) {
            final cat = budget.categoryId != null
                ? provider.categoryMap[budget.categoryId!]
                : null;
            final spent =
                provider.spentForBudget(budget, provider.selectedMonth);
            final ratio = budget.monthlyLimit > 0
                ? (spent / budget.monthlyLimit)
                : 0.0;
            final remaining = budget.monthlyLimit - spent;
            final barColor = ratio >= 1.0
                ? AppColors.expense
                : (ratio >= 0.8 ? AppColors.warning : AppColors.primary);

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: barColor.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              cat != null
                                  ? AppIcons.fromKey(cat.iconKey)
                                  : Icons.pie_chart_rounded,
                              color: barColor,
                              size: 19,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cat != null
                                      ? cat.displayName(provider.isThai)
                                      : s.t('งบประมาณรวมทั้งเดือน',
                                          'Overall Monthly Budget'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                Text(
                                  remaining >= 0
                                      ? '${s.t('คงเหลือ', 'Left')}: ${AppStrings.formatBaht(remaining, hide: provider.hideBalances, compact: true)}'
                                      : '${s.t('เกินงบ', 'Over by')}: ${AppStrings.formatBaht(remaining.abs(), hide: provider.hideBalances, compact: true)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: remaining >= 0
                                        ? (isDark
                                            ? AppColors.darkTextSecondary
                                            : AppColors.lightTextSecondary)
                                        : AppColors.expense,
                                    fontWeight: remaining < 0
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${(ratio * 100).round()}%',
                            style: AppTheme.numericStyle.copyWith(
                              color: barColor,
                              fontSize: 15,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            onPressed: () => provider.deleteBudget(budget.id),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ratio.clamp(0.0, 1.0),
                          minHeight: 8,
                          color: barColor,
                          backgroundColor: barColor.withValues(alpha: 0.14),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppStrings.formatBaht(spent,
                                hide: provider.hideBalances, compact: true),
                            style: AppTheme.numericStyle.copyWith(fontSize: 12.5),
                          ),
                          Text(
                            AppStrings.formatBaht(budget.monthlyLimit,
                                hide: provider.hideBalances, compact: true),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _GoalsTab extends StatelessWidget {
  const _GoalsTab();

  void _showAddGoal(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final currentCtrl = TextEditingController(text: '0');
    String iconKey = 'emergency';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.t('สร้างเป้าหมายการออม', 'Create Savings Goal'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: AppIcons.goalKeys.map((k) {
                  final sel = k == iconKey;
                  return ChoiceChip(
                    selected: sel,
                    onSelected: (_) => setModalState(() => iconKey = k),
                    label: Icon(AppIcons.fromKey(k), size: 18),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: s.t('ชื่อเป้าหมาย (เช่น ทริปญี่ปุ่น)', 'Goal Name'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: targetCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.t('จำนวนเงินเป้าหมาย (บาท)', 'Target Amount'),
                  prefixText: '฿ ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: currentCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.t('เงินออมเริ่มต้น (บาท)', 'Starting Saved'),
                  prefixText: '฿ ',
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final target = double.tryParse(
                        targetCtrl.text.replaceAll(',', '').trim());
                    final current = double.tryParse(
                            currentCtrl.text.replaceAll(',', '').trim()) ??
                        0;
                    if (nameCtrl.text.trim().isEmpty ||
                        target == null ||
                        target <= 0) {
                      return;
                    }
                    await provider.saveGoal(
                      GoalModel(
                        id: const Uuid().v4(),
                        name: nameCtrl.text.trim(),
                        targetAmount: target,
                        currentAmount: current,
                        iconKey: iconKey,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: Text(s.save),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDepositDialog(BuildContext context, GoalModel goal) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final ctrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('เติมเงินออม: ${goal.name}', 'Add Savings: ${goal.name}')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: '฿ ', hintText: '1,000'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () async {
              final amt = double.tryParse(ctrl.text.replaceAll(',', '').trim());
              if (amt != null && amt > 0) {
                await provider.contributeToGoal(goal, amt);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.add),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      children: [
        OutlinedButton.icon(
          onPressed: () => _showAddGoal(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.flag_outlined),
          label: Text(s.t('เพิ่มเป้าหมายการออม', 'New Savings Goal')),
        ),
        const SizedBox(height: 14),
        if (provider.goals.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  s.t('ยังไม่มีเป้าหมายการออม', 'No savings goals yet'),
                  style: TextStyle(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ),
            ),
          )
        else
          ...provider.goals.map((goal) {
            final color = Color(goal.colorValue);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              AppIcons.fromKey(goal.iconKey),
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  goal.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${(goal.progress * 100).toStringAsFixed(0)}% ${s.t('สำเร็จแล้ว', 'completed')}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: color,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonal(
                            onPressed: () => _showDepositDialog(context, goal),
                            child: Text(s.t('+ เติมเงิน', '+ Top up')),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            onPressed: () => provider.deleteGoal(goal.id),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: goal.progress,
                          minHeight: 8,
                          color: color,
                          backgroundColor: color.withValues(alpha: 0.14),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            AppStrings.formatBaht(
                              goal.currentAmount,
                              hide: provider.hideBalances,
                              compact: true,
                            ),
                            style: AppTheme.numericStyle,
                          ),
                          Text(
                            AppStrings.formatBaht(
                              goal.targetAmount,
                              hide: provider.hideBalances,
                              compact: true,
                            ),
                            style: TextStyle(
                              color: isDark
                                  ? AppColors.darkTextSecondary
                                  : AppColors.lightTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _RecurringTab extends StatelessWidget {
  const _RecurringTab();

  void _showAddRecurring(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    var type = TransactionType.expense;
    var freq = RecurringFrequency.monthly;
    var catId = 'cat_bills';
    var accId =
        provider.accounts.isNotEmpty ? provider.accounts.first.id : 'acc_kbank';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cats = provider.categories
              .where(
                (c) =>
                    c.kind ==
                    (type == TransactionType.income
                        ? CategoryKind.income
                        : CategoryKind.expense),
              )
              .toList();
          if (!cats.any((c) => c.id == catId) && cats.isNotEmpty) {
            catId = cats.first.id;
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              8,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('เพิ่มรายการประจำอัตโนมัติ', 'Add Recurring Rule'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<TransactionType>(
                    segments: [
                      ButtonSegment(
                          value: TransactionType.expense,
                          label: Text(s.expense)),
                      ButtonSegment(
                          value: TransactionType.income, label: Text(s.income)),
                    ],
                    selected: {type},
                    onSelectionChanged: (set) =>
                        setModalState(() => type = set.first),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText:
                          s.t('ชื่อรายการ (เช่น Netflix, เงินเดือน)', 'Title'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.t('จำนวนเงิน (บาท)', 'Amount'),
                      prefixText: '฿ ',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<RecurringFrequency>(
                    initialValue: freq,
                    decoration: InputDecoration(
                      labelText: s.t('ความถี่', 'Frequency'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: RecurringFrequency.daily,
                        child: Text(s.t('ทุกวัน', 'Daily')),
                      ),
                      DropdownMenuItem(
                        value: RecurringFrequency.weekly,
                        child: Text(s.t('ทุกสัปดาห์', 'Weekly')),
                      ),
                      DropdownMenuItem(
                        value: RecurringFrequency.monthly,
                        child: Text(s.t('ทุกเดือน', 'Monthly')),
                      ),
                      DropdownMenuItem(
                        value: RecurringFrequency.yearly,
                        child: Text(s.t('ทุกปี', 'Yearly')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => freq = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: catId,
                    decoration: InputDecoration(
                      labelText: s.t('หมวดหมู่', 'Category'),
                    ),
                    items: cats
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.displayName(provider.isThai)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => catId = v);
                    },
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        final amt = double.tryParse(
                            amountCtrl.text.replaceAll(',', '').trim());
                        if (titleCtrl.text.trim().isEmpty ||
                            amt == null ||
                            amt <= 0) {
                          return;
                        }
                        final now = DateTime.now();
                        await provider.saveRecurring(
                          RecurringModel(
                            id: const Uuid().v4(),
                            title: titleCtrl.text.trim(),
                            type: type,
                            amount: amt,
                            categoryId: catId,
                            accountId: accId,
                            frequency: freq,
                            nextDueDate: now.add(const Duration(days: 30)),
                          ),
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(s.save),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      children: [
        OutlinedButton.icon(
          onPressed: () => _showAddRecurring(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.repeat_rounded),
          label: Text(s.t('เพิ่มรายการประจำ / สมาชิก', 'Add Recurring Bill')),
        ),
        const SizedBox(height: 14),
        if (provider.recurrings.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  s.t('ยังไม่มีรายการประจำ', 'No recurring schedules yet'),
                  style: TextStyle(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ),
            ),
          )
        else
          ...provider.recurrings.map((rec) {
            final cat = provider.categoryMap[rec.categoryId];
            final color = rec.type == TransactionType.income
                ? AppColors.income
                : AppColors.expense;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      AppIcons.fromKey(cat?.iconKey ?? 'subscription'),
                      color: color,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    rec.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${rec.frequency.name.toUpperCase()} • ${s.t('รอบถัดไป', 'Next')}: ${s.formatDate(rec.nextDueDate)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppStrings.formatBaht(
                          rec.amount,
                          hide: provider.hideBalances,
                          compact: true,
                        ),
                        style: AppTheme.numericStyle.copyWith(color: color),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        onPressed: () => provider.deleteRecurring(rec.id),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
