import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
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

  static const List<String> _quickAssets = [
    'VOO',
    'QQQ',
    'NVDA',
    'AAPL',
    'TSLA',
    'GOLD',
    'BTC',
    'FCD',
  ];

  static const List<String> _quickBrokers = [
    'Dime!',
    'InnovestX',
    'Webull',
    'Streaming',
    'KKP FCD',
    'KBank',
  ];

  static const List<String> _currencies = [
    'THB',
    'USD',
    'JPY',
    'EUR',
    'GBP',
    'SGD',
    'HKD',
    'CNY',
  ];

  final _amountCtrl = TextEditingController();
  final _sourceOrMerchantCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _foreignAmountCtrl = TextEditingController();
  final _exchangeRateCtrl = TextEditingController();
  final _assetSymbolCtrl = TextEditingController();
  final _picker = ImagePicker();
  final _uuid = const Uuid();

  late TransactionType _type;
  late String _categoryId;
  late DateTime _dateTime;
  String? _folderId;
  String _foreignCurrency = 'THB';
  bool _showFxForExpense = false;
  String? _slipImagePath;
  String? _slipRefId;
  String? _bankCode;
  String? _bankName;
  bool _isAutoDetected = false;
  bool _isScanningImage = false;
  bool _updatingFx = false;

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
      if (ex.hasForeignCurrency) {
        _foreignCurrency = ex.foreignCurrency!.toUpperCase();
        _foreignAmountCtrl.text = _formatNumInput(ex.foreignAmount!);
        if (ex.exchangeRate != null && ex.exchangeRate! > 0) {
          _exchangeRateCtrl.text = _formatRateInput(ex.exchangeRate!);
        } else if (ex.foreignAmount! > 0) {
          _exchangeRateCtrl.text =
              _formatRateInput(ex.amount / ex.foreignAmount!);
        }
        if (ex.type == TransactionType.expense) {
          _showFxForExpense = true;
        }
      }
      _assetSymbolCtrl.text = ex.assetSymbol ?? '';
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

  CategoryKind _categoryKindFor(TransactionType type) {
    if (type == TransactionType.income) return CategoryKind.income;
    if (type == TransactionType.invest) return CategoryKind.invest;
    return CategoryKind.expense;
  }

  String _formatNumInput(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2);
  }

  String _formatRateInput(double v) {
    return v.toStringAsFixed(4).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  double? _parseNum(String raw) =>
      double.tryParse(raw.replaceAll(',', '').trim());

  void _onThbChanged(String _) {
    if (_updatingFx || _foreignCurrency == 'THB') return;
    final thb = _parseNum(_amountCtrl.text);
    final rate = _parseNum(_exchangeRateCtrl.text);
    final fx = _parseNum(_foreignAmountCtrl.text);
    _updatingFx = true;
    if (thb != null && thb > 0) {
      if (rate != null && rate > 0) {
        _foreignAmountCtrl.text = _formatNumInput(thb / rate);
      } else if (fx != null && fx > 0) {
        _exchangeRateCtrl.text = _formatRateInput(thb / fx);
      }
    }
    _updatingFx = false;
    setState(() {});
  }

  void _onRateChanged(String _) {
    if (_updatingFx || _foreignCurrency == 'THB') return;
    final thb = _parseNum(_amountCtrl.text);
    final rate = _parseNum(_exchangeRateCtrl.text);
    final fx = _parseNum(_foreignAmountCtrl.text);
    _updatingFx = true;
    if (rate != null && rate > 0) {
      if (thb != null && thb > 0) {
        _foreignAmountCtrl.text = _formatNumInput(thb / rate);
      } else if (fx != null && fx > 0) {
        _amountCtrl.text = (fx * rate).toStringAsFixed(2);
      }
    }
    _updatingFx = false;
    setState(() {});
  }

  void _onForeignAmountChanged(String _) {
    if (_updatingFx || _foreignCurrency == 'THB') return;
    final thb = _parseNum(_amountCtrl.text);
    final rate = _parseNum(_exchangeRateCtrl.text);
    final fx = _parseNum(_foreignAmountCtrl.text);
    _updatingFx = true;
    if (fx != null && fx > 0) {
      if (thb != null && thb > 0) {
        _exchangeRateCtrl.text = _formatRateInput(thb / fx);
      } else if (rate != null && rate > 0) {
        _amountCtrl.text = (fx * rate).toStringAsFixed(2);
      }
    }
    _updatingFx = false;
    setState(() {});
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _sourceOrMerchantCtrl.dispose();
    _noteCtrl.dispose();
    _tagsCtrl.dispose();
    _foreignAmountCtrl.dispose();
    _exchangeRateCtrl.dispose();
    _assetSymbolCtrl.dispose();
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
          if (parsed.foreignCurrency != null &&
              parsed.foreignCurrency!.isNotEmpty) {
            _type = TransactionType.invest;
            _categoryId = parsed.suggestedCategoryId;
            _foreignCurrency = parsed.foreignCurrency!.toUpperCase();
            if (parsed.foreignAmount != null && parsed.foreignAmount! > 0) {
              _foreignAmountCtrl.text = _formatNumInput(parsed.foreignAmount!);
            }
            if (parsed.exchangeRate != null && parsed.exchangeRate! > 0) {
              _exchangeRateCtrl.text = _formatRateInput(parsed.exchangeRate!);
            }
            if (parsed.merchantOrRecipient != null &&
                parsed.merchantOrRecipient!.isNotEmpty) {
              _sourceOrMerchantCtrl.text = parsed.merchantOrRecipient!;
            }
          }
        });
        if (parsed.foreignCurrency == null) {
          _onThbChanged(_amountCtrl.text);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              parsed.foreignCurrency != null
                  ? provider.strings.t(
                      'อ่านสลิปแลกเงิน ${parsed.foreignCurrency} แล้ว',
                      '${parsed.foreignCurrency} FX slip detected',
                    )
                  : provider.strings.t('อ่านยอดเงินแล้ว', 'Amount detected'),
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
    final amount = _parseNum(_amountCtrl.text);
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
        (provider.accounts.isNotEmpty
            ? provider.accounts.first.id
            : 'acc_default');

    final normalizedTags = AppProvider.encodeTags(
      AppProvider.parseTags(_tagsCtrl.text),
    );

    final fxEnabled = _foreignCurrency != 'THB' &&
        (_type == TransactionType.invest ||
            (_type == TransactionType.expense && _showFxForExpense));
    double? fxAmt = fxEnabled ? _parseNum(_foreignAmountCtrl.text) : null;
    double? fxRate = fxEnabled ? _parseNum(_exchangeRateCtrl.text) : null;
    if (fxEnabled) {
      if ((fxAmt == null || fxAmt <= 0) && fxRate != null && fxRate > 0) {
        fxAmt = amount / fxRate;
      } else if ((fxRate == null || fxRate <= 0) &&
          fxAmt != null &&
          fxAmt > 0) {
        fxRate = amount / fxAmt;
      }
    }

    final assetSym = _type == TransactionType.invest &&
            _assetSymbolCtrl.text.trim().isNotEmpty
        ? _assetSymbolCtrl.text.trim().toUpperCase()
        : null;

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
      folderId: (_type == TransactionType.expense ||
              _type == TransactionType.invest)
          ? _folderId
          : null,
      foreignCurrency: (fxEnabled && (fxAmt ?? 0) > 0) ? _foreignCurrency : null,
      foreignAmount: (fxEnabled && (fxAmt ?? 0) > 0) ? fxAmt : null,
      exchangeRate: (fxEnabled && (fxAmt ?? 0) > 0) ? fxRate : null,
      assetSymbol: assetSym,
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
    final lavender = BentoCardColors.lavender(isDark);

    final filteredCategories = provider.categories
        .where((c) => c.kind == _categoryKindFor(_type))
        .toList();
    if (!filteredCategories.any((c) => c.id == _categoryId) &&
        filteredCategories.isNotEmpty) {
      _categoryId = filteredCategories.first.id;
    }

    final Color accentColor;
    switch (_type) {
      case TransactionType.income:
        accentColor = AppColors.incomeColor(isDark);
      case TransactionType.invest:
        accentColor = AppColors.investColor(isDark);
      case TransactionType.transfer:
        accentColor = AppColors.transferColor(isDark);
      case TransactionType.expense:
        accentColor = AppColors.expenseColor(isDark);
    }

    final quickSources =
        provider.isThai ? _quickIncomeSourcesTh : _quickIncomeSourcesEn;

    final hasSlipImage = _slipImagePath != null &&
        _slipImagePath!.isNotEmpty &&
        File(_slipImagePath!).existsSync();

    final thbVal = _parseNum(_amountCtrl.text) ?? 0;
    final fxAmtVal = _parseNum(_foreignAmountCtrl.text) ?? 0;
    final fxRateVal = _parseNum(_exchangeRateCtrl.text) ?? 0;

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
              icon: Icon(
                Icons.delete_outline_rounded,
                color: AppColors.expenseColor(isDark),
              ),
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
          // Attached Slip Preview OR compact Slip Scan bar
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
                borderRadius: BorderRadius.circular(18),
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

          // 4-Mode Bento Pill Type Switcher (Expense | Income | Invest | Transfer)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                _TypePillTab(
                  label: s.t('รายจ่าย', 'Expense'),
                  selected: _type == TransactionType.expense,
                  activeBg: AppColors.expenseColor(isDark),
                  activeFg: Colors.white,
                  onTap: () => setState(() => _type = TransactionType.expense),
                ),
                _TypePillTab(
                  label: s.income,
                  selected: _type == TransactionType.income,
                  activeBg: AppColors.incomeColor(isDark),
                  activeFg: isDark ? AppColors.darkBg : Colors.white,
                  onTap: () => setState(() => _type = TransactionType.income),
                ),
                _TypePillTab(
                  label: s.invest,
                  selected: _type == TransactionType.invest,
                  activeBg: AppColors.investColor(isDark),
                  activeFg: isDark ? AppColors.darkBg : Colors.white,
                  onTap: () => setState(() => _type = TransactionType.invest),
                ),
                _TypePillTab(
                  label: s.t('โอน', 'Transfer'),
                  selected: _type == TransactionType.transfer,
                  activeBg: AppColors.transferColor(isDark),
                  activeFg: isDark ? AppColors.darkBg : Colors.white,
                  onTap: () => setState(() => _type = TransactionType.transfer),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // THB Amount Card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: TextField(
                controller: _amountCtrl,
                onChanged: _onThbChanged,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                style: AppTheme.heroNumericStyle(
                  fontSize: 36,
                  color: accentColor,
                  letterSpacing: -1.0,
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

          // Smart Foreign Currency / FX Section (Auto-visible for Invest, optional toggle for Expense)
          if (_type == TransactionType.invest ||
              _type == TransactionType.expense) ...[
            const SizedBox(height: 12),
            if (_type == TransactionType.expense && !_showFxForExpense)
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: const Icon(Icons.currency_exchange_rounded, size: 16),
                  label: Text(
                    s.t('เพิ่มสกุลเงินต่างประเทศ (USD, JPY...)',
                        'Add foreign currency'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () {
                    setState(() {
                      _showFxForExpense = true;
                      if (_foreignCurrency == 'THB') _foreignCurrency = 'USD';
                    });
                  },
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _type == TransactionType.invest
                      ? lavender.bg
                      : (isDark
                          ? AppColors.darkSurface
                          : AppColors.lightSurface),
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(
                    color: _type == TransactionType.invest
                        ? lavender.border
                        : borderColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.currency_exchange_rounded,
                          size: 16,
                          color: _type == TransactionType.invest
                              ? lavender.ink
                              : secondaryText,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            s.t('สกุลเงิน (FX)', 'Currency (FX)'),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _type == TransactionType.invest
                                  ? lavender.ink
                                  : null,
                            ),
                          ),
                        ),
                        if (_type == TransactionType.expense)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _showFxForExpense = false;
                                _foreignCurrency = 'THB';
                                _foreignAmountCtrl.clear();
                                _exchangeRateCtrl.clear();
                              });
                            },
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: secondaryText,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _currencies.map((code) {
                          final sel = _foreignCurrency == code;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              showCheckmark: false,
                              label: Text(
                                code,
                                style: AppTheme.numericStyle.copyWith(
                                  fontSize: 12,
                                  color: sel
                                      ? (isDark
                                          ? AppColors.darkBg
                                          : Colors.white)
                                      : null,
                                ),
                              ),
                              selected: sel,
                              selectedColor: _type == TransactionType.invest
                                  ? lavender.accent
                                  : theme.colorScheme.primary,
                              onSelected: (_) {
                                setState(() {
                                  _foreignCurrency = code;
                                  if (code == 'THB') {
                                    _foreignAmountCtrl.clear();
                                    _exchangeRateCtrl.clear();
                                  }
                                });
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    if (_foreignCurrency != 'THB') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _exchangeRateCtrl,
                              onChanged: _onRateChanged,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              style: AppTheme.numericStyle
                                  .copyWith(fontSize: 15),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: s.t(
                                  'เรท (฿/$_foreignCurrency)',
                                  'Rate (฿/$_foreignCurrency)',
                                ),
                                hintText: _foreignCurrency == 'USD'
                                    ? '34.00'
                                    : (_foreignCurrency == 'JPY'
                                        ? '0.22'
                                        : '1.00'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _foreignAmountCtrl,
                              onChanged: _onForeignAmountChanged,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              style: AppTheme.numericStyle
                                  .copyWith(fontSize: 15),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: s.t(
                                  'ยอด $_foreignCurrency',
                                  '$_foreignCurrency Amt',
                                ),
                                prefixText:
                                    '${AppStrings.currencySymbol(_foreignCurrency)} ',
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (thbVal > 0 && fxAmtVal > 0) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _type == TransactionType.invest
                                ? lavender.pillBg
                                : subtleSurface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${AppStrings.formatBaht(thbVal, compact: true)} → '
                            '${AppStrings.formatForeignAmount(_foreignCurrency, fxAmtVal)} $_foreignCurrency'
                            '${fxRateVal > 0 ? ' @ ฿${_formatRateInput(fxRateVal)}' : ''}',
                            style: AppTheme.numericStyle.copyWith(
                              fontSize: 12,
                              color: _type == TransactionType.invest
                                  ? lavender.ink
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
          ],

          const SizedBox(height: 16),

          // Investment Asset / Ticker Quick Picker
          if (_type == TransactionType.invest) ...[
            Text(
              s.t('หุ้น / สินทรัพย์', 'Asset / Ticker'),
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickAssets.map((sym) {
                final sel =
                    _assetSymbolCtrl.text.trim().toUpperCase() == sym;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  selected: sel,
                  label: Text(sym, style: const TextStyle(fontSize: 12)),
                  onSelected: (_) {
                    setState(() {
                      _assetSymbolCtrl.text = sel ? '' : sym;
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _assetSymbolCtrl,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.t('ชื่อย่อหุ้น / กองทุน (เช่น VOO, NVDA)',
                    'Ticker / Asset (e.g. VOO, NVDA)'),
                prefixIcon: const Icon(Icons.show_chart_rounded, size: 19),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _quickBrokers.map((b) {
                final sel =
                    _sourceOrMerchantCtrl.text.trim().toLowerCase() ==
                        b.toLowerCase();
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  showCheckmark: false,
                  selected: sel,
                  label: Text(b, style: const TextStyle(fontSize: 12)),
                  onSelected: (_) {
                    setState(() => _sourceOrMerchantCtrl.text = sel ? '' : b);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
          ],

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
                    : (_type == TransactionType.invest
                        ? s.t('แพลตฟอร์ม / โบรกเกอร์', 'Broker / Platform')
                        : s.t('ชื่อรายการ / ร้านค้า', 'Title')),
                prefixIcon: Icon(
                  _type == TransactionType.transfer
                      ? Icons.swap_horiz_rounded
                      : (_type == TransactionType.invest
                          ? Icons.account_balance_outlined
                          : Icons.edit_outlined),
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

          // Folder Selector (supports both Trips & Investment Portfolios!)
          if (_type == TransactionType.expense ||
              _type == TransactionType.invest) ...[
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
                borderRadius: BorderRadius.circular(18),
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

class _TypePillTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color activeBg;
  final Color activeFg;
  final VoidCallback onTap;

  const _TypePillTab({
    required this.label,
    required this.selected,
    required this.activeBg,
    required this.activeFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? activeFg
                  : (isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
