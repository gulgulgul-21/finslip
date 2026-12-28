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

class AddEditTransactionScreen extends StatefulWidget {
  final TransactionModel? existing;
  final TransactionType initialType;

  const AddEditTransactionScreen({
    super.key,
    this.existing,
    this.initialType = TransactionType.expense,
  });

  @override
  State<AddEditTransactionScreen> createState() =>
      _AddEditTransactionScreenState();
}

class _AddEditTransactionScreenState extends State<AddEditTransactionScreen> {
  static const List<String> _quickIncomeSourcesTh = [
    'เงินเดือน',
    'โบนัส',
    'ฟรีแลนซ์ / รับงาน',
    'ค้าขาย / ธุรกิจ',
    'ปันผล / ดอกเบี้ย',
    'เงินคืน / รับโอน',
  ];

  static const List<String> _quickIncomeSourcesEn = [
    'Salary',
    'Bonus',
    'Freelance',
    'Business',
    'Investment',
    'Refund / Gift',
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
  String? _slipImagePath;
  String? _slipRefId;
  String? _bankCode;
  String? _bankName;
  bool _isAutoDetected = false;
  bool _isScanningImage = false;
  bool _learnMerchantRule = true;
  bool _applyRuleToPast = false;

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
      _sourceOrMerchantCtrl.text = ex.merchantName ?? '';
      _noteCtrl.text = ex.note;
      _tagsCtrl.text = ex.tags;
      _slipImagePath = ex.slipImagePath;
      _slipRefId = ex.slipRefId;
      _bankCode = ex.bankCode;
      _bankName = ex.bankName;
      _isAutoDetected = ex.isAutoDetected;
      _learnMerchantRule = ex.isAutoDetected;
    } else {
      _type = widget.initialType;
      _dateTime = DateTime.now();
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
          _type = parsed.suggestedType;
          _categoryId = parsed.suggestedCategoryId;
          _dateTime = parsed.transactionDate;
          if (parsed.merchantOrRecipient != null &&
              parsed.merchantOrRecipient!.isNotEmpty) {
            _sourceOrMerchantCtrl.text = parsed.merchantOrRecipient!;
          }
          if (_noteCtrl.text.isEmpty && parsed.bankName != null) {
            _noteCtrl.text =
                parsed.classificationReason ?? 'สลิป ${parsed.bankName}';
          }
        });

        final badge = parsed.suggestedType == TransactionType.transfer
            ? provider.strings.t('โอนบัญชีตัวเอง', 'Transfer')
            : (parsed.suggestedType == TransactionType.income
                ? provider.strings.t('รายรับ', 'Income')
                : provider.strings.t('ใช้เงินจริง', 'Real Spend'));

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${provider.strings.t('อ่านสลิปสำเร็จ', 'Slip scanned')} ($badge)'
              '${parsed.classificationReason != null ? ' • ${parsed.classificationReason}' : ''}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scan error: $e')),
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
            s.t('กรุณาระบุจำนวนเงินที่ถูกต้อง', 'Please enter a valid amount'),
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
      createdAt: widget.existing?.createdAt ?? DateTime.now(),
    );

    final updatedPast = await provider.saveTransactionWithLearning(
      tx,
      learnRule: _learnMerchantRule &&
          _type != TransactionType.income &&
          (tx.merchantName?.trim().length ?? 0) >= 2,
      applyToPast: _applyRuleToPast &&
          _type != TransactionType.income &&
          (tx.merchantName?.trim().length ?? 0) >= 2,
    );
    if (mounted) {
      if (updatedPast > 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.t(
                'อัปเดตและจำกฎร้านนี้ให้รายการอื่นอีก ${updatedPast - 1} รายการแล้ว',
                'Learned rule & updated ${updatedPast - 1} past transaction(s)',
              ),
            ),
          ),
        );
      }
      Navigator.pop(context, true);
    }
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

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null
              ? s.t('บันทึกรายการใหม่', 'New Entry')
              : s.t('แก้ไขรายการ', 'Edit Entry'),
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
          // 1-Tap Offline Slip Scan Quick Banner (Minimal)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: subtleSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: _isScanningImage
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          Icons.document_scanner_rounded,
                          color: theme.colorScheme.onSurface,
                          size: 20,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t('กรอกอัตโนมัติจากสลิป', 'Auto-fill from Bank Slip'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        s.t('อ่านยอดเงิน วันที่ และจำแนกโอน/ใช้จ่ายจริง',
                            'Offline OCR + MiniQR'),
                        style: TextStyle(fontSize: 11, color: secondaryText),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _isScanningImage
                      ? null
                      : () => _scanSlip(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(s.t('เลือกรูป', 'Gallery')),
                ),
                IconButton(
                  tooltip: s.t('ถ่ายรูปสลิป', 'Camera'),
                  onPressed: _isScanningImage
                      ? null
                      : () => _scanSlip(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 20),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Type Segmented Switcher
          SegmentedButton<TransactionType>(
            segments: [
              ButtonSegment(
                value: TransactionType.expense,
                label: Text(s.t('รายจ่าย', 'Expense')),
                icon: const Icon(Icons.arrow_upward_rounded, size: 16),
              ),
              ButtonSegment(
                value: TransactionType.income,
                label: Text(s.income),
                icon: const Icon(Icons.arrow_downward_rounded, size: 16),
              ),
              ButtonSegment(
                value: TransactionType.transfer,
                label: Text(s.t('โอนตัวเอง', 'Transfer')),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (set) => setState(() => _type = set.first),
          ),

          const SizedBox(height: 18),

          // Minimal Amount Input Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('จำนวนเงิน (บาท)', 'Amount (THB)'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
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
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Attached Slip Preview (if present)
          if (_slipImagePath != null &&
              _slipImagePath!.isNotEmpty &&
              File(_slipImagePath!).existsSync()) ...[
            Card(
              child: ListTile(
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(_slipImagePath!),
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                title: Text(
                  _bankName ?? s.t('แนบสลิปแล้ว', 'Slip Attached'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: _slipRefId != null
                    ? Text('Ref: $_slipRefId',
                        style: const TextStyle(fontSize: 12))
                    : null,
                trailing: const Icon(Icons.open_in_full_rounded, size: 18),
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
            const SizedBox(height: 16),
          ],

          // Income Source Quick Chips (Replaces Wallets when Type == Income!)
          if (_type == TransactionType.income) ...[
            Text(
              s.t('รายรับจากไหน', 'Income Source'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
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
            const SizedBox(height: 12),
            TextField(
              controller: _sourceOrMerchantCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t(
                  'ระบุแหล่งที่มาของรายรับ (เช่น ชื่อบริษัท, ลูกค้า, งานเสริม)',
                  'Specify Income Source (e.g. Company, Client, Side Project)',
                ),
                prefixIcon: const Icon(Icons.south_west_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Category Grid with "+ เพิ่มหมวดหมู่" tile!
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
                  label: Text(s.t('เพิ่มหมวดหมู่', 'Add Category')),
                ),
              ],
            ),
            const SizedBox(height: 6),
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
                // Final tile: "+ เพิ่มหมวดหมู่"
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
                            s.t('เพิ่มใหม่', 'Add New'),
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
            const SizedBox(height: 18),
          ],

          // Date & Time Picker
          Card(
            child: ListTile(
              leading: const Icon(Icons.calendar_today_rounded, size: 20),
              title: Text(
                '${s.formatDate(_dateTime)}  •  ${s.formatTime(_dateTime)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: Text(
                s.t('เปลี่ยนเวลา', 'Change'),
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: _pickDateTime,
            ),
          ),

          if (_type != TransactionType.income) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _sourceOrMerchantCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: _type == TransactionType.transfer
                    ? s.t('รายละเอียดการโอน (เช่น โอนออมเงิน / ย้ายบัญชี)',
                        'Transfer Detail')
                    : s.t('ร้านค้า / ผู้รับเงิน', 'Merchant / Recipient'),
                prefixIcon: Icon(
                  _type == TransactionType.transfer
                      ? Icons.swap_horiz_rounded
                      : Icons.storefront_outlined,
                  size: 20,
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
              labelText: s.t('บันทึกเพิ่มเติม', 'Note'),
              prefixIcon: const Icon(Icons.notes_rounded, size: 20),
            ),
          ),

          const SizedBox(height: 12),

          // #Hashtags (MeowJot Premium Feature)
          TextField(
            controller: _tagsCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: s.t(
                'แท็ก #Hashtag (เช่น #ทริปญี่ปุ่น #เบิกบริษัท)',
                '#Tags (e.g. #JapanTrip #Reimburse)',
              ),
              prefixIcon: const Icon(Icons.tag_rounded, size: 20),
            ),
          ),
          if (provider.allUsedTags.isNotEmpty ||
              provider.isThai) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: {
                ...provider.allUsedTags,
                if (provider.isThai) ...['เบิกบริษัท', 'ทริปเที่ยว', 'จำเป็น', 'ของขวัญ'],
                if (!provider.isThai) ...['Reimburse', 'Travel', 'Essential', 'Gift'],
              }.take(8).map((tag) {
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

          // Smart Batch Learning ("จำร้านนี้ตลอดไป" + "อัปเดตรายการเก่าด้วย")
          if (_type != TransactionType.income &&
              _sourceOrMerchantCtrl.text.trim().length >= 2) ...[
            const SizedBox(height: 14),
            Builder(
              builder: (_) {
                final otherCount = provider.countOtherTransactionsWithMerchant(
                  _sourceOrMerchantCtrl.text.trim(),
                  widget.existing?.id,
                );
                return Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        dense: true,
                        secondary:
                            const Icon(Icons.auto_fix_high_rounded, size: 20),
                        title: Text(
                          _type == TransactionType.transfer
                              ? s.t(
                                  'จำชื่อนี้เป็นบัญชีตัวเองตลอดไป',
                                  'Remember as my own account',
                                )
                              : s.t(
                                  'จำหมวดหมู่ให้ร้านนี้ตลอดไป',
                                  'Always use this category for this merchant',
                                ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          s.t(
                            'สลิปถัดไปจาก "${_sourceOrMerchantCtrl.text.trim()}" จะจัดให้อัตโนมัติ',
                            'Future slips from "${_sourceOrMerchantCtrl.text.trim()}" will auto-match',
                          ),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        value: _learnMerchantRule,
                        onChanged: (v) =>
                            setState(() => _learnMerchantRule = v),
                      ),
                      if (otherCount > 0) ...[
                        const Divider(height: 1),
                        SwitchListTile(
                          dense: true,
                          secondary:
                              const Icon(Icons.update_rounded, size: 20),
                          title: Text(
                            s.t(
                              'อัปเดตรายการเก่าจากร้านนี้ด้วย ($otherCount รายการ)',
                              'Also update $otherCount past transaction(s)',
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          value: _applyRuleToPast,
                          onChanged: (v) =>
                              setState(() => _applyRuleToPast = v),
                        ),
                      ],
                    ],
                  ),
                );
              },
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
