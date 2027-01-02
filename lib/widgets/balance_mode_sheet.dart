import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

/// Sleek Bento bottom sheet allowing the user to customize how Net Balance is
/// calculated across BOTH the Home Screen and every Android Home Screen Widget.
void showBalanceModeSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Consumer<AppProvider>(
      builder: (ctx, p, _) {
        final s = p.strings;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        final mint = BentoCardColors.mint(isDark);
        final secondaryText = isDark
            ? AppColors.darkTextSecondary
            : AppColors.lightTextSecondary;
        final borderColor =
            isDark ? AppColors.darkBorder : AppColors.lightBorder;
        final surfaceColor =
            isDark ? AppColors.darkSurface : AppColors.lightSurface;

        final isCycle = p.balanceScope == BalanceScope.cycle;
        final inc = isCycle ? p.incomeForMonth(p.selectedMonth) : p.totalIncomeAll;
        final exp = isCycle ? p.expenseForMonth(p.selectedMonth) : p.totalExpenseAll;
        final inv = isCycle ? p.investForMonth(p.selectedMonth) : p.totalInvested;
        final displayed = p.displayedBalanceForMonth(p.selectedMonth);

        final equationParts = <String>[
          AppStrings.formatBaht(inc, hide: p.hideBalances, showSign: true, compact: true),
          '− ${AppStrings.formatBaht(exp, hide: p.hideBalances, compact: true)}',
          if (p.deductInvestFromBalance && inv > 0)
            '− ${AppStrings.formatBaht(inv, hide: p.hideBalances, compact: true)}',
        ];

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.t('ปรับแต่งยอดคงเหลือ', 'Balance Formula'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        s.t('ซิงก์ Widget', 'Synced'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Live Preview Hero Mint Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: mint.bg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: mint.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.displayedBalanceLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: mint.subInk,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: mint.pillBg,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              isCycle
                                  ? p.formatCycleLabel(p.selectedMonth)
                                  : s.t('สะสมทุกเดือน', 'All-Time'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: mint.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppStrings.formatBaht(displayed, hide: p.hideBalances),
                        style: AppTheme.heroNumericStyle(
                          fontSize: 28,
                          color: displayed >= 0
                              ? mint.ink
                              : AppColors.expenseColor(isDark),
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        equationParts.join(' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.numericStyle.copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: mint.subInk,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Scope Selector: Payday Cycle vs All-Time
                Text(
                  s.t('ขอบเขตการคำนวณ', 'Calculation Period'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: secondaryText,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<BalanceScope>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: BalanceScope.cycle,
                        icon: const Icon(Icons.event_repeat_rounded, size: 16),
                        label: Text(s.t('รอบเงินเดือน', 'Payday Cycle')),
                      ),
                      ButtonSegment(
                        value: BalanceScope.allTime,
                        icon: const Icon(Icons.all_inclusive_rounded, size: 16),
                        label: Text(s.t('สะสมทั้งหมด', 'All-Time')),
                      ),
                    ],
                    selected: {p.balanceScope},
                    onSelectionChanged: (set) {
                      p.setBalanceDisplaySettings(scope: set.first);
                    },
                  ),
                ),

                const SizedBox(height: 12),

                // Toggle Card: Deduct Investments + Payday Start Day
                Material(
                  color: surfaceColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: borderColor),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        secondary:
                            const Icon(Icons.trending_up_rounded, size: 20),
                        title: Text(
                          s.t('หักยอดลงทุน/ออมออก', 'Deduct Investments'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          p.deductInvestFromBalance
                              ? s.t(
                                  'รับ − จ่าย − ลงทุน (เงินสดพร้อมใช้)',
                                  'Income − Expense − Invest (available cash)',
                                )
                              : s.t(
                                  'รับ − จ่าย (ไม่หักเงินที่โอนไปลงทุน)',
                                  'Income − Expense (keeps invested capital)',
                                ),
                          style: TextStyle(fontSize: 11.5, color: secondaryText),
                        ),
                        value: p.deductInvestFromBalance,
                        onChanged: (v) {
                          p.setBalanceDisplaySettings(deductInvest: v);
                        },
                      ),
                      if (isCycle) ...[
                        Divider(height: 1, color: borderColor),
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          leading: const Icon(
                            Icons.calendar_today_rounded,
                            size: 19,
                          ),
                          title: Text(
                            s.t('วันตัดรอบเงินเดือน', 'Payday Start Day'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          trailing: DropdownButton<int>(
                            value: p.cycleStartDay,
                            underline: const SizedBox.shrink(),
                            items: List.generate(
                              28,
                              (i) => DropdownMenuItem(
                                value: i + 1,
                                child: Text(
                                  s.t('วันที่ ${i + 1}', 'Day ${i + 1}'),
                                ),
                              ),
                            ),
                            onChanged: (v) {
                              if (v != null) p.setCycleStartDay(v);
                            },
                          ),
                        ),
                      ],
                    ],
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
