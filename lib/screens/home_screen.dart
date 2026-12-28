import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/slip_image_viewer.dart';
import '../widgets/transaction_tile.dart';
import 'add_edit_transaction_screen.dart';
import 'slip_inbox_screen.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onOpenTransactionsTab;
  final VoidCallback onOpenPlanningTab;

  const HomeScreen({
    super.key,
    required this.onOpenTransactionsTab,
    required this.onOpenPlanningTab,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final subtleSurface =
        isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    final monthIncome = provider.incomeForMonth(provider.selectedMonth);
    final monthExpense = provider.expenseForMonth(provider.selectedMonth);
    final netCashflow = monthIncome - monthExpense;
    final monthTx = provider.transactionsForMonth(provider.selectedMonth);
    final recentTx = monthTx.take(7).toList();

    final overallBudget = provider.budgets
        .where((b) => b.categoryId == null && b.isActive)
        .firstOrNull;

    return RefreshIndicator(
      onRefresh: () async {
        await provider.reloadAll();
        if (provider.autoScanOnOpen) {
          await provider.scanDeviceForSlips();
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 110),
        children: [
          // Clean Minimal Header
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Money Track',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  Text(
                    provider.formatCycleLabel(provider.selectedMonth),
                    style: TextStyle(fontSize: 12.5, color: secondaryText),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                tooltip: s.t('รอบเดือนก่อนหน้า', 'Previous Period'),
                onPressed: () => provider.changeMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
              ),
              IconButton(
                tooltip: s.t('รอบเดือนถัดไป', 'Next Period'),
                onPressed: () => provider.changeMonth(1),
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
              IconButton(
                tooltip: s.t('ซ่อน/แสดงยอดเงิน', 'Toggle Privacy'),
                onPressed: provider.toggleHideBalances,
                icon: Icon(
                  provider.hideBalances
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Pure Minimal Balance Card (No Green-Black Gradient)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.totalBalance,
                        style: TextStyle(
                          color: secondaryText,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${s.netCashflow}: ${AppStrings.formatBaht(netCashflow, hide: provider.hideBalances, showSign: true, compact: true)}',
                          style: AppTheme.numericStyle.copyWith(
                            fontSize: 11.5,
                            color: netCashflow >= 0
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    AppStrings.formatBaht(
                      provider.totalNetWorth,
                      hide: provider.hideBalances,
                    ),
                    style: AppTheme.numericStyle.copyWith(
                      fontSize: 34,
                      letterSpacing: -1.0,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _MinimalStatTile(
                          label: s.income,
                          amount: AppStrings.formatBaht(
                            monthIncome,
                            hide: provider.hideBalances,
                            compact: true,
                          ),
                          icon: Icons.south_west_rounded,
                          color: AppColors.income,
                          bgColor: subtleSurface,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MinimalStatTile(
                          label: s.expense,
                          amount: AppStrings.formatBaht(
                            monthExpense,
                            hide: provider.hideBalances,
                            compact: true,
                          ),
                          icon: Icons.north_east_rounded,
                          color: AppColors.expense,
                          bgColor: subtleSurface,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // MeowJot-style Zero-Friction Auto-Sync Status Pill
          Builder(
            builder: (_) {
              final sum = provider.lastScanSummary;
              final autoLogged = sum?.autoLoggedCount ?? 0;
              final pendingCount = provider.pendingSlips.length;

              String title;
              String subtitle;
              IconData icon = Icons.auto_awesome_rounded;
              Color iconColor = theme.colorScheme.onSurface;

              if (provider.isScanningSlips) {
                title = s.t(
                  'กำลังอ่านสลิปและจดให้อัตโนมัติ...',
                  'Auto-syncing bank slips...',
                );
                subtitle = provider.scanProgressTotal > 0
                    ? '${provider.scanProgressChecked}/${provider.scanProgressTotal} • Offline Thai OCR + MiniQR'
                    : s.t('กำลังตรวจโฟลเดอร์ธนาคาร', 'Checking bank folders');
              } else if (pendingCount > 0) {
                title = s.t(
                  'มีสลิป $pendingCount รายการรอตรวจเพิ่มเติม',
                  '$pendingCount Slip(s) Need Review',
                );
                subtitle = s.t(
                  'แตะเพื่อตรวจสอบหรือยืนยันทั้งหมด',
                  'Tap to review or approve all',
                );
                icon = Icons.qr_code_scanner_rounded;
              } else if (autoLogged > 0) {
                title = s.t(
                  'จดสลิปอัตโนมัติแล้ว +$autoLogged รายการ',
                  'Auto-logged +$autoLogged new slip(s)',
                );
                subtitle = s.t(
                  'อ่านชื่อไทย • แยกโอนตัวเอง • จัดหมวดหมู่ให้เรียบร้อย',
                  'Thai OCR • Auto transfer & category detection',
                );
                icon = Icons.check_circle_rounded;
                iconColor = AppColors.income;
              } else {
                title = s.t(
                  'ระบบจดสลิปอัตโนมัติพร้อมทำงาน',
                  'Auto Slip Sync Active',
                );
                subtitle = s.t(
                  'Offline Thai OCR + MiniQR • ลากลงหรือแตะเพื่อซิงค์ใหม่',
                  'Offline Thai OCR + MiniQR • Pull or tap to sync',
                );
              }

              return InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SlipInboxScreen()),
                  );
                },
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color:
                        isDark ? AppColors.darkSurface : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: pendingCount > 0
                          ? theme.colorScheme.primary
                          : borderColor,
                      width: pendingCount > 0 ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: provider.isScanningSlips
                            ? const Padding(
                                padding: EdgeInsets.all(11),
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Icon(icon, color: iconColor, size: 21),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style:
                                  TextStyle(fontSize: 12, color: secondaryText),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.t('ซิงค์สลิปเดี๋ยวนี้', 'Sync Now'),
                        onPressed: provider.isScanningSlips
                            ? null
                            : () => provider.scanDeviceForSlips(),
                        icon: Icon(
                          Icons.sync_rounded,
                          size: 20,
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),

          // Monthly Budget Snapshot
          if (overallBudget != null) ...[
            const SizedBox(height: 16),
            GestureDetector(
              onTap: onOpenPlanningTab,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Builder(
                    builder: (_) {
                      final spent = provider.spentForBudget(
                        overallBudget,
                        provider.selectedMonth,
                      );
                      final ratio = overallBudget.monthlyLimit > 0
                          ? (spent / overallBudget.monthlyLimit)
                          : 0.0;
                      final pct = (ratio * 100).clamp(0, 999).round();
                      final barColor = ratio >= 1.0
                          ? AppColors.expense
                          : (ratio >= 0.8
                              ? AppColors.warning
                              : theme.colorScheme.primary);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                s.t('งบประมาณเดือนนี้', 'Monthly Budget'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                '$pct%',
                                style: AppTheme.numericStyle.copyWith(
                                  color: barColor,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: ratio.clamp(0.0, 1.0),
                              minHeight: 7,
                              color: barColor,
                              backgroundColor: subtleSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${s.t('ใช้ไปแล้ว', 'Spent')}: ${AppStrings.formatBaht(spent, hide: provider.hideBalances, compact: true)}',
                                style: TextStyle(
                                    fontSize: 12, color: secondaryText),
                              ),
                              Text(
                                '${s.t('วงเงิน', 'Limit')}: ${AppStrings.formatBaht(overallBudget.monthlyLimit, hide: provider.hideBalances, compact: true)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 22),

          // Recent Transactions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.recentTransactions,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.receipt_long_outlined,
                      size: 38,
                      color: secondaryText,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.noTransactionsYet,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'กดปุ่ม + ด้านล่างเพื่อจดบันทึก หรือโหลดข้อมูลตัวอย่างเพื่อดูภาพรวม',
                        'Tap + below to add an entry, or load Demo Data to preview.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: secondaryText),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () => provider.loadDemoData(),
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: Text(
                        s.t('โหลดข้อมูลตัวอย่าง', 'Load Demo Data'),
                      ),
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
                      const Divider(height: 1, indent: 70, endIndent: 14),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MinimalStatTile extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;
  final Color bgColor;

  const _MinimalStatTile({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 15),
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
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
                Text(
                  amount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.numericStyle.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
