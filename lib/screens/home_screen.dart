import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/budget_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/balance_mode_sheet.dart';
import '../widgets/slip_image_viewer.dart';
import '../widgets/transaction_tile.dart';
import 'add_edit_transaction_screen.dart';
import 'settings_screen.dart';
import 'slip_inbox_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onOpenTransactionsTab;
  final VoidCallback onOpenPlanningTab;
  final VoidCallback? onOpenAnalyticsTab;

  const HomeScreen({
    super.key,
    required this.onOpenTransactionsTab,
    required this.onOpenPlanningTab,
    this.onOpenAnalyticsTab,
  });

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
              s.t('งบประมาณรายเดือน', 'Monthly Budget'),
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final mint = BentoCardColors.mint(isDark);
    final incomeColor = AppColors.incomeColor(isDark);
    final expenseColor = AppColors.expenseColor(isDark);
    final investColor = AppColors.investColor(isDark);

    final monthIncome = provider.incomeForMonth(provider.selectedMonth);
    final monthExpense = provider.expenseForMonth(provider.selectedMonth);
    final monthInvest = provider.investForMonth(provider.selectedMonth);
    final totalInvested = provider.totalInvested;
    final topFx = provider.investFxHoldings.firstOrNull;
    final displayedBalance =
        provider.displayedBalanceForMonth(provider.selectedMonth);
    final monthTx = provider.transactionsForMonth(provider.selectedMonth);
    final recentTx = monthTx.take(7).toList();

    final overallBudget = provider.budgets
        .where((b) => b.categoryId == null && b.isActive)
        .firstOrNull;
    final budgetSpent = overallBudget != null
        ? provider.spentForBudget(overallBudget, provider.selectedMonth)
        : 0.0;
    final budgetRemaining =
        overallBudget != null ? overallBudget.monthlyLimit - budgetSpent : 0.0;
    final budgetRatio =
        (overallBudget != null && overallBudget.monthlyLimit > 0)
            ? (budgetSpent / overallBudget.monthlyLimit)
            : 0.0;

    return RefreshIndicator(
      onRefresh: () async {
        await provider.reloadAll();
        if (provider.autoScanOnOpen) {
          await provider.scanDeviceForSlips();
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 124),
        children: [
          // Clean Bento Header with Circular Action Pills
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Money Track',
                      style: AppTheme.heroNumericStyle(
                        fontSize: 22,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      provider.formatCycleLabel(provider.selectedMonth),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: secondaryText,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              _BentoCircleAction(
                icon: Icons.chevron_left_rounded,
                tooltip: s.t('รอบเดือนก่อนหน้า', 'Previous Period'),
                onTap: () => provider.changeMonth(-1),
              ),
              const SizedBox(width: 6),
              _BentoCircleAction(
                icon: Icons.chevron_right_rounded,
                tooltip: s.t('รอบเดือนถัดไป', 'Next Period'),
                onTap: () => provider.changeMonth(1),
              ),
              const SizedBox(width: 6),
              _BentoCircleAction(
                icon: provider.hideBalances
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                tooltip: s.t('ซ่อน/แสดงยอดเงิน', 'Toggle Privacy'),
                onTap: provider.toggleHideBalances,
              ),
              const SizedBox(width: 6),
              _BentoCircleAction(
                icon: Icons.tune_rounded,
                tooltip: s.navSettings,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 1) HERO MINT CARD (#c6ea9f / text #1b3b24, border-radius 24px)
          // Shows customizable Balance (synced with Widget), Income, Expense, Invested & Budget
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: mint.bg,
              borderRadius: BorderRadius.circular(AppTheme.heroRadius),
              border: Border.all(color: mint.border, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Active Balance Label + Tappable Formula Selector Pill
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      provider.displayedBalanceLabel,
                      style: TextStyle(
                        color: mint.subInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    InkWell(
                      onTap: () => showBalanceModeSheet(context),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: mint.pillBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              provider.balanceModeChipLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: mint.ink,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 15,
                              color: mint.subInk,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Hero Balance Amount (100% synced with Android Home Widgets)
                Text(
                  AppStrings.formatBaht(
                    displayedBalance,
                    hide: provider.hideBalances,
                  ),
                  style: AppTheme.heroNumericStyle(
                    fontSize: 36,
                    color: displayedBalance >= 0 ? mint.ink : expenseColor,
                    letterSpacing: -1.1,
                  ),
                ),

                const SizedBox(height: 16),

                // Income & Expense Frosted Bento Pills
                Row(
                  children: [
                    Expanded(
                      child: _MintStatPill(
                        label: s.t('รายรับรวม', 'Income'),
                        amount: AppStrings.formatBaht(
                          monthIncome,
                          hide: provider.hideBalances,
                          showSign: true,
                          compact: true,
                        ),
                        icon: Icons.south_west_rounded,
                        accentColor: incomeColor,
                        bgColor: mint.pillBg,
                        labelColor: mint.subInk,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MintStatPill(
                        label: s.t('รายจ่ายรวม', 'Expense'),
                        amount: AppStrings.formatBaht(
                          monthExpense > 0 ? -monthExpense : 0,
                          hide: provider.hideBalances,
                          showSign: monthExpense > 0,
                          compact: true,
                        ),
                        icon: Icons.north_east_rounded,
                        accentColor: expenseColor,
                        bgColor: mint.pillBg,
                        labelColor: mint.subInk,
                      ),
                    ),
                  ],
                ),

                // Compact Investment & FX Summary Pill (only when user has investments)
                if (totalInvested > 0 || monthInvest > 0) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: onOpenAnalyticsTab,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: mint.pillBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: investColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.trending_up_rounded,
                              size: 15,
                              color: investColor,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.t('พอร์ตลงทุน / ออมสะสม',
                                      'Investment Portfolio'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: mint.subInk,
                                  ),
                                ),
                                if (topFx != null)
                                  Text(
                                    '${AppStrings.formatForeignAmount(topFx.currency, topFx.foreignTotal, hide: provider.hideBalances, compact: true)} ${topFx.currency} · ${s.t('เฉลี่ย', 'avg')} ฿${topFx.avgRate.toStringAsFixed(2)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.numericStyle.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: investColor,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            AppStrings.formatBaht(
                              totalInvested,
                              hide: provider.hideBalances,
                              compact: true,
                            ),
                            style: AppTheme.numericStyle.copyWith(
                              fontSize: 14.5,
                              color: investColor,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: mint.subInk,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 12),

                // Integrated Budget Remaining Strip inside Hero Mint Card
                InkWell(
                  onTap: () => _showQuickBudgetSheet(
                    context,
                    provider,
                    overallBudget,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: mint.pillBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: overallBudget == null
                        ? Row(
                            children: [
                              Icon(
                                Icons.pie_chart_outline_rounded,
                                size: 17,
                                color: mint.ink,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  s.t('งบประมาณคงเหลือ', 'Budget Remaining'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: mint.ink,
                                  ),
                                ),
                              ),
                              Text(
                                s.t('ตั้งงบ', 'Set'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: mint.subInk,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 16,
                                color: mint.subInk,
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      budgetRemaining >= 0
                                          ? '${s.t('งบประมาณคงเหลือ', 'Budget left')} ${AppStrings.formatBaht(budgetRemaining, hide: provider.hideBalances, compact: true)}'
                                          : '${s.t('เกินงบ', 'Over budget')} ${AppStrings.formatBaht(budgetRemaining.abs(), hide: provider.hideBalances, compact: true)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.numericStyle.copyWith(
                                        fontSize: 12.5,
                                        color: budgetRemaining >= 0
                                            ? mint.ink
                                            : expenseColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${(budgetRatio * 100).clamp(0, 999).round()}% · ${AppStrings.formatBaht(overallBudget.monthlyLimit, hide: provider.hideBalances, compact: true)}',
                                    style: AppTheme.numericStyle.copyWith(
                                      fontSize: 11.5,
                                      color: mint.subInk,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: budgetRatio.clamp(0.0, 1.0),
                                  minHeight: 6.5,
                                  color: budgetRatio >= 1.0
                                      ? expenseColor
                                      : (budgetRatio >= 0.8
                                          ? AppColors.warning
                                          : mint.accent),
                                  backgroundColor: mint.track,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Sleek Single-Line Slip Sync Pill Card
          Builder(
            builder: (_) {
              final sum = provider.lastScanSummary;
              final autoLogged = sum?.autoLoggedCount ?? 0;
              final pendingCount = provider.pendingSlips.length;

              String label;
              IconData icon = Icons.qr_code_scanner_rounded;
              Color iconColor = theme.colorScheme.onSurface;

              if (provider.isScanningSlips) {
                label = provider.scanProgressTotal > 0
                    ? '${s.t('กำลังซิงค์สลิป', 'Syncing')} (${provider.scanProgressChecked}/${provider.scanProgressTotal})'
                    : s.t('กำลังซิงค์สลิป...', 'Syncing slips...');
              } else if (pendingCount > 0) {
                label = s.t('สลิปรอตรวจ $pendingCount รายการ',
                    '$pendingCount slip(s) pending');
              } else if (autoLogged > 0) {
                label = s.t('เพิ่มสลิปใหม่ +$autoLogged รายการ',
                    '+$autoLogged new slip(s)');
                icon = Icons.check_circle_rounded;
                iconColor = incomeColor;
              } else {
                label = s.t('ซิงค์สลิป', 'Slip Sync');
              }

              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SlipInboxScreen()),
                  );
                },
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color:
                        isDark ? AppColors.darkSurface : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(
                      color: pendingCount > 0
                          ? (isDark
                              ? AppColors.mintBgLight
                              : AppColors.mintInkLight)
                          : borderColor,
                      width: pendingCount > 0 ? 1.3 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      if (provider.isScanningSlips)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(icon, color: iconColor, size: 19),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: s.t('ซิงค์ใหม่', 'Sync'),
                        onPressed: provider.isScanningSlips
                            ? null
                            : () => provider.scanDeviceForSlips(),
                        icon: Icon(
                          Icons.sync_rounded,
                          size: 19,
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 18),

          // Recent Transactions Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.recentTransactions,
                style:
                    const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: onOpenTransactionsTab,
                child: Text(s.seeAll),
              ),
            ],
          ),
          const SizedBox(height: 4),

          if (recentTx.isEmpty)
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 34,
                      color: secondaryText,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.noTransactionsYet,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => provider.loadDemoData(),
                      child: Text(s.t('โหลดตัวอย่าง', 'Load Demo')),
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (int i = 0; i < recentTx.length; i++) ...[
                    TransactionTile(
                      transaction: recentTx[i],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AddEditTransactionScreen(
                              existing: recentTx[i],
                            ),
                          ),
                        );
                      },
                      onSlipTap: recentTx[i].slipImagePath != null
                          ? () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SlipImageViewer(
                                    imagePath: recentTx[i].slipImagePath!,
                                    title: recentTx[i].bankName,
                                    subtitle: recentTx[i].slipRefId,
                                  ),
                                ),
                              );
                            }
                          : null,
                    ),
                    if (i < recentTx.length - 1)
                      const Divider(height: 1, indent: 70, endIndent: 16),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BentoCircleAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _BentoCircleAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        shape: CircleBorder(
          side: BorderSide(
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 19,
              color: isDark
                  ? AppColors.darkTextPrimary
                  : AppColors.lightTextPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MintStatPill extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color accentColor;
  final Color bgColor;
  final Color labelColor;

  const _MintStatPill({
    required this.label,
    required this.amount,
    required this.icon,
    required this.accentColor,
    required this.bgColor,
    required this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: accentColor, size: 15),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: labelColor,
                  ),
                ),
                Text(
                  amount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.numericStyle.copyWith(
                    fontSize: 14.5,
                    color: accentColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
