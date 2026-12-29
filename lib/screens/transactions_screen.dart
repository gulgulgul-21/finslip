import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/seed_data.dart';
import '../l10n/app_strings.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/slip_image_viewer.dart';
import '../widgets/transaction_tile.dart';
import 'add_edit_transaction_screen.dart';
import 'settings_screen.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  TransactionType? _typeFilter;
  bool _slipOnly = false;
  String? _bankCodeFilter;
  String? _tagFilter;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final detectedBanks = provider.detectedBankCodes;
    final allTags = provider.allUsedTags;

    final filtered = provider.transactions.where((tx) {
      if (_typeFilter != null && tx.type != _typeFilter) return false;
      if (_slipOnly && !tx.isAutoDetected) return false;
      if (_bankCodeFilter != null && tx.bankCode != _bankCodeFilter) {
        return false;
      }
      if (_tagFilter != null &&
          !AppProvider.parseTags(tx.tags).contains(_tagFilter)) {
        return false;
      }
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final cat = provider.categoryMap[tx.categoryId];
        final haystack = [
          tx.note,
          tx.merchantName ?? '',
          tx.assetSymbol ?? '',
          tx.foreignCurrency ?? '',
          tx.bankName ?? '',
          tx.slipRefId ?? '',
          tx.tags,
          tx.amount.toStringAsFixed(2),
          cat?.nameTh ?? '',
          cat?.nameEn ?? '',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();

    final hasExtraFilter = _bankCodeFilter != null ||
        _tagFilter != null ||
        _typeFilter == TransactionType.invest;
    final filteredHeaderSum = _typeFilter == TransactionType.invest
        ? filtered
            .where((t) => t.type == TransactionType.invest)
            .fold(0.0, (sum, t) => sum + t.amount)
        : filtered
            .where((t) => t.type == TransactionType.expense)
            .fold(0.0, (sum, t) => sum + t.amount);

    // Group by calendar day
    final grouped = <DateTime, List<TransactionModel>>{};
    for (final tx in filtered) {
      final day = DateTime(tx.dateTime.year, tx.dateTime.month, tx.dateTime.day);
      grouped.putIfAbsent(day, () => []).add(tx);
    }
    final sortedDays = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('รายการทั้งหมด', 'All Activity')),
        actions: [
          if (hasExtraFilter)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  AppStrings.formatBaht(
                    filteredHeaderSum,
                    hide: provider.hideBalances,
                    compact: true,
                  ),
                  style: AppTheme.numericStyle.copyWith(
                    fontSize: 13.5,
                    color: _typeFilter == TransactionType.invest
                        ? AppColors.investColor(isDark)
                        : AppColors.expenseColor(isDark),
                  ),
                ),
              ),
            ),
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: s.t('ค้นหา (เช่น USD, VOO, ชื่อร้าน)...', 'Search...'),
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                FilterChip(
                  label: Text(s.all),
                  selected: _typeFilter == null &&
                      !_slipOnly &&
                      _bankCodeFilter == null &&
                      _tagFilter == null,
                  onSelected: (_) => setState(() {
                    _typeFilter = null;
                    _slipOnly = false;
                    _bankCodeFilter = null;
                    _tagFilter = null;
                  }),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(s.expense),
                  selected: _typeFilter == TransactionType.expense,
                  onSelected: (v) => setState(
                    () => _typeFilter = v ? TransactionType.expense : null,
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(s.income),
                  selected: _typeFilter == TransactionType.income,
                  onSelected: (v) => setState(
                    () => _typeFilter = v ? TransactionType.income : null,
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(s.invest),
                  selected: _typeFilter == TransactionType.invest,
                  onSelected: (v) => setState(
                    () => _typeFilter = v ? TransactionType.invest : null,
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(s.t('โอนตัวเอง', 'Transfer')),
                  selected: _typeFilter == TransactionType.transfer,
                  onSelected: (v) => setState(
                    () => _typeFilter = v ? TransactionType.transfer : null,
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  avatar: const Icon(Icons.qr_code_scanner_rounded, size: 15),
                  label: Text(s.t('จากสลิป', 'From Slip')),
                  selected: _slipOnly,
                  onSelected: (v) => setState(() => _slipOnly = v),
                ),
                // MeowJot-style Bank Filter Chips
                for (final code in detectedBanks) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(
                      SeedData.bankByCode(code)?.shortName ?? code,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: _bankCodeFilter == code,
                    onSelected: (v) =>
                        setState(() => _bankCodeFilter = v ? code : null),
                  ),
                ],
                // MeowJot-style #Tag Filter Chips
                for (final tag in allTags) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text('#$tag', style: const TextStyle(fontSize: 12)),
                    selected: _tagFilter == tag,
                    onSelected: (v) =>
                        setState(() => _tagFilter = v ? tag : null),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: sortedDays.isEmpty
                ? Center(
                    child: Text(
                      s.t('ไม่พบรายการที่ตรงกับเงื่อนไข',
                          'No matching transactions'),
                      style: TextStyle(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
                    itemCount: sortedDays.length,
                    itemBuilder: (context, dayIndex) {
                      final day = sortedDays[dayIndex];
                      final items = grouped[day]!;
                      final dayNet = items.fold<double>(0.0, (sum, tx) {
                        if (tx.type == TransactionType.income) {
                          return sum + tx.amount;
                        }
                        if (tx.type == TransactionType.expense) {
                          return sum - tx.amount;
                        }
                        return sum;
                      });

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  s.formatDate(day),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? AppColors.darkTextSecondary
                                        : AppColors.lightTextSecondary,
                                  ),
                                ),
                                Text(
                                  AppStrings.formatBaht(
                                    dayNet,
                                    hide: provider.hideBalances,
                                    showSign: true,
                                    compact: true,
                                  ),
                                  style: AppTheme.numericStyle.copyWith(
                                    fontSize: 12.5,
                                    color: dayNet >= 0
                                        ? AppColors.incomeColor(isDark)
                                        : AppColors.expenseColor(isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Card(
                            child: Column(
                              children: [
                                for (int i = 0; i < items.length; i++) ...[
                                  Dismissible(
                                    key: ValueKey(items[i].id),
                                    direction: DismissDirection.endToStart,
                                    background: Container(
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.only(right: 20),
                                      decoration: BoxDecoration(
                                        color: AppColors.expenseColor(isDark)
                                            .withValues(alpha: 0.9),
                                        borderRadius: BorderRadius.circular(
                                            AppTheme.cardRadius),
                                      ),
                                      child: const Icon(
                                        Icons.delete_outline_rounded,
                                        color: Colors.white,
                                      ),
                                    ),
                                    onDismissed: (_) {
                                      final removed = items[i];
                                      provider.deleteTransaction(removed.id);
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            s.t('ลบรายการแล้ว', 'Transaction deleted'),
                                          ),
                                          action: SnackBarAction(
                                            label: s.undo,
                                            onPressed: () {
                                              provider.saveTransaction(removed);
                                            },
                                          ),
                                        ),
                                      );
                                    },
                                    child: TransactionTile(
                                      transaction: items[i],
                                      onTap: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                AddEditTransactionScreen(
                                              existing: items[i],
                                            ),
                                          ),
                                        );
                                      },
                                      onSlipTap: items[i].slipImagePath != null
                                          ? () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      SlipImageViewer(
                                                    imagePath: items[i]
                                                        .slipImagePath!,
                                                    title: items[i].bankName,
                                                    subtitle:
                                                        items[i].slipRefId,
                                                  ),
                                                ),
                                              );
                                            }
                                          : null,
                                    ),
                                  ),
                                  if (i < items.length - 1)
                                    const Divider(
                                      height: 1,
                                      indent: 70,
                                      endIndent: 14,
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
