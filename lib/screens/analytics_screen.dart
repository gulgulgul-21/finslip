import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/budget_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';
import 'add_edit_transaction_screen.dart';
import 'folder_detail_screen.dart';
import 'settings_screen.dart';

enum _AnalyticsPeriod { week, month, quarter, year }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _touchedPieIndex = -1;
  _AnalyticsPeriod _period = _AnalyticsPeriod.month;
  int _periodOffset = 0; // 0 = current period, -1 = previous, etc.

  // Hero Sky Blue Rhythm Card state
  bool _rhythmMonthlyMode = false;
  int _selectedDailyIndex = DateTime.now().weekday - 1; // 0=Mon..6=Sun
  int _selectedMonthlyIndex = 5; // 0..5 (latest month)

  ({
    DateTime start,
    DateTime endExclusive,
    DateTime prevStart,
    DateTime prevEndExclusive,
    String label,
  }) _resolveRange(AppProvider provider) {
    final s = provider.strings;
    final now = DateTime.now();

    switch (_period) {
      case _AnalyticsPeriod.week:
        final today = DateTime(now.year, now.month, now.day);
        final startOfThisWeek =
            today.subtract(Duration(days: today.weekday - 1));
        final start = startOfThisWeek.add(Duration(days: _periodOffset * 7));
        final end = start.add(const Duration(days: 7));
        final prevStart = start.subtract(const Duration(days: 7));
        final lastDay = end.subtract(const Duration(days: 1));
        final label =
            '${start.day} ${s.formatShortMonth(start)} – ${lastDay.day} ${s.formatShortMonth(lastDay)}';
        return (
          start: start,
          endExclusive: end,
          prevStart: prevStart,
          prevEndExclusive: start,
          label: label,
        );

      case _AnalyticsPeriod.month:
        final anchor = provider.selectedMonth;
        final curr = provider.cycleRangeForMonth(anchor);
        final prev = provider.cycleRangeForMonth(
          DateTime(anchor.year, anchor.month - 1),
        );
        return (
          start: curr.start,
          endExclusive: curr.endExclusive,
          prevStart: prev.start,
          prevEndExclusive: prev.endExclusive,
          label: provider.formatCycleLabel(anchor),
        );

      case _AnalyticsPeriod.quarter:
        final currQIndex = ((now.month - 1) ~/ 3) + _periodOffset;
        final yearShift = currQIndex >= 0
            ? currQIndex ~/ 4
            : -(((-currQIndex) + 3) ~/ 4);
        final qInYear = ((currQIndex % 4) + 4) % 4;
        final qYear = now.year + yearShift;
        final startMonth = qInYear * 3 + 1;
        final start = DateTime(qYear, startMonth, 1);
        final end = DateTime(qYear, startMonth + 3, 1);
        final prevStart = DateTime(qYear, startMonth - 3, 1);
        final label =
            'Q${qInYear + 1} ${provider.isThai ? qYear + 543 : qYear}';
        return (
          start: start,
          endExclusive: end,
          prevStart: prevStart,
          prevEndExclusive: start,
          label: label,
        );

      case _AnalyticsPeriod.year:
        final y = now.year + _periodOffset;
        final start = DateTime(y, 1, 1);
        final end = DateTime(y + 1, 1, 1);
        final prevStart = DateTime(y - 1, 1, 1);
        final label = provider.isThai ? 'ปี ${y + 543}' : '$y';
        return (
          start: start,
          endExclusive: end,
          prevStart: prevStart,
          prevEndExclusive: start,
          label: label,
        );
    }
  }

  void _stepPeriod(AppProvider provider, int delta) {
    if (_period == _AnalyticsPeriod.month) {
      provider.changeMonth(delta);
    } else {
      setState(() => _periodOffset += delta);
    }
  }

  void _showQuickBudgetSheet(
    BuildContext context,
    AppProvider provider,
    BudgetModel? existing,
  ) {
    final s = provider.strings;
    final ctrl = TextEditingController(
      text: existing != null ? existing.monthlyLimit.toStringAsFixed(0) : '',
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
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
              s.t('ตั้งงบประมาณรายเดือน', 'Monthly Budget'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: AppTheme.numericStyle.copyWith(fontSize: 20),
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
                    ctrl.text.replaceAll(',', '').trim(),
                  );
                  if (amt == null || amt <= 0) return;
                  await provider.saveBudget(
                    BudgetModel(
                      id: existing?.id ?? const Uuid().v4(),
                      categoryId: null,
                      monthlyLimit: amt,
                      isActive: true,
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
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final incomeColor = AppColors.incomeColor(isDark);
    final expenseColor = AppColors.expenseColor(isDark);
    final sky = BentoCardColors.sky(isDark);

    final range = _resolveRange(provider);
    final periodTxs = provider.transactionsInRange(
      range.start,
      range.endExclusive,
    );

    final income = provider.incomeInRange(range.start, range.endExclusive);
    final expense = provider.expenseInRange(range.start, range.endExclusive);
    final prevExpense = provider.expenseInRange(
      range.prevStart,
      range.prevEndExclusive,
    );
    final savingsRate = income > 0
        ? (((income - expense) / income) * 100).clamp(-999, 100)
        : 0.0;

    final totalDays =
        range.endExclusive.difference(range.start).inDays.clamp(1, 366);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final elapsedDays =
        now.isAfter(range.start) && now.isBefore(range.endExclusive)
            ? (now.difference(range.start).inDays + 1).clamp(1, totalDays)
            : totalDays;
    final dailyAverage = expense / elapsedDays;

    // 7-day Rhythm data (current week Mon..Sun)
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final weekDays = List.generate(7, (i) => monday.add(Duration(days: i)));
    final weekAmounts = List<double>.filled(7, 0.0);
    final weekCounts = List<int>.filled(7, 0);
    for (final tx in provider.transactions) {
      if (tx.type != TransactionType.expense) continue;
      final txDay =
          DateTime(tx.dateTime.year, tx.dateTime.month, tx.dateTime.day);
      final diff = txDay.difference(monday).inDays;
      if (diff >= 0 && diff < 7) {
        weekAmounts[diff] += tx.amount;
        weekCounts[diff] += 1;
      }
    }

    // 6-month Rhythm & Cashflow data
    final month = provider.selectedMonth;
    final sixMonths = List.generate(
      6,
      (i) => DateTime(month.year, month.month - (5 - i)),
    );
    final sixMonthExpenses =
        sixMonths.map((m) => provider.expenseForMonth(m)).toList();
    final sixMonthCounts = sixMonths
        .map((m) => provider
            .transactionsForMonth(m)
            .where((t) => t.type == TransactionType.expense)
            .length)
        .toList();

    double maxBarVal = 1000;
    for (final m in sixMonths) {
      final inc = provider.incomeForMonth(m);
      final exp = provider.expenseForMonth(m);
      if (inc > maxBarVal) maxBarVal = inc;
      if (exp > maxBarVal) maxBarVal = exp;
    }

    // Overall Monthly Spending & Budget Card
    final overallBudget = provider.budgets
        .where((b) => b.categoryId == null && b.isActive)
        .firstOrNull;
    final currMonthExpense = provider.expenseForMonth(provider.selectedMonth);
    final currBudgetRatio =
        (overallBudget != null && overallBudget.monthlyLimit > 0)
            ? (currMonthExpense / overallBudget.monthlyLimit)
            : 0.0;
    final currBudgetLeft = overallBudget != null
        ? overallBudget.monthlyLimit - currMonthExpense
        : 0.0;

    // Category spending sorted descending
    final byCat = provider
        .expenseByCategoryInRange(range.start, range.endExclusive)
        .entries
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // #Tag spending sorted descending
    final byTag = provider
        .expenseByTagInRange(range.start, range.endExclusive)
        .entries
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Daily spending pulse across selected period (capped to 31 buckets)
    final bucketCount = totalDays <= 31 ? totalDays : 12;
    final bucketTotals = List<double>.filled(bucketCount, 0.0);
    for (final tx in periodTxs) {
      if (tx.type == TransactionType.expense) {
        final offsetDays = tx.dateTime.difference(range.start).inDays;
        final idx = totalDays <= 31
            ? offsetDays.clamp(0, bucketCount - 1)
            : ((offsetDays / totalDays) * bucketCount)
                .floor()
                .clamp(0, bucketCount - 1);
        bucketTotals[idx] += tx.amount;
      }
    }

    // Top Merchants
    final merchantTotals = <String, double>{};
    for (final tx in periodTxs) {
      if (tx.type == TransactionType.expense &&
          tx.merchantName != null &&
          tx.merchantName!.trim().isNotEmpty) {
        final key = tx.merchantName!.trim();
        merchantTotals[key] = (merchantTotals[key] ?? 0) + tx.amount;
      }
    }
    final topMerchants = merchantTotals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final expenseChangePct = prevExpense > 0
        ? ((expense - prevExpense) / prevExpense * 100)
        : null;

    // Active Rhythm Card values
    final selDailyIdx = _selectedDailyIndex.clamp(0, 6);
    final selMonthlyIdx = _selectedMonthlyIndex.clamp(0, 5);
    final rhythmValues = _rhythmMonthlyMode ? sixMonthExpenses : weekAmounts;
    final rhythmActiveIdx = _rhythmMonthlyMode ? selMonthlyIdx : selDailyIdx;
    final rhythmAmount = rhythmValues[rhythmActiveIdx];
    final rhythmCount = _rhythmMonthlyMode
        ? sixMonthCounts[selMonthlyIdx]
        : weekCounts[selDailyIdx];
    final rhythmMax = rhythmValues.fold<double>(
      1.0,
      (prev, val) => val > prev ? val : prev,
    );

    final rhythmSubtitle = _rhythmMonthlyMode
        ? provider.formatCycleLabel(sixMonths[selMonthlyIdx])
        : (weekDays[selDailyIdx] == today
            ? '${s.t('วันนี้', 'Today')} (${s.formatDate(weekDays[selDailyIdx])})'
            : s.formatDate(weekDays[selDailyIdx]));

    const thaiWeekdays = ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];
    const enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('วิเคราะห์การเงิน', 'Insights')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Material(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              shape: CircleBorder(
                side: BorderSide(
                  color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
                ),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
                child: const SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(Icons.tune_rounded, size: 19),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
        children: [
          // 2) HERO SKY BLUE CARD (border-radius 24px — "YOUR DAILY RHYTHM")
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: sky.bg,
              borderRadius: BorderRadius.circular(AppTheme.heroRadius),
              border: Border.all(color: sky.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _rhythmMonthlyMode
                                ? s.t('MONTHLY RHYTHM', 'MONTHLY RHYTHM')
                                : s.t('YOUR DAILY RHYTHM', 'YOUR DAILY RHYTHM'),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: sky.subInk,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            rhythmSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: sky.subInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Compact Daily / Monthly Pill Toggle
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: sky.pillBg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _RhythmToggleChip(
                            label: s.t('รายวัน', 'Daily'),
                            selected: !_rhythmMonthlyMode,
                            isDark: isDark,
                            sky: sky,
                            onTap: () =>
                                setState(() => _rhythmMonthlyMode = false),
                          ),
                          _RhythmToggleChip(
                            label: s.t('รายเดือน', 'Monthly'),
                            selected: _rhythmMonthlyMode,
                            isDark: isDark,
                            sky: sky,
                            onTap: () =>
                                setState(() => _rhythmMonthlyMode = true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  AppStrings.formatBaht(
                    rhythmAmount,
                    hide: provider.hideBalances,
                    compact: true,
                  ),
                  style: AppTheme.heroNumericStyle(
                    fontSize: 32,
                    color: sky.ink,
                    letterSpacing: -0.9,
                  ),
                ),
                Text(
                  s.t('$rhythmCount รายการ', '$rhythmCount items'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: sky.subInk,
                  ),
                ),
                const SizedBox(height: 18),

                // Interactive Pastel Capsule Bar Chart
                SizedBox(
                  height: 132,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(rhythmValues.length, (i) {
                      final val = rhythmValues[i];
                      final isSelected = i == rhythmActiveIdx;
                      final barHeight = val <= 0
                          ? 10.0
                          : (14.0 + (val / rhythmMax) * 68.0).clamp(14.0, 82.0);
                      final topLabel = _rhythmMonthlyMode
                          ? s.formatShortMonth(sixMonths[i])
                          : (provider.isThai ? thaiWeekdays[i] : enWeekdays[i]);
                      final bottomLabel = _rhythmMonthlyMode
                          ? '${provider.isThai ? (sixMonths[i].year + 543) % 100 : sixMonths[i].year % 100}'
                          : '${weekDays[i].day}';

                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() {
                              if (_rhythmMonthlyMode) {
                                _selectedMonthlyIndex = i;
                              } else {
                                _selectedDailyIndex = i;
                              }
                            });
                          },
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                width: _rhythmMonthlyMode ? 24 : 22,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  color: isSelected ? sky.accent : sky.track,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                topLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected ? sky.ink : sky.subInk,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? (isDark
                                          ? AppColors.skyInkDark
                                          : AppColors.inkLight)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  bottomLabel,
                                  style: AppTheme.numericStyle.copyWith(
                                    fontSize: 11,
                                    color: isSelected
                                        ? (isDark
                                            ? AppColors.darkBg
                                            : Colors.white)
                                        : sky.subInk,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // MONTHLY SPENDING & INLINE BUDGET BENTO CARD
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.heroRadius),
              side: BorderSide(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MONTHLY SPENDING · ${provider.formatCycleLabel(provider.selectedMonth)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: secondaryText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              AppStrings.formatBaht(
                                currMonthExpense,
                                hide: provider.hideBalances,
                                compact: true,
                              ),
                              style: AppTheme.heroNumericStyle(
                                fontSize: 28,
                                letterSpacing: -0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => _showQuickBudgetSheet(
                          context,
                          provider,
                          overallBudget,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkSurfaceElevated
                                : AppColors.lightSurfaceElevated,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                overallBudget != null
                                    ? '${s.t('งบ', 'Budget')} ${AppStrings.formatBaht(overallBudget.monthlyLimit, hide: provider.hideBalances, compact: true)}'
                                    : s.t('ตั้งงบเดือน', 'Set Budget'),
                                style: AppTheme.numericStyle.copyWith(
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.edit_outlined,
                                size: 13.5,
                                color: secondaryText,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (overallBudget != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: currBudgetRatio.clamp(0.0, 1.0),
                        minHeight: 7,
                        color: currBudgetRatio >= 1.0
                            ? expenseColor
                            : (currBudgetRatio >= 0.8
                                ? AppColors.warning
                                : incomeColor),
                        backgroundColor: isDark
                            ? AppColors.darkSurfaceElevated
                            : AppColors.lightSurfaceElevated,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      currBudgetLeft >= 0
                          ? s.t(
                              'เหลือในงบ ${AppStrings.formatBaht(currBudgetLeft, hide: provider.hideBalances, compact: true)}',
                              '${AppStrings.formatBaht(currBudgetLeft, hide: provider.hideBalances, compact: true)} left in your budget',
                            )
                          : s.t(
                              'เกินงบ ${AppStrings.formatBaht(currBudgetLeft.abs(), hide: provider.hideBalances, compact: true)}',
                              'Over budget by ${AppStrings.formatBaht(currBudgetLeft.abs(), hide: provider.hideBalances, compact: true)}',
                            ),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color:
                            currBudgetLeft >= 0 ? secondaryText : expenseColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 4) BENTO LAVENDER INVESTMENT & FX PORTFOLIO CARD (border-radius 24px)
          Builder(
            builder: (_) {
              final lavender = BentoCardColors.lavender(isDark);
              final totalInvested = provider.totalInvested;
              final monthInvested =
                  provider.investForMonth(provider.selectedMonth);
              final fxHoldings = provider.investFxHoldings;
              final assetHoldings = provider.investAssetHoldings;
              final investByCat = provider.investByCategoryAll().entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));

              return Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: lavender.bg,
                  borderRadius: BorderRadius.circular(AppTheme.heroRadius),
                  border: Border.all(color: lavender.border, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            s.t('พอร์ตลงทุน / ออมสะสม',
                                'INVESTMENT PORTFOLIO'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                              color: lavender.subInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const AddEditTransactionScreen(
                                  initialType: TransactionType.invest,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: lavender.pillBg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.add_rounded,
                                  size: 14,
                                  color: lavender.ink,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  s.t('ลงทุน', 'Invest'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: lavender.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          AppStrings.formatBaht(
                            totalInvested,
                            hide: provider.hideBalances,
                            compact: true,
                          ),
                          style: AppTheme.heroNumericStyle(
                            fontSize: 32,
                            color: lavender.ink,
                            letterSpacing: -0.9,
                          ),
                        ),
                        if (monthInvested > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: lavender.pillBg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              '${s.t('รอบนี้', 'Cycle')} +${AppStrings.formatBaht(monthInvested, hide: provider.hideBalances, compact: true)}',
                              style: AppTheme.numericStyle.copyWith(
                                fontSize: 11,
                                color: lavender.accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (fxHoldings.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      ...fxHoldings.map(
                        (fx) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: lavender.pillBg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: lavender.accent
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    fx.currency,
                                    style: AppTheme.numericStyle.copyWith(
                                      fontSize: 11,
                                      color: lavender.accent,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        AppStrings.formatForeignAmount(
                                          fx.currency,
                                          fx.foreignTotal,
                                          hide: provider.hideBalances,
                                        ),
                                        style: AppTheme.numericStyle.copyWith(
                                          fontSize: 15,
                                          color: lavender.ink,
                                        ),
                                      ),
                                      Text(
                                        '${s.t('ต้นทุนเฉลี่ย', 'Avg')} ฿${fx.avgRate.toStringAsFixed(2)}/${fx.currency}',
                                        style: AppTheme.numericStyle.copyWith(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: lavender.subInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  AppStrings.formatBaht(
                                    fx.thbTotal,
                                    hide: provider.hideBalances,
                                    compact: true,
                                  ),
                                  style: AppTheme.numericStyle.copyWith(
                                    fontSize: 13.5,
                                    color: lavender.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (assetHoldings.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: assetHoldings.take(6).map((a) {
                          final sub = a.foreignCurrency != null &&
                                  (a.foreignTotal ?? 0) > 0
                              ? AppStrings.formatForeignAmount(
                                  a.foreignCurrency!,
                                  a.foreignTotal!,
                                  hide: provider.hideBalances,
                                  compact: true,
                                )
                              : AppStrings.formatBaht(
                                  a.thbTotal,
                                  hide: provider.hideBalances,
                                  compact: true,
                                );
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: lavender.pillBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${a.symbol} · $sub',
                              style: AppTheme.numericStyle.copyWith(
                                fontSize: 11.5,
                                color: lavender.ink,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ] else if (investByCat.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: investByCat.take(4).map((e) {
                          final cat = provider.categoryMap[e.key];
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: lavender.pillBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${cat?.displayName(provider.isThai) ?? e.key} · ${AppStrings.formatBaht(e.value, hide: provider.hideBalances, compact: true)}',
                              style: AppTheme.numericStyle.copyWith(
                                fontSize: 11.5,
                                color: lavender.ink,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 20),

          // Expense Summary Folders ("โฟลเดอร์รวมยอด" — prominent like reference image 2)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.t('โฟลเดอร์รวมยอด', 'Summary Folders'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              FilledButton.icon(
                onPressed: () => showFolderEditorSheet(context),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(
                  s.t('สร้างโฟลเดอร์', 'New Folder'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (provider.folders.isEmpty)
            Card(
              child: InkWell(
                onTap: () => showFolderEditorSheet(context),
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.create_new_folder_outlined,
                        size: 20,
                        color: secondaryText,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        s.t('สร้างโฟลเดอร์ทริป / อีเวนต์',
                            'Create trip or event folder'),
                        style: TextStyle(
                          fontSize: 13.5,
                          color: secondaryText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            ...provider.folders.map((folder) {
              final items = provider.transactionsForFolder(folder.id);
              final total = provider.totalExpenseForFolder(folder.id);
              final color = Color(folder.colorValue);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              FolderDetailScreen(folderId: folder.id),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              AppIcons.fromKey(folder.iconKey),
                              color: color,
                              size: 21,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  folder.name,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  s.t('${items.length} รายการ',
                                      '${items.length} items'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                AppStrings.formatBaht(
                                  total,
                                  hide: provider.hideBalances,
                                  compact: true,
                                ),
                                style: AppTheme.numericStyle
                                    .copyWith(fontSize: 17),
                              ),
                              Text(
                                s.t('ยอดจ่ายรวม', 'Total'),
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

          const SizedBox(height: 18),

          // Multi-Period Switcher (Week / Month / Quarter / Year)
          SegmentedButton<_AnalyticsPeriod>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: _AnalyticsPeriod.week,
                label: Text(s.t('สัปดาห์', 'Week'),
                    style: const TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: _AnalyticsPeriod.month,
                label: Text(s.t('เดือน', 'Month'),
                    style: const TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: _AnalyticsPeriod.quarter,
                label: Text(s.t('ไตรมาส', 'Quarter'),
                    style: const TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: _AnalyticsPeriod.year,
                label: Text(s.t('ปี', 'Year'),
                    style: const TextStyle(fontSize: 12)),
              ),
            ],
            selected: {_period},
            onSelectionChanged: (set) {
              setState(() {
                _period = set.first;
                _periodOffset = 0;
                _touchedPieIndex = -1;
              });
            },
          ),

          const SizedBox(height: 6),

          // Period Navigation Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: () => _stepPeriod(provider, -1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Text(
                range.label,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                onPressed: () => _stepPeriod(provider, 1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),

          const SizedBox(height: 6),

          // Top KPI Row
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: s.t('อัตราออม', 'Savings'),
                  value: '${savingsRate.toStringAsFixed(1)}%',
                  accent: savingsRate >= 20
                      ? incomeColor
                      : (savingsRate >= 0 ? AppColors.warning : expenseColor),
                  subtitle: income > 0
                      ? AppStrings.formatBaht(
                          income - expense,
                          hide: provider.hideBalances,
                          showSign: true,
                          compact: true,
                        )
                      : '—',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  label: s.t('เฉลี่ย/วัน', 'Daily Avg'),
                  value: AppStrings.formatBaht(
                    dailyAverage,
                    hide: provider.hideBalances,
                    compact: true,
                  ),
                  accent: AppColors.transferColor(isDark),
                  subtitle: expenseChangePct != null
                      ? '${expenseChangePct >= 0 ? '+' : ''}${expenseChangePct.toStringAsFixed(0)}%'
                      : '—',
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Category Donut Chart Card ("The bigger picture")
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('สัดส่วนรายจ่ายตามหมวดหมู่', 'Spending by Category'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (byCat.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          s.t('ยังไม่มีรายจ่ายในช่วงเวลานี้',
                              'No expenses in this period'),
                          style: TextStyle(color: secondaryText),
                        ),
                      ),
                    )
                  else ...[
                    SizedBox(
                      height: 205,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          PieChart(
                            PieChartData(
                              sectionsSpace: 2.5,
                              centerSpaceRadius: 58,
                              pieTouchData: PieTouchData(
                                touchCallback: (event, response) {
                                  setState(() {
                                    if (!event.isInterestedForInteractions ||
                                        response == null ||
                                        response.touchedSection == null) {
                                      _touchedPieIndex = -1;
                                      return;
                                    }
                                    _touchedPieIndex = response
                                        .touchedSection!.touchedSectionIndex;
                                  });
                                },
                              ),
                              sections: List.generate(byCat.length, (i) {
                                final entry = byCat[i];
                                final cat = provider.categoryMap[entry.key];
                                final color = Color(
                                  cat?.colorValue ?? 0xFF6366F1,
                                );
                                final isTouched = i == _touchedPieIndex;
                                final pct = expense > 0
                                    ? (entry.value / expense * 100)
                                    : 0.0;
                                return PieChartSectionData(
                                  value: entry.value,
                                  color: color,
                                  radius: isTouched ? 44 : 36,
                                  title: pct >= 8 ? '${pct.round()}%' : '',
                                  titleStyle: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                );
                              }),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _touchedPieIndex >= 0 &&
                                        _touchedPieIndex < byCat.length
                                    ? (provider
                                            .categoryMap[
                                                byCat[_touchedPieIndex].key]
                                            ?.displayName(provider.isThai) ??
                                        '')
                                    : s.t('รวมรายจ่าย', 'Total Spend'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: secondaryText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                AppStrings.formatBaht(
                                  _touchedPieIndex >= 0 &&
                                          _touchedPieIndex < byCat.length
                                      ? byCat[_touchedPieIndex].value
                                      : expense,
                                  hide: provider.hideBalances,
                                  compact: true,
                                ),
                                style: AppTheme.numericStyle.copyWith(
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...byCat.map((entry) {
                      final cat = provider.categoryMap[entry.key];
                      final color = Color(cat?.colorValue ?? 0xFF6366F1);
                      final ratio = expense > 0 ? (entry.value / expense) : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Icon(
                                    AppIcons.fromKey(
                                        cat?.iconKey ?? 'other_expense'),
                                    size: 15,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    cat?.displayName(provider.isThai) ??
                                        entry.key,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(ratio * 100).toStringAsFixed(1)}%',
                                  style: AppTheme.numericStyle.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  AppStrings.formatBaht(
                                    entry.value,
                                    hide: provider.hideBalances,
                                    compact: true,
                                  ),
                                  style: AppTheme.numericStyle.copyWith(
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 5,
                                color: color,
                                backgroundColor: color.withValues(alpha: 0.14),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),

          // #Hashtag Spending Breakdown
          if (byTag.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('สรุปรายจ่ายตาม #แท็ก', 'Spending by #Tag'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...byTag.take(8).map((entry) {
                      final ratio = expense > 0
                          ? (entry.value / expense).clamp(0.0, 1.0)
                          : 0.0;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.darkSurfaceElevated
                                        : AppColors.lightSurfaceElevated,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '#${entry.key}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  AppStrings.formatBaht(
                                    entry.value,
                                    hide: provider.hideBalances,
                                    compact: true,
                                  ),
                                  style: AppTheme.numericStyle
                                      .copyWith(fontSize: 13.5),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: ratio,
                                minHeight: 4,
                                color: Theme.of(context).colorScheme.primary,
                                backgroundColor: isDark
                                    ? AppColors.darkSurfaceElevated
                                    : AppColors.lightSurfaceElevated,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // 6-Month Income vs Expense Grouped Bar Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.t('แนวโน้มรายรับ-รายจ่าย 6 เดือน',
                            '6-Month Cashflow'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        children: [
                          _LegendDot(color: incomeColor, label: s.income),
                          const SizedBox(width: 10),
                          _LegendDot(color: expenseColor, label: s.expense),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 190,
                    child: BarChart(
                      BarChartData(
                        maxY: maxBarVal * 1.15,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          horizontalInterval: maxBarVal / 3,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: (isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder)
                                .withValues(alpha: 0.6),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (val, _) {
                                final idx = val.toInt();
                                if (idx < 0 || idx >= sixMonths.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    s.formatShortMonth(sixMonths[idx]),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: secondaryText,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: List.generate(sixMonths.length, (i) {
                          final m = sixMonths[i];
                          return BarChartGroupData(
                            x: i,
                            barsSpace: 4,
                            barRods: [
                              BarChartRodData(
                                toY: provider.incomeForMonth(m),
                                color: incomeColor,
                                width: 10,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(5),
                                ),
                              ),
                              BarChartRodData(
                                toY: provider.expenseForMonth(m),
                                color: expenseColor,
                                width: 10,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(5),
                                ),
                              ),
                            ],
                          );
                        }),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Spending Pulse Curve
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('กราฟแนวโน้มรายจ่ายในช่วงนี้', 'Spending Pulse'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 140,
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: bucketCount > 12 ? 7 : 2,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '${v.toInt() + 1}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: secondaryText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: List.generate(
                              bucketTotals.length,
                              (i) => FlSpot(i.toDouble(), bucketTotals[i]),
                            ),
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: AppColors.transferColor(isDark),
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.transferColor(isDark)
                                      .withValues(alpha: 0.25),
                                  AppColors.transferColor(isDark)
                                      .withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (topMerchants.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.t('ร้านค้าที่ใช้จ่ายสูงสุด', 'Top Merchants'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...topMerchants.take(5).map(
                          (m) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                const Icon(Icons.storefront_rounded,
                                    size: 18, color: AppColors.gold),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    m.key,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  AppStrings.formatBaht(
                                    m.value,
                                    hide: provider.hideBalances,
                                    compact: true,
                                  ),
                                  style: AppTheme.numericStyle,
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RhythmToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final BentoCardColors sky;
  final VoidCallback onTap;

  const _RhythmToggleChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.sky,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? AppColors.skyInkDark : AppColors.inkLight)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: selected
                ? (isDark ? AppColors.darkBg : Colors.white)
                : sky.subInk,
          ),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final Color accent;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: AppTheme.heroNumericStyle(
                fontSize: 22,
                color: accent,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.numericStyle.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
