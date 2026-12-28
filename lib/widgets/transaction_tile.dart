import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import 'icon_picker_helper.dart';

class TransactionTile extends StatelessWidget {
  final TransactionModel transaction;
  final VoidCallback? onTap;
  final VoidCallback? onSlipTap;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
    this.onSlipTap,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final cat = provider.categoryMap[transaction.categoryId];

    final isIncome = transaction.type == TransactionType.income;
    final isTransfer = transaction.type == TransactionType.transfer;

    final Color badgeColor = isTransfer
        ? AppColors.transfer
        : Color(cat?.colorValue ?? 0xFF18181B);

    final IconData iconData = isTransfer
        ? Icons.swap_horiz_rounded
        : AppIcons.fromKey(cat?.iconKey ?? 'other_expense');

    final Color amountColor = isIncome
        ? AppColors.income
        : (isTransfer ? AppColors.transfer : theme.colorScheme.onSurface);

    final String primaryTitle =
        transaction.merchantName?.trim().isNotEmpty == true
            ? transaction.merchantName!
            : (isTransfer
                ? s.t('โอนบัญชีตัวเอง', 'Self Transfer')
                : (cat?.displayName(provider.isThai) ?? s.expense));

    final String subtitleText = [
      if (isIncome && transaction.merchantName?.trim().isNotEmpty == true)
        '${s.t('จาก', 'From')}: ${cat?.displayName(provider.isThai) ?? s.income}'
      else if (cat != null && !isTransfer)
        cat.displayName(provider.isThai),
      if (transaction.bankName != null && transaction.bankName!.isNotEmpty)
        transaction.bankName!,
      if (transaction.note.trim().isNotEmpty &&
          transaction.note.trim() != primaryTitle)
        transaction.note.trim(),
    ].take(2).join(' • ');

    final signedAmount = isIncome
        ? transaction.amount
        : (isTransfer ? transaction.amount : -transaction.amount);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: isDark ? 0.18 : 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(iconData, color: badgeColor, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          primaryTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (transaction.isAutoDetected) ...[
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: onSlipTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkSurfaceElevated
                                  : AppColors.lightSurfaceElevated,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.qr_code_scanner_rounded,
                                  size: 11,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.7),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  'SLIP',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.7),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitleText.isEmpty
                        ? s.formatTime(transaction.dateTime)
                        : '$subtitleText • ${s.formatTime(transaction.dateTime)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  if (AppProvider.parseTags(transaction.tags).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      children: AppProvider.parseTags(transaction.tags)
                          .take(3)
                          .map(
                            (tag) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkSurfaceElevated
                                    : AppColors.lightSurfaceElevated,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '#$tag',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AppColors.darkTextSecondary
                                      : AppColors.lightTextSecondary,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              AppStrings.formatBaht(
                signedAmount,
                hide: provider.hideBalances,
                showSign: !isTransfer,
              ),
              style: AppTheme.numericStyle.copyWith(
                fontSize: 15,
                color: amountColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
