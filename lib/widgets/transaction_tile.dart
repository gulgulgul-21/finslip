import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/seed_data.dart';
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
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final cat = provider.categoryMap[transaction.categoryId];

    final isIncome = transaction.type == TransactionType.income;
    final isInvest = transaction.type == TransactionType.invest;
    final isTransfer = transaction.type == TransactionType.transfer;

    final Color badgeColor = isTransfer
        ? AppColors.transferColor(isDark)
        : (isInvest
            ? Color(cat?.colorValue ?? AppColors.invest.toARGB32())
            : Color(cat?.colorValue ?? 0xFF18181B));

    final IconData iconData = isTransfer
        ? Icons.swap_horiz_rounded
        : AppIcons.fromKey(
            cat?.iconKey ?? (isInvest ? 'us_stock' : 'other_expense'),
          );

    final Color amountColor = isIncome
        ? AppColors.incomeColor(isDark)
        : (isInvest
            ? AppColors.investColor(isDark)
            : (isTransfer
                ? AppColors.transferColor(isDark)
                : theme.colorScheme.onSurface));

    final catName = cat?.displayName(provider.isThai) ??
        (isInvest ? s.invest : s.expense);
    final merchant = transaction.merchantName?.trim() ?? '';
    final assetSym = transaction.assetSymbol?.trim().toUpperCase() ?? '';
    final note = transaction.note.trim();

    final String primaryTitle;
    if (isInvest && assetSym.isNotEmpty) {
      primaryTitle =
          merchant.isNotEmpty ? '$assetSym · $merchant' : assetSym;
    } else if (merchant.isNotEmpty) {
      primaryTitle = merchant;
    } else if (note.isNotEmpty) {
      primaryTitle = note;
    } else if (isTransfer) {
      primaryTitle = s.transfer;
    } else {
      primaryTitle = catName;
    }

    final shortBank = SeedData.bankByCode(transaction.bankCode)?.shortName ??
        transaction.bankName?.trim();

    final subtitleParts = <String>[];
    if (!isTransfer && primaryTitle != catName) {
      subtitleParts.add(catName);
    }
    if (shortBank != null && shortBank.isNotEmpty) {
      subtitleParts.add(shortBank);
    }
    subtitleParts.add(s.formatTime(transaction.dateTime));

    final subtitleText = subtitleParts.take(3).join(' · ');

    final signedAmount = isIncome
        ? transaction.amount
        : ((isTransfer || isInvest) ? transaction.amount : -transaction.amount);

    final tags = AppProvider.parseTags(transaction.tags);
    final hasFx = transaction.hasForeignCurrency;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: isDark ? 0.18 : 0.11),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(iconData, color: badgeColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    primaryTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          subtitleText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: secondaryText,
                          ),
                        ),
                      ),
                      if (onSlipTap != null) ...[
                        const SizedBox(width: 6),
                        GestureDetector(
                          onTap: onSlipTap,
                          child: Icon(
                            Icons.receipt_outlined,
                            size: 13.5,
                            color: secondaryText,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      children: tags
                          .take(3)
                          .map(
                            (tag) => Text(
                              '#$tag',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: secondaryText,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AppStrings.formatBaht(
                    signedAmount,
                    hide: provider.hideBalances,
                    showSign: !isTransfer && !isInvest,
                  ),
                  style: AppTheme.numericStyle.copyWith(
                    fontSize: 15,
                    color: amountColor,
                  ),
                ),
                if (hasFx)
                  Text(
                    '${AppStrings.formatForeignAmount(transaction.foreignCurrency!, transaction.foreignAmount!, hide: provider.hideBalances, compact: true)} ${transaction.foreignCurrency!.toUpperCase()}'
                    '${(transaction.exchangeRate ?? 0) > 0 ? ' @${transaction.exchangeRate!.toStringAsFixed(2)}' : ''}',
                    style: AppTheme.numericStyle.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: isInvest
                          ? AppColors.investColor(isDark)
                          : secondaryText,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
