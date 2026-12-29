import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/folder_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';
import '../widgets/slip_image_viewer.dart';
import '../widgets/transaction_tile.dart';
import 'add_edit_transaction_screen.dart';

Future<ExpenseFolderModel?> showFolderEditorSheet(
  BuildContext context, {
  ExpenseFolderModel? existing,
}) {
  final provider = context.read<AppProvider>();
  final s = provider.strings;
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  String iconKey = existing?.iconKey ?? 'folder';
  int colorValue = existing?.colorValue ?? 0xFF10B981;

  const palette = <int>[
    0xFF10B981,
    0xFF3B82F6,
    0xFFF97316,
    0xFFEC4899,
    0xFF8B5CF6,
    0xFF06B6D4,
    0xFFEAB308,
    0xFF64748B,
  ];

  return showModalBottomSheet<ExpenseFolderModel>(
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
                    ? s.t('สร้างโฟลเดอร์', 'New Folder')
                    : s.t('แก้ไขโฟลเดอร์', 'Edit Folder'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                autofocus: existing == null,
                decoration: InputDecoration(
                  labelText: s.t('ชื่อโฟลเดอร์ (เช่น ตรัง, เชียงใหม่)', 'Folder Name'),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: AppIcons.folderKeys.map((k) {
                  final sel = k == iconKey;
                  return ChoiceChip(
                    showCheckmark: false,
                    selected: sel,
                    onSelected: (_) => setModalState(() => iconKey = k),
                    label: Icon(
                      AppIcons.fromKey(k),
                      size: 19,
                      color: sel ? Color(colorValue) : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                children: palette.map((c) {
                  final sel = c == colorValue;
                  return GestureDetector(
                    onTap: () => setModalState(() => colorValue = c),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: sel
                            ? Border.all(
                                color: Theme.of(ctx).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final folder = ExpenseFolderModel(
                      id: existing?.id ?? const Uuid().v4(),
                      name: name,
                      iconKey: iconKey,
                      colorValue: colorValue,
                      createdAt: existing?.createdAt ?? DateTime.now(),
                    );
                    await provider.saveFolder(folder);
                    if (ctx.mounted) Navigator.pop(ctx, folder);
                  },
                  child: Text(s.save),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class FolderDetailScreen extends StatelessWidget {
  final String folderId;

  const FolderDetailScreen({super.key, required this.folderId});

  void _showPickTransactionsSheet(
    BuildContext context,
    ExpenseFolderModel folder,
  ) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final candidates = provider.transactions
        .where(
          (t) =>
              t.type == TransactionType.expense ||
              t.type == TransactionType.invest,
        )
        .toList();
    final selectedIds = candidates
        .where((t) => t.folderId == folder.id)
        .map((t) => t.id)
        .toSet();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.t('เลือกรายการเข้าโฟลเดอร์', 'Select Items'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilledButton(
                      onPressed: () async {
                        for (final tx in candidates) {
                          final wantIn = selectedIds.contains(tx.id);
                          final isIn = tx.folderId == folder.id;
                          if (wantIn && !isIn) {
                            await provider.setTransactionFolder(
                              tx.id,
                              folder.id,
                            );
                          } else if (!wantIn && isIn) {
                            await provider.setTransactionFolder(tx.id, null);
                          }
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(s.save),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: candidates.isEmpty
                    ? Center(child: Text(s.noTransactionsYet))
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: candidates.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final tx = candidates[i];
                          final cat = provider.categoryMap[tx.categoryId];
                          final title = tx.merchantName?.trim().isNotEmpty == true
                              ? tx.merchantName!
                              : (tx.assetSymbol?.trim().isNotEmpty == true
                                  ? tx.assetSymbol!
                                  : (tx.note.trim().isNotEmpty
                                      ? tx.note
                                      : (cat?.displayName(provider.isThai) ??
                                          s.expense)));
                          final checked = selectedIds.contains(tx.id);
                          return CheckboxListTile(
                            value: checked,
                            onChanged: (v) {
                              setModalState(() {
                                if (v == true) {
                                  selectedIds.add(tx.id);
                                } else {
                                  selectedIds.remove(tx.id);
                                }
                              });
                            },
                            title: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              '${s.formatDate(tx.dateTime)} · ${s.formatTime(tx.dateTime)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            secondary: Text(
                              AppStrings.formatBaht(
                                tx.amount,
                                hide: provider.hideBalances,
                                compact: true,
                              ),
                              style: AppTheme.numericStyle,
                            ),
                          );
                        },
                      ),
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
    final folder = provider.folderMap[folderId];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    if (folder == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(s.noTransactionsYet)),
      );
    }

    final folderTxs = provider.transactionsForFolder(folder.id);
    final totalSpent = provider.totalExpenseForFolder(folder.id);
    final folderFx = provider.folderFxHoldings(folder.id);
    final color = Color(folder.colorValue);

    return Scaffold(
      appBar: AppBar(
        title: Text(folder.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => showFolderEditorSheet(context, existing: folder),
          ),
          IconButton(
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: AppColors.expenseColor(isDark),
            ),
            onPressed: () async {
              await provider.deleteFolder(folder.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          // Summary Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          AppIcons.fromKey(folder.iconKey),
                          color: color,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('ยอดรวมทั้งหมด', 'Total'),
                              style:
                                  TextStyle(fontSize: 12, color: secondaryText),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              AppStrings.formatBaht(
                                totalSpent,
                                hide: provider.hideBalances,
                                compact: true,
                              ),
                              style: AppTheme.heroNumericStyle(
                                fontSize: 28,
                                letterSpacing: -0.7,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        s.t('${folderTxs.length} รายการ',
                            '${folderTxs.length} items'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                  if (folderFx.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: folderFx.map((fx) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.darkSurfaceElevated
                                : AppColors.lightSurfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${AppStrings.formatForeignAmount(fx.currency, fx.foreignTotal, hide: provider.hideBalances)} ${fx.currency} · ${s.t('เฉลี่ย', 'avg')} ฿${fx.avgRate.toStringAsFixed(2)}',
                            style: AppTheme.numericStyle.copyWith(fontSize: 11.5),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showPickTransactionsSheet(context, folder),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: Text(s.t('เลือกรายการ', 'Pick Items')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => AddEditTransactionScreen(
                          initialFolderId: folder.id,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(s.t('จดเพิ่ม', 'Add Entry')),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (folderTxs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    s.noTransactionsYet,
                    style: TextStyle(color: secondaryText),
                  ),
                ),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (int i = 0; i < folderTxs.length; i++) ...[
                    TransactionTile(
                      transaction: folderTxs[i],
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AddEditTransactionScreen(
                              existing: folderTxs[i],
                            ),
                          ),
                        );
                      },
                      onSlipTap: folderTxs[i].slipImagePath != null
                          ? () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => SlipImageViewer(
                                    imagePath: folderTxs[i].slipImagePath!,
                                    title: folderTxs[i].bankName,
                                    subtitle: folderTxs[i].slipRefId,
                                  ),
                                ),
                              );
                            }
                          : null,
                    ),
                    if (i < folderTxs.length - 1)
                      const Divider(height: 1, indent: 68, endIndent: 14),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
