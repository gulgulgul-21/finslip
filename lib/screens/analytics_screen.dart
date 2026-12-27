import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _touchedPieIndex = -1;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final month = provider.selectedMonth;
    final prevMonth = DateTime(month.year, month.month - 1);

    final income = provider.incomeForMonth(month);
    final expense = provider.expenseForMonth(month);
    final prevExpense = provider.expenseForMonth(prevMonth);
    final savingsRate =
        income > 0 ? (((income - expense) / income) * 100).clamp(-999, 100) : 0.0;

    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final now = DateTime.now();
    final elapsedDays = (month.year == now.year && month.month == now.month)
        ? now.day.clamp(1, daysInMonth)
        : daysInMonth;
    final dailyAverage = expense / elapsedDays;

    // Category spending sorted descending
    final byCat = provider.expenseByCategoryForMonth(month).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // 6-month Income vs Expense data
    final sixMonths = List.generate(
      6,
      (i) => DateTime(month.year, month.month - (5 - i)),
    );
    double maxBarVal = 1000;
    for (final m in sixMonths) {
      final inc = provider.incomeForMonth(m);
      final exp = provider.expenseForMonth(m);
      if (inc > maxBarVal) maxBarVal = inc;
      if (exp > maxBarVal) maxBarVal = exp;
    }

    // Daily spending spots for selected month
    final dailyTotals = List<double>.filled(daysInMonth, 0.0);
    for (final tx in provider.transactionsForMonth(month)) {
      if (tx.type == TransactionType.expense) {
        final dIdx = (tx.dateTime.day - 1).clamp(0, daysInMonth - 1);
        dailyTotals[dIdx] += tx.amount;
      }
    }

    // Top Merchants
    final merchantTotals = <String, double>{};
    for (final tx in provider.transactionsForMonth(month)) {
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

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('วิเคราะห์การเงิน', 'Financial Analytics')),
        actions: [
          IconButton(
            onPressed: () => provider.changeMonth(-1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Center(
            child: Text(
              s.formatShortMonth(month),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            onPressed: () => provider.changeMonth(1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 110),
        children: [
          // Top KPI Row
          Row(
            children: [
              Expanded(
                child: _KpiCard(
                  label: s.t('อัตราการออม', 'Savings Rate'),
                  value: '${savingsRate.toStringAsFixed(1)}%',
                  accent: savingsRate >= 20
                      ? AppColors.income
                      : (savingsRate >= 0
                          ? AppColors.warning
                          : AppColors.expense),
                  subtitle: s.t(
                    income > 0 ? 'เทียบกับรายรับเดือนนี้' : 'ยังไม่มีรายรับ',
                    income > 0 ? 'Of monthly income' : 'No income yet',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _KpiCard(
                  label: s.t('เฉลี่ยจ่าย/วัน', 'Daily Avg Spend'),
                  value: AppStrings.formatBaht(
                    dailyAverage,
                    hide: provider.hideBalances,
                    compact: true,
                  ),
                  accent: AppColors.indigo,
                  subtitle: expenseChangePct != null
                      ? '${expenseChangePct >= 0 ? '+' : ''}${expenseChangePct.toStringAsFixed(0)}% ${s.t('จากเดือนก่อน', 'vs last mo')}'
                      : s.t('เดือนนี้', 'This month'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Category Donut Chart Card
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
                          s.noTransactionsYet,
                          style: TextStyle(
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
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
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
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
                                    borderRadius: BorderRadius.circular(8),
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
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.lightTextSecondary,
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
                          _LegendDot(color: AppColors.income, label: s.income),
                          const SizedBox(width: 10),
                          _LegendDot(
                              color: AppColors.expense, label: s.expense),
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
                                      color: isDark
                                          ? AppColors.darkTextSecondary
                                          : AppColors.lightTextSecondary,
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
                                color: AppColors.income,
                                width: 10,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(5),
                                ),
                              ),
                              BarChartRodData(
                                toY: provider.expenseForMonth(m),
                                color: AppColors.expense,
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

          // Daily Spend Curve
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('กราฟรายจ่ายรายวัน', 'Daily Spending Pulse'),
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
                              interval: 7,
                              getTitlesWidget: (v, _) => Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  '${v.toInt() + 1}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.lightTextSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: List.generate(
                              dailyTotals.length,
                              (i) => FlSpot(i.toDouble(), dailyTotals[i]),
                            ),
                            isCurved: true,
                            preventCurveOverShooting: true,
                            color: AppColors.indigo,
                            barWidth: 2.5,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.indigo.withValues(alpha: 0.3),
                                  AppColors.indigo.withValues(alpha: 0.0),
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
              style: AppTheme.numericStyle.copyWith(
                fontSize: 22,
                color: accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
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
