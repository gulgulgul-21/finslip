import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';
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
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 110),
        children: [
          // Top Header Row
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'FinSlip',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.gold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: AppColors.gold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    s.formatMonthYear(provider.selectedMonth),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                tooltip: s.t('เดือนก่อนหน้า', 'Previous Month'),
                onPressed: () => provider.changeMonth(-1),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: s.t('เดือนถัดไป', 'Next Month'),
                onPressed: () => provider.changeMonth(1),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              IconButton(
                tooltip: s.t('ซ่อน/แสดงยอดเงิน', 'Toggle Privacy'),
                onPressed: provider.toggleHideBalances,
                icon: Icon(
                  provider.hideBalances
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 21,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Luxury Net Worth Hero Card
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: isDark
                  ? AppColors.heroDarkGradient
                  : AppColors.heroLightGradient,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.28),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
                  blurRadius: 24,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.totalBalance,
                      style: const TextStyle(
                        color: Colors.white70,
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
                        color: (netCashflow >= 0
                                ? AppColors.income
                                : AppColors.expense)
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${s.netCashflow}: ${AppStrings.formatBaht(netCashflow, hide: provider.hideBalances, showSign: true, compact: true)}',
                        style: AppTheme.numericStyle.copyWith(
                          fontSize: 11,
                          color: netCashflow >= 0
                              ? const Color(0xFF6EE7B7)
                              : const Color(0xFFFDA4AF),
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
                    color: Colors.white,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _HeroStatPill(
                        label: s.income,
                        amount: AppStrings.formatBaht(
                          monthIncome,
                          hide: provider.hideBalances,
                          compact: true,
                        ),
                        icon: Icons.south_west_rounded,
                        color: AppColors.income,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _HeroStatPill(
                        label: s.expense,
                        amount: AppStrings.formatBaht(
                          monthExpense,
                          hide: provider.hideBalances,
                          compact: true,
                        ),
                        icon: Icons.north_east_rounded,
                        color: AppColors.expense,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Auto Slip Scanner Banner
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SlipInboxScreen()),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: provider.pendingSlips.isNotEmpty
                    ? AppColors.primary.withValues(alpha: isDark ? 0.16 : 0.12)
                    : (isDark ? AppColors.darkSurface : AppColors.lightSurface),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: provider.pendingSlips.isNotEmpty
                      ? AppColors.primary.withValues(alpha: 0.45)
                      : (isDark
                          ? AppColors.darkBorder
                          : AppColors.lightBorder),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: provider.isScanningSlips
                        ? const Padding(
                            padding: EdgeInsets.all(11),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(
                            Icons.qr_code_scanner_rounded,
                            color: AppColors.primary,
                            size: 23,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          provider.pendingSlips.isNotEmpty
                              ? s.t(
                                  'พบสลิปอัตโนมัติ ${provider.pendingSlips.length} รายการรอตรวจสอบ',
                                  '${provider.pendingSlips.length} Auto-Detected Slip(s) Ready',
                                )
                              : s.t(
                                  'อ่านสลิปธนาคารในเครื่องอัตโนมัติ',
                                  'Auto-Scan Device Bank Slips',
                                ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          provider.pendingSlips.isNotEmpty
                              ? s.t(
                                  'แตะเพื่อตรวจสอบและยืนยันบันทึกในคลิกเดียว',
                                  'Tap to review and approve with 1 tap',
                                )
                              : s.t(
                                  'รองรับ K PLUS, SCB, KTB, BBL, KMA, ttb • Offline 100%',
                                  'Supports Thai bank slips • 100% Offline OCR & QR',
                                ),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios_rounded, size: 15),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Wallets & Accounts Carousel
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.wallets,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AddEditTransactionScreen(
                        initialType: TransactionType.transfer,
                      ),
                    ),
                  );
                },
                child: Text(s.t('โอนระหว่างบัญชี', 'Transfer')),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 102,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: provider.accounts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final acc = provider.accounts[index];
                final bal = provider.balanceForAccount(acc.id);
                final color = Color(acc.colorValue);
                return Container(
                  width: 162,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color:
                        isDark ? AppColors.darkSurface : AppColors.lightSurface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? AppColors.darkBorder
                          : AppColors.lightBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Icon(
                              AppIcons.fromKey(acc.iconKey),
                              size: 16,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              acc.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        AppStrings.formatBaht(
                          bal,
                          hide: provider.hideBalances,
                          compact: true,
                        ),
                        style: AppTheme.numericStyle.copyWith(fontSize: 16),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Monthly Budget Snapshot (if configured)
          if (overallBudget != null) ...[
            const SizedBox(height: 18),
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
                              : AppColors.primary);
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
                              minHeight: 8,
                              color: barColor,
                              backgroundColor: barColor.withValues(alpha: 0.16),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${s.t('ใช้ไปแล้ว', 'Spent')}: ${AppStrings.formatBaht(spent, hide: provider.hideBalances, compact: true)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                              Text(
                                '${s.t('เป้าหมาย', 'Limit')}: ${AppStrings.formatBaht(overallBudget.monthlyLimit, hide: provider.hideBalances, compact: true)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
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

          const SizedBox(height: 20),

          // Recent Transactions Section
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
                      Icons.account_balance_wallet_outlined,
                      size: 42,
                      color: theme.colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      s.noTransactionsYet,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'กดปุ่ม + ด้านล่างเพื่อจดบันทึก หรือโหลดข้อมูลตัวอย่างในเมนูตั้งค่า',
                        'Tap + below to add your first entry, or load Demo Data in Settings.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await provider.loadDemoData();
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: Text(
                        s.t('โหลดข้อมูลตัวอย่างเพื่อทดลองดูฟีเจอร์',
                            'Load Sample Demo Data'),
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

class _HeroStatPill extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;

  const _HeroStatPill({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 17),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
                Text(
                  amount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.numericStyle.copyWith(
                    color: Colors.white,
                    fontSize: 14,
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
