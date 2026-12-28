import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../data/seed_data.dart';
import '../l10n/app_strings.dart';
import '../models/bill_todo_model.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

class BillTodoTab extends StatelessWidget {
  const BillTodoTab({super.key});

  void _showAddOrEditTodo(BuildContext context, {BillTodoModel? existing}) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final amountCtrl = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(2) : '',
    );
    final totalInstCtrl = TextEditingController(
      text: existing != null && existing.totalInstallments > 0
          ? '${existing.totalInstallments}'
          : '6',
    );
    final paidBeforeCtrl = TextEditingController(
      text: existing != null ? '${existing.initialPaidInstallments}' : '0',
    );

    bool isInstallment = existing?.isInstallment ?? false;
    String categoryId = existing?.categoryId ?? 'cat_bills';

    final expenseCats = provider.categories
        .where((c) => c.kind == CategoryKind.expense)
        .toList();
    if (!expenseCats.any((c) => c.id == categoryId) && expenseCats.isNotEmpty) {
      categoryId = expenseCats.first.id;
    }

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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  existing == null
                      ? s.t('เพิ่มรายจ่ายประจำ', 'New Monthly Bill')
                      : s.t('แก้ไขรายจ่ายประจำ', 'Edit Bill'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  autofocus: existing == null,
                  decoration: InputDecoration(
                    labelText: s.t('ชื่อรายการ (เช่น ค่าเน็ต, ผ่อนมือถือ)', 'Title'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('ยอดต่อเดือน (บาท)', 'Monthly Amount'),
                    prefixText: '฿ ',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: categoryId,
                  decoration: InputDecoration(
                    labelText: s.t('หมวดหมู่', 'Category'),
                  ),
                  items: expenseCats
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(c.displayName(provider.isThai)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => categoryId = v);
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.t('ผ่อนชำระเป็นงวด', 'Installment Plan'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  value: isInstallment,
                  onChanged: (v) => setModalState(() => isInstallment = v),
                ),
                if (isInstallment) ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: totalInstCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('จำนวนงวดทั้งหมด', 'Total Months'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: paidBeforeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: s.t('จ่ายไปแล้ว (งวด)', 'Paid Before'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (existing != null) ...[
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: AppColors.expense),
                        onPressed: () async {
                          await provider.deleteBillTodo(existing.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final title = titleCtrl.text.trim();
                          final amt = double.tryParse(
                            amountCtrl.text.replaceAll(',', '').trim(),
                          );
                          if (title.isEmpty || amt == null || amt <= 0) return;

                          final totalInst = isInstallment
                              ? (int.tryParse(totalInstCtrl.text.trim()) ?? 0)
                                  .clamp(1, 120)
                              : 0;
                          final paidBefore = isInstallment
                              ? (int.tryParse(paidBeforeCtrl.text.trim()) ?? 0)
                                  .clamp(0, totalInst)
                              : 0;

                          final todo = BillTodoModel(
                            id: existing?.id ?? const Uuid().v4(),
                            title: title,
                            amount: amt,
                            categoryId: categoryId,
                            isInstallment: isInstallment,
                            totalInstallments: totalInst,
                            initialPaidInstallments: paidBefore,
                            dueDay: existing?.dueDay ?? 1,
                            isActive: true,
                            createdAt: existing?.createdAt ?? DateTime.now(),
                          );
                          await provider.saveBillTodo(todo);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text(s.save),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _handleCheckTap(
    BuildContext context,
    AppProvider provider,
    BillTodoModel todo,
    bool isPaid,
  ) {
    final month = provider.selectedMonth;
    if (isPaid) {
      provider.unmarkBillTodoPaid(todo, month);
      return;
    }

    final s = provider.strings;
    final matchingSlips = provider.findMatchingSlipsForTodo(todo, month);

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      todo.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    AppStrings.formatBaht(todo.amount, compact: true),
                    style: AppTheme.numericStyle.copyWith(fontSize: 17),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (matchingSlips.isNotEmpty) ...[
                Text(
                  s.t('ผูกกับสลิปที่มีอยู่ (ไม่หักยอดซ้ำ)',
                      'Link existing slip (no double count)'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.income,
                  ),
                ),
                const SizedBox(height: 6),
                ...matchingSlips.take(3).map((tx) {
                  final shortBank =
                      SeedData.bankByCode(tx.bankCode)?.shortName ??
                          tx.bankName ??
                          '';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.link_rounded,
                        color: AppColors.income,
                      ),
                      title: Text(
                        [
                          if (shortBank.isNotEmpty) shortBank,
                          s.formatDate(tx.dateTime),
                          s.formatTime(tx.dateTime),
                        ].join(' · '),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      trailing: Text(
                        AppStrings.formatBaht(tx.amount, compact: true),
                        style: AppTheme.numericStyle,
                      ),
                      onTap: () async {
                        await provider.markBillTodoPaid(
                          todo: todo,
                          month: month,
                          linkedTransaction: tx,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                    ),
                  );
                }),
                const SizedBox(height: 6),
              ],
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: Text(
                  s.t('ติ๊กจ่ายแล้ว (ไม่หักยอดซ้ำ)', 'Mark paid only'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  await provider.markBillTodoPaid(
                    todo: todo,
                    month: month,
                    createTransaction: false,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: const Icon(Icons.add_card_rounded),
                title: Text(
                  s.t('ติ๊กจ่ายแล้ว + บันทึกรายจ่ายใหม่',
                      'Mark paid + log expense'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                onTap: () async {
                  await provider.markBillTodoPaid(
                    todo: todo,
                    month: month,
                    createTransaction: true,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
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
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final month = provider.selectedMonth;

    final activeTodos = provider.activeBillTodosForMonth(month);
    int paidCount = 0;
    double totalDue = 0;
    double totalPaid = 0;

    for (final todo in activeTodos) {
      totalDue += todo.amount;
      final payment = provider.paymentForTodoInCycle(todo.id, month);
      if (payment != null) {
        paidCount++;
        totalPaid += todo.amount;
      }
    }
    final remaining = (totalDue - totalPaid).clamp(0.0, double.infinity);
    final progress = totalDue > 0 ? (totalPaid / totalDue).clamp(0.0, 1.0) : 0.0;

    // Warm peach hero card matching reference Image 3
    final cardBg = isDark ? const Color(0xFF2B211C) : const Color(0xFFFADBC2);
    final cardText = isDark ? const Color(0xFFFDE6D2) : const Color(0xFF5A2510);
    final cardSub = isDark ? const Color(0xFFD6A88A) : const Color(0xFF8C4C2D);
    final pillBg = isDark ? const Color(0xFF3E2F28) : Colors.white.withValues(alpha: 0.78);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      children: [
        // Warm Peach Summary Card (like reference image 3)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      'TO-DO · ${provider.formatCycleLabel(month)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: cardSub,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      s.t('จ่ายแล้ว $paidCount/${activeTodos.length}',
                          'Paid $paidCount/${activeTodos.length}'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: cardText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                AppStrings.formatBaht(
                  totalDue,
                  hide: provider.hideBalances,
                  compact: true,
                ),
                style: AppTheme.numericStyle.copyWith(
                  fontSize: 32,
                  color: cardText,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  color: isDark ? const Color(0xFFFB923C) : const Color(0xFF8C3B1A),
                  backgroundColor: Colors.white.withValues(alpha: isDark ? 0.14 : 0.65),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.t('จ่ายแล้วเดือนนี้', 'Paid'),
                          style: TextStyle(fontSize: 11.5, color: cardSub),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.formatBaht(
                            totalPaid,
                            hide: provider.hideBalances,
                            compact: true,
                          ),
                          style: AppTheme.numericStyle.copyWith(
                            fontSize: 16,
                            color: cardText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.t('คงเหลือที่ต้องจ่าย', 'Remaining'),
                          style: TextStyle(fontSize: 11.5, color: cardSub),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppStrings.formatBaht(
                            remaining,
                            hide: provider.hideBalances,
                            compact: true,
                          ),
                          style: AppTheme.numericStyle.copyWith(
                            fontSize: 16,
                            color: cardText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),

        // Header Row + Slip Sync + Add Button
        Row(
          children: [
            Expanded(
              child: Text(
                s.t('รายการที่ต้องจ่ายเดือนนี้', 'Due This Month'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: s.t('ซิงค์กับสลิป', 'Sync with Slips'),
              onPressed: () async {
                final synced =
                    await provider.autoSyncBillTodosWithSlips(month);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      synced > 0
                          ? s.t('ผูกกับสลิปอัตโนมัติ $synced รายการ',
                              'Linked $synced slip(s)')
                          : s.t('ไม่พบสลิปที่ตรงยอดเพิ่ม',
                              'No new matching slips'),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.sync_rounded, size: 20),
            ),
            FilledButton.icon(
              onPressed: () => _showAddOrEditTodo(context),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(
                s.t('เพิ่มรายการ', 'Add'),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        if (activeTodos.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text(
                  s.t('ยังไม่มีรายจ่ายประจำ', 'No monthly bills yet'),
                  style: TextStyle(color: secondaryText),
                ),
              ),
            ),
          )
        else
          ...activeTodos.map((todo) {
            final payment = provider.paymentForTodoInCycle(todo.id, month);
            final isPaid = payment != null;
            final matchingSlips = isPaid
                ? const <TransactionModel>[]
                : provider.findMatchingSlipsForTodo(todo, month);

            final paidInst = provider.paidInstallmentsCount(todo);
            final remainingInstCount = todo.isInstallment
                ? (todo.totalInstallments - paidInst)
                    .clamp(0, todo.totalInstallments)
                : 0;
            final remainingInstAmount = remainingInstCount * todo.amount;
            final instRatio = todo.isInstallment && todo.totalInstallments > 0
                ? (paidInst / todo.totalInstallments).clamp(0.0, 1.0)
                : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _showAddOrEditTodo(context, existing: todo),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Circular Check Toggle
                        GestureDetector(
                          onTap: () =>
                              _handleCheckTap(context, provider, todo, isPaid),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isPaid
                                  ? AppColors.income
                                  : Colors.transparent,
                              border: Border.all(
                                color: isPaid
                                    ? AppColors.income
                                    : secondaryText.withValues(alpha: 0.6),
                                width: 2,
                              ),
                            ),
                            child: isPaid
                                ? const Icon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                todo.title,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  decoration: isPaid
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: isPaid ? secondaryText : null,
                                ),
                              ),
                              if (todo.isInstallment &&
                                  todo.totalInstallments > 0) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF3B82F6)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        s.t(
                                          'ผ่อน $paidInst/${todo.totalInstallments} เดือน',
                                          '$paidInst/${todo.totalInstallments} mo',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF2563EB),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      s.t(
                                        'ยอดเต็ม ${AppStrings.formatBaht(todo.totalInstallmentAmount, hide: provider.hideBalances, compact: true)} · เหลือ ${AppStrings.formatBaht(remainingInstAmount, hide: provider.hideBalances, compact: true)}',
                                        'Total ${AppStrings.formatBaht(todo.totalInstallmentAmount, hide: provider.hideBalances, compact: true)} · Left ${AppStrings.formatBaht(remainingInstAmount, hide: provider.hideBalances, compact: true)}',
                                      ),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: secondaryText,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: instRatio,
                                    minHeight: 4,
                                    color: const Color(0xFF2563EB),
                                    backgroundColor: const Color(0xFF3B82F6)
                                        .withValues(alpha: 0.14),
                                  ),
                                ),
                              ],
                              if (isPaid &&
                                  payment.linkedTransactionId != null &&
                                  !payment.createdTransaction) ...[
                                const SizedBox(height: 5),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.link_rounded,
                                      size: 13,
                                      color: AppColors.income,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      s.t('ผูกสลิปแล้ว', 'Linked to slip'),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.income,
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (!isPaid && matchingSlips.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: () => provider.markBillTodoPaid(
                                    todo: todo,
                                    month: month,
                                    linkedTransaction: matchingSlips.first,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.income
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      s.t('พบสลิปตรงยอด · ผูกเลย',
                                          'Slip found · Link'),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.income,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              AppStrings.formatBaht(
                                todo.amount,
                                hide: provider.hideBalances,
                                compact: true,
                              ),
                              style: AppTheme.numericStyle.copyWith(
                                fontSize: 15.5,
                                color: isPaid ? secondaryText : null,
                              ),
                            ),
                            Text(
                              s.t('/เดือน', '/mo'),
                              style: TextStyle(
                                fontSize: 11,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}
