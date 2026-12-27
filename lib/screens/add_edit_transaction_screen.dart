import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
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
  final _amountCtrl = TextEditingController();
  final _merchantCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _picker = ImagePicker();
  final _uuid = const Uuid();

  late TransactionType _type;
  late String _categoryId;
  late String _accountId;
  String? _toAccountId;
  late DateTime _dateTime;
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
      _accountId = ex.accountId;
      _toAccountId = ex.toAccountId;
      _dateTime = ex.dateTime;
      _merchantCtrl.text = ex.merchantName ?? '';
      _noteCtrl.text = ex.note;
      _slipImagePath = ex.slipImagePath;
      _slipRefId = ex.slipRefId;
      _bankCode = ex.bankCode;
      _bankName = ex.bankName;
      _isAutoDetected = ex.isAutoDetected;
    } else {
      _type = widget.initialType;
      _dateTime = DateTime.now();
      final cats = provider.categories
          .where((c) => c.kind == _categoryKindFor(_type))
          .toList();
      _categoryId = cats.isNotEmpty ? cats.first.id : 'cat_food';
      _accountId =
          provider.accounts.isNotEmpty ? provider.accounts.first.id : 'acc_kbank';
      _toAccountId = provider.accounts.length > 1 ? provider.accounts[1].id : null;
    }
  }

  CategoryKind _categoryKindFor(TransactionType type) =>
      type == TransactionType.income
          ? CategoryKind.income
          : CategoryKind.expense;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _noteCtrl.dispose();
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
          _accountId = parsed.suggestedAccountId;
          if (parsed.suggestedType == TransactionType.transfer &&
              parsed.suggestedToAccountId != null) {
            _toAccountId = parsed.suggestedToAccountId;
          }
          _dateTime = parsed.transactionDate;
          if (parsed.merchantOrRecipient != null &&
              parsed.merchantOrRecipient!.isNotEmpty) {
            _merchantCtrl.text = parsed.merchantOrRecipient!;
          }
          if (_noteCtrl.text.isEmpty && parsed.bankName != null) {
            _noteCtrl.text = parsed.classificationReason ?? 'สลิป ${parsed.bankName}';
          }
        });

        final badge = parsed.suggestedType == TransactionType.transfer
            ? provider.strings.t('โอนระหว่างบัญชี', 'Transfer')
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
    } finally {
      if (mounted) setState(() => _isScanningImage = false);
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
          content: Text(s.t('กรุณาระบุจำนวนเงินที่ถูกต้อง', 'Please enter a valid amount')),
        ),
      );
      return;
    }

    if (_type == TransactionType.transfer &&
        (_toAccountId == null || _toAccountId == _accountId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('กรุณาเลือกบัญชีปลายทางที่แตกต่างกัน', 'Select a different destination wallet'),
          ),
        ),
      );
      return;
    }

    final tx = TransactionModel(
      id: widget.existing?.id ?? _uuid.v4(),
      type: _type,
      amount: amount,
      categoryId: _categoryId,
      accountId: _accountId,
      toAccountId: _type == TransactionType.transfer ? _toAccountId : null,
      dateTime: _dateTime,
      note: _noteCtrl.text.trim(),
      merchantName: _merchantCtrl.text.trim().isEmpty
          ? null
          : _merchantCtrl.text.trim(),
      slipImagePath: _slipImagePath,
      slipRefId: _slipRefId,
      bankCode: _bankCode,
      bankName: _bankName,
      isAutoDetected: _isAutoDetected,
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

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null
              ? s.t('บันทึกรายการใหม่', 'New Transaction')
              : s.t('แก้ไขรายการ', 'Edit Transaction'),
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
              border: Border.all(
                color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkSurfaceElevated
                        : AppColors.lightSurfaceElevated,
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
                        s.t('อ่านยอดเงิน วันที่ ธนาคาร และร้านค้าแบบ Offline',
                            'Offline OCR + PromptPay MiniQR'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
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
                label: Text(s.expense),
                icon: const Icon(Icons.arrow_upward_rounded, size: 16),
              ),
              ButtonSegment(
                value: TransactionType.income,
                label: Text(s.income),
                icon: const Icon(Icons.arrow_downward_rounded, size: 16),
              ),
              ButtonSegment(
                value: TransactionType.transfer,
                label: Text(s.t('โอนเงิน', 'Transfer')),
                icon: const Icon(Icons.swap_horiz_rounded, size: 16),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (set) {
              setState(() => _type = set.first);
            },
          ),

          const SizedBox(height: 20),

          // Big Luxury Amount Input Card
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
                      color: isDark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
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

          // Wallet Selection
          Text(
            _type == TransactionType.transfer
                ? s.t('จากบัญชี', 'From Account')
                : s.t('บัญชี / กระเป๋าเงิน', 'Wallet / Account'),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: provider.accounts.map((acc) {
              final selected = acc.id == _accountId;
              final color = Color(acc.colorValue);
              return ChoiceChip(
                selected: selected,
                onSelected: (_) => setState(() => _accountId = acc.id),
                avatar: Icon(
                  AppIcons.fromKey(acc.iconKey),
                  size: 16,
                  color: selected ? Colors.white : color,
                ),
                label: Text(acc.name),
                selectedColor: color,
                labelStyle: TextStyle(
                  color: selected ? Colors.white : null,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              );
            }).toList(),
          ),

          if (_type == TransactionType.transfer) ...[
            const SizedBox(height: 16),
            Text(
              s.t('ไปยังบัญชี', 'To Account'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: provider.accounts.map((acc) {
                final selected = acc.id == _toAccountId;
                final color = Color(acc.colorValue);
                return ChoiceChip(
                  selected: selected,
                  onSelected: (_) => setState(() => _toAccountId = acc.id),
                  avatar: Icon(
                    AppIcons.fromKey(acc.iconKey),
                    size: 16,
                    color: selected ? Colors.white : color,
                  ),
                  label: Text(acc.name),
                  selectedColor: color,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : null,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                );
              }).toList(),
            ),
          ],

          // Category Grid (for Expense / Income)
          if (_type != TransactionType.transfer) ...[
            const SizedBox(height: 20),
            Text(
              s.t('หมวดหมู่', 'Category'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredCategories.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.92,
              ),
              itemBuilder: (context, index) {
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
                          ? color.withValues(alpha: 0.22)
                          : (isDark
                              ? AppColors.darkSurface
                              : AppColors.lightSurface),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: selected
                            ? color
                            : (isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder),
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          AppIcons.fromKey(cat.iconKey),
                          color: color,
                          size: 24,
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
          ],

          const SizedBox(height: 20),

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

          const SizedBox(height: 14),

          // Merchant / Recipient
          TextField(
            controller: _merchantCtrl,
            decoration: InputDecoration(
              labelText: s.t('ร้านค้า / ผู้รับ-ผู้โอน', 'Merchant / Recipient'),
              prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
            ),
          ),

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
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
          child: FilledButton(
            onPressed: _save,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: accentColor,
              foregroundColor: Colors.white,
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
