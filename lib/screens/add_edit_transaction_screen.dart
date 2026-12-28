import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/category_editor_sheet.dart';
import '../widgets/icon_picker_helper.dart';
import '../widgets/slip_image_viewer.dart';
import 'folder_detail_screen.dart';

class AddEditTransactionScreen extends StatefulWidget {
  final TransactionModel? existing;
  final TransactionType initialType;
  final String? initialFolderId;

  const AddEditTransactionScreen({
    super.key,
    this.existing,
    this.initialType = TransactionType.expense,
    this.initialFolderId,
  });

  @override
  State<AddEditTransactionScreen> createState() =>
      _AddEditTransactionScreenState();
}

class _AddEditTransactionScreenState extends State<AddEditTransactionScreen> {
  static const List<String> _quickIncomeSourcesTh = [
    'เงินเดือน',
    'โบนัส',
    'ฟรีแลนซ์',
    'ค้าขาย',
    'ดอกเบี้ย',
    'เงินคืน',
  ];

  static const List<String> _quickIncomeSourcesEn = [
    'Salary',
    'Bonus',
    'Freelance',
    'Business',
    'Investment',
    'Refund',
  ];

  final _amountCtrl = TextEditingController();
  final _sourceOrMerchantCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _picker = ImagePicker();
  final _uuid = const Uuid();

  late TransactionType _type;
  late String _categoryId;
  late DateTime _dateTime;
  String? _folderId;
  String? _slipImagePath;
  String? _slipRefId;
  String? _bankCode;
  String? _bankName;
  bool _isAutoDetected = false;
  bool _isScanningImage = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<AppProvider>();
    final ex = widget.existing;
    if (ex != null) {
      _type = ex.type;
      _amountCtrl.text = ex.amount.toStringAsFixed(2);
      _categoryId = ex.categoryId;
      _dateTime = ex.dateTime;
      _folderId = ex.folderId;
      _sourceOrMerchantCtrl.text = ex.merchantName ?? '';
      _noteCtrl.text = ex.note;
      _tagsCtrl.text = ex.tags;
      _slipImagePath = ex.slipImagePath;
      _slipRefId = ex.slipRefId;
      _bankCode = ex.bankCode;
      _bankName = ex.bankName;
      _isAutoDetected = ex.isAutoDetected;
    } else {
      _type = widget.initialType;
      _dateTime = DateTime.now();
      _folderId = widget.initialFolderId;
      final cats = provider.categories
          .where((c) => c.kind == _categoryKindFor(_type))
          .toList();
      _categoryId = cats.isNotEmpty ? cats.first.id : 'cat_food';
    }
  }

  CategoryKind _categoryKindFor(TransactionType type) =>
      type == TransactionType.income
          ? CategoryKind.income
          : CategoryKind.expense;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _sourceOrMerchantCtrl.dispose();
    _noteCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanSlip(ImageSource source) async {
    final picked = await _picker.pickImage(source: source);
    if (picked == null || !mounted) return;

    setState(() => _isScanningImage = true);
    try {
      final provider = context.read<AppProvider>();
      final parsed = await provider.slipScanner.scanSingleFile(
        filePath: picked.path,
        merchantRules: provider.merchantRules,
        accounts: provider.accounts,
        ownerNameKeywords: provider.ownerNameKeywords,
        ownAccountLast4: provider.ownAccountLast4List,
        forceAccept: true,
      );

      if (parsed != null && mounted) {
        setState(() {
          _slipImagePath = parsed.imagePath;
          _slipRefId = parsed.slipRefId;
          _bankCode = parsed.bankCode;
          _bankName = parsed.bankName;
          _isAutoDetected = true;
          if (parsed.amount > 0) {
            _amountCtrl.text = parsed.amount.toStringAsFixed(2);
          }
          _dateTime = parsed.transactionDate;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              provider.strings.t('อ่านยอดเงินแล้ว', 'Amount detected'),
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isScanningImage = false);
    }
  }

  Future<void> _addCustomCategory() async {
    final created = await showCategoryEditorSheet(
      context,
      initialKind: _categoryKindFor(_type),
    );
    if (created != null && mounted) {
      setState(() => _categoryId = created.id);
    }
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dateTime,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dateTime),
    );
    setState(() {
      _dateTime = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _dateTime.hour,
        time?.minute ?? _dateTime.minute,
      );
    });
  }

  Future<void> _save() async {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final amount = double.tryParse(_amountCtrl.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('กรุณาระบุจำนวนเงิน', 'Enter a valid amount'),
          ),
        ),
      );
      return;
    }

    final defaultAccId = widget.existing?.accountId ??
        (provider.accounts.isNotEmpty ? provider.accounts.first.id : 'acc_default');

    final normalizedTags = AppProvider.encodeTags(
      AppProvider.parseTags(_tagsCtrl.text),
    );

    final tx = TransactionModel(
      id: widget.existing?.id ?? _uuid.v4(),
      type: _type,
      amount: amount,
      categoryId: _categoryId,
      accountId: defaultAccId,
      toAccountId: null,
      dateTime: _dateTime,
      note: _noteCtrl.text.trim(),
      merchantName: _sourceOrMerchantCtrl.text.trim().isEmpty
          ? null
          : _sourceOrMerchantCtrl.text.trim(),
      slipImagePath: _slipImagePath,
      slipRefId: _slipRefId,
      bankCode: _bankCode,
      bankName: _bankName,
      isAutoDetected: _isAutoDetected,
      tags: normalizedTags,
      folderId: _folderId,
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    await provider.saveTransaction(tx);
    if (mounted) Navigator.pop(context, true);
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
    final subtleSurface =
        isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;

    final filteredCategories = provider.categories
        .where((c) => c.kind == _categoryKindFor(_type))
        .toList();
    if (!filteredCategories.any((c) => c.id == _categoryId) &&
        filteredCategories.isNotEmpty) {
      _categoryId = filteredCategories.first.id;
    }

    final accentColor = _type == TransactionType.income
        ? AppColors.income
        : (_type == TransactionType.transfer
            ? AppColors.transfer
            : AppColors.expense);

    final quickSources =
        provider.isThai ? _quickIncomeSourcesTh : _quickIncomeSourcesEn;

    final hasSlipImage = _slipImagePath != null &&
        _slipImagePath!.isNotEmpty &&
        File(_slipImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null
              ? s.t('จดบันทึก', 'New')
              : s.t('แก้ไข', 'Edit'),
        ),
        actions: [
          if (widget.existing != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.expense),
              onPressed: () async {
                await provider.deleteTransaction(widget.existing!.id);
                if (context.mounted) Navigator.pop(context, true);
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          // Attached Slip Preview (tap to zoom) OR compact Slip Scan bar
          if (hasSlipImage) ...[
            Card(
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(_slipImagePath!),
                    width: 48,
                    height: 60,
                    fit: BoxFit.cover,
                  ),
                ),
                title: Text(
                  _bankName ?? s.t('สลิปแนบ', 'Slip'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                trailing: Text(
                  s.t('ดูรูป', 'View'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SlipImageViewer(
                        imagePath: _slipImagePath!,
                        title: _bankName,
                        subtitle: _slipRefId,
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  if (_isScanningImage)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    const Icon(Icons.document_scanner_outlined, size: 19),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.t('อ่านยอดจากสลิป', 'Scan Slip'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _isScanningImage
                        ? null
                        : () => _scanSlip(ImageSource.gallery),
                    child: Text(s.t('รูปภาพ', 'Photos')),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _isScanningImage
                        ? null
                        : () => _scanSlip(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 19),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Type Segmented Switcher
          SegmentedButton<TransactionType>(
            segments: [
              ButtonSegment(
                value: TransactionType.expense,
                label: Text(s.t('รายจ่าย', 'Expense')),
              ),
              ButtonSegment(
                value: TransactionType.income,
                label: Text(s.income),
              ),
              ButtonSegment(
                value: TransactionType.transfer,
                label: Text(s.t('โอนตัวเอง', 'Transfer')),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (set) => setState(() => _type = set.first),
          ),

          const SizedBox(height: 14),

          // Minimal Amount Input Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: TextField(
                controller: _amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: AppTheme.numericStyle.copyWith(
                  fontSize: 36,
                  color: accentColor,
                ),
                decoration: InputDecoration(
                  prefixText: '฿ ',
                  prefixStyle: AppTheme.numericStyle.copyWith(
                    fontSize: 30,
                    color: accentColor.withValues(alpha: 0.7),
                  ),
                  hintText: '0.00',
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Income Source Quick Chips
          if (_type == TransactionType.income) ...[
            Text(
              s.t('รายรับจากไหน', 'Income Source'),
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickSources.map((src) {
                final selected =
                    _sourceOrMerchantCtrl.text.trim().toLowerCase() ==
                        src.toLowerCase();
                return ChoiceChip(
                  selected: selected,
                  label: Text(src, style: const TextStyle(fontSize: 12.5)),
                  onSelected: (_) {
                    setState(() => _sourceOrMerchantCtrl.text = src);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _sourceOrMerchantCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t('แหล่งที่มา', 'Source'),
                prefixIcon: const Icon(Icons.south_west_rounded, size: 19),
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Category Grid with "+ เพิ่มใหม่"
          if (_type != TransactionType.transfer) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.t('หมวดหมู่', 'Category'),
                  style: const TextStyle(
                      fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                TextButton.icon(
                  onPressed: _addCustomCategory,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(s.t('เพิ่ม', 'Add')),
                ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredCategories.length + 1,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.92,
              ),
              itemBuilder: (context, index) {
                if (index == filteredCategories.length) {
                  return GestureDetector(
                    onTap: _addCustomCategory,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: subtleSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add_rounded,
                              size: 24, color: secondaryText),
                          const SizedBox(height: 6),
                          Text(
                            s.t('เพิ่มใหม่', 'New'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final cat = filteredCategories[index];
                final selected = cat.id == _categoryId;
                final color = Color(cat.colorValue);
                return GestureDetector(
                  onTap: () => setState(() => _categoryId = cat.id),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.16)
                          : (isDark
                              ? AppColors.darkSurface
                              : AppColors.lightSurface),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected ? color : borderColor,
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          AppIcons.fromKey(cat.iconKey),
                          color: color,
                          size: 23,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          cat.displayName(provider.isThai),
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
          ],

          // Date & Time Picker
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_today_rounded, size: 19),
              title: Text(
                '${s.formatDate(_dateTime)} · ${s.formatTime(_dateTime)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: _pickDateTime,
            ),
          ),

          if (_type != TransactionType.income) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _sourceOrMerchantCtrl,
              decoration: InputDecoration(
                labelText: _type == TransactionType.transfer
                    ? s.t('รายละเอียด', 'Detail')
                    : s.t('ชื่อรายการ / ร้านค้า', 'Title'),
                prefixIcon: Icon(
                  _type == TransactionType.transfer
                      ? Icons.swap_horiz_rounded
                      : Icons.edit_outlined,
                  size: 19,
                ),
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Note
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: s.t('บันทึก', 'Note'),
              prefixIcon: const Icon(Icons.notes_rounded, size: 19),
            ),
          ),

          const SizedBox(height: 12),

          // #Tags
          TextField(
            controller: _tagsCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.t('#แท็ก', '#Tags'),
              prefixIcon: const Icon(Icons.tag_rounded, size: 19),
            ),
          ),
          if (provider.allUsedTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: provider.allUsedTags.take(8).map((tag) {
                final activeTags = AppProvider.parseTags(_tagsCtrl.text);
                final isSelected = activeTags.contains(tag);
                return FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text('#$tag', style: const TextStyle(fontSize: 11.5)),
                  selected: isSelected,
                  onSelected: (sel) {
                    final next = List<String>.from(activeTags);
                    if (sel) {
                      if (!next.contains(tag)) next.add(tag);
                    } else {
                      next.remove(tag);
                    }
                    setState(() {
                      _tagsCtrl.text = AppProvider.encodeTags(next);
                    });
                  },
                );
              }).toList(),
            ),
          ],

          // Expense Folder Selector (for trips/events)
          if (_type == TransactionType.expense) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.t('โฟลเดอร์รวมยอด', 'Folder'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final created = await showFolderEditorSheet(context);
                    if (created != null && mounted) {
                      setState(() => _folderId = created.id);
                    }
                  },
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(s.t('สร้าง', 'New')),
                ),
              ],
            ),
            if (provider.folders.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: provider.folders.map((f) {
                  final sel = _folderId == f.id;
                  final color = Color(f.colorValue);
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(
                      AppIcons.fromKey(f.iconKey),
                      size: 15,
                      color: color,
                    ),
                    label: Text(f.name, style: const TextStyle(fontSize: 12)),
                    selected: sel,
                    onSelected: (v) =>
                        setState(() => _folderId = v ? f.id : null),
                  );
                }).toList(),
              ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: Text(
              s.save,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}
