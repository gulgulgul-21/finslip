import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:provider/provider.dart';

import '../data/seed_data.dart';
import '../l10n/app_strings.dart';
import '../models/category_model.dart';
import '../models/pending_slip_model.dart';
import '../models/transaction_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/category_editor_sheet.dart';
import '../widgets/slip_image_viewer.dart';

class SlipInboxScreen extends StatefulWidget {
  const SlipInboxScreen({super.key});

  @override
  State<SlipInboxScreen> createState() => _SlipInboxScreenState();
}

class _SlipInboxScreenState extends State<SlipInboxScreen> {
  final _picker = ImagePicker();
  String? _selectedAlbumId;
  bool _isManualScanning = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().loadDeviceAlbums();
    });
  }

  Future<void> _runDeviceScan({bool forceRescan = false}) async {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final summary = await provider.scanDeviceForSlips(
      forceRescan: forceRescan,
      targetAlbumId: _selectedAlbumId,
    );
    if (!mounted) return;

    if (summary.permissionDenied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('กรุณาอนุญาตสิทธิ์รูปภาพ', 'Allow photo access')),
          action: SnackBarAction(
            label: s.t('ตั้งค่า', 'Settings'),
            onPressed: () => PhotoManager.openSetting(),
          ),
        ),
      );
      return;
    }

    final msg = summary.autoLoggedCount > 0
        ? s.t('เพิ่มใหม่ ${summary.autoLoggedCount} รายการ',
            'Added ${summary.autoLoggedCount} slip(s)')
        : (summary.slipsFound > 0
            ? s.t('พบ ${summary.slipsFound} รายการ',
                'Found ${summary.slipsFound} slip(s)')
            : s.t('ไม่พบสลิปใหม่', 'No new slips'));

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickManualSlips() async {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    try {
      final files = await _picker.pickMultiImage();
      if (files.isEmpty || !mounted) return;

      setState(() => _isManualScanning = true);
      int added = 0;
      for (final f in files) {
        final res = await provider.scanSingleSlipFile(f.path);
        if (res != null) added++;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('เพิ่ม $added รายการ', 'Added $added slip(s)')),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isManualScanning = false);
    }
  }

  Future<void> _captureCameraSlip() async {
    final provider = context.read<AppProvider>();
    try {
      final picked = await _picker.pickImage(source: ImageSource.camera);
      if (picked == null || !mounted) return;
      setState(() => _isManualScanning = true);
      await provider.scanSingleSlipFile(picked.path);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    } finally {
      if (mounted) setState(() => _isManualScanning = false);
    }
  }

  void _editSlipDialog(PendingSlipModel slip) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final amountCtrl = TextEditingController(
      text: slip.amount > 0 ? slip.amount.toStringAsFixed(2) : '',
    );
    final titleCtrl =
        TextEditingController(text: slip.merchantOrRecipient ?? '');
    var selectedType = slip.suggestedType;
    var selectedCategoryId = slip.suggestedCategoryId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (ctx, p, _) => StatefulBuilder(
          builder: (ctx, setModalState) {
            final desiredKind = selectedType == TransactionType.income
                ? CategoryKind.income
                : (selectedType == TransactionType.invest
                    ? CategoryKind.invest
                    : CategoryKind.expense);
            final cats =
                p.categories.where((c) => c.kind == desiredKind).toList();
            if (!cats.any((c) => c.id == selectedCategoryId) &&
                cats.isNotEmpty) {
              selectedCategoryId = cats.first.id;
            }

            return Padding(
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
                      s.t('แก้ไขสลิป', 'Edit Slip'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SegmentedButton<TransactionType>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: TransactionType.expense,
                          label: Text(s.expense,
                              style: const TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment(
                          value: TransactionType.income,
                          label: Text(s.income,
                              style: const TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment(
                          value: TransactionType.invest,
                          label: Text(s.t('ลงทุน', 'Invest'),
                              style: const TextStyle(fontSize: 12)),
                        ),
                        ButtonSegment(
                          value: TransactionType.transfer,
                          label: Text(s.t('โอน', 'Transfer'),
                              style: const TextStyle(fontSize: 12)),
                        ),
                      ],
                      selected: {selectedType},
                      onSelectionChanged: (set) =>
                          setModalState(() => selectedType = set.first),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.t('จำนวนเงิน', 'Amount'),
                        prefixText: '฿ ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: selectedType == TransactionType.income
                            ? s.t('แหล่งที่มา', 'Source')
                            : s.t('ชื่อรายการ', 'Title'),
                      ),
                    ),
                    if (selectedType != TransactionType.transfer) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: selectedCategoryId,
                              decoration: InputDecoration(
                                labelText: s.t('หมวดหมู่', 'Category'),
                              ),
                              items: cats
                                  .map(
                                    (c) => DropdownMenuItem(
                                      value: c.id,
                                      child: Text(c.displayName(p.isThai)),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) {
                                  setModalState(() => selectedCategoryId = v);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.outlined(
                            onPressed: () async {
                              final created = await showCategoryEditorSheet(
                                ctx,
                                initialKind: desiredKind,
                              );
                              if (created != null) {
                                setModalState(
                                    () => selectedCategoryId = created.id);
                              }
                            },
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(s.cancel),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton(
                            onPressed: () async {
                              final amt = double.tryParse(
                                    amountCtrl.text.replaceAll(',', '').trim(),
                                  ) ??
                                  slip.amount;
                              final updated = slip.copyWith(
                                amount: amt,
                                suggestedType: selectedType,
                                suggestedCategoryId: selectedCategoryId,
                                merchantOrRecipient:
                                    titleCtrl.text.trim().isEmpty
                                        ? null
                                        : titleCtrl.text.trim(),
                              );
                              await provider.approvePendingSlip(
                                updated,
                                learnMerchantRule: false,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: Text(s.save),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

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

    return Scaffold(
      appBar: AppBar(
        title: Text(s.autoSlipInbox),
        actions: [
          if (provider.pendingSlips.isNotEmpty)
            TextButton(
              onPressed: () async {
                final count = await provider.approveAllPendingSlips();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(s.t('บันทึกแล้ว $count รายการ',
                        'Saved $count slip(s)')),
                  ),
                );
              },
              child: Text(s.t('บันทึกทั้งหมด', 'Save All')),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (provider.isScanningSlips || _isManualScanning) ...[
                    LinearProgressIndicator(
                      value: provider.isScanningSlips &&
                              provider.scanProgressTotal > 0
                          ? provider.scanProgressChecked /
                              provider.scanProgressTotal
                          : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isManualScanning
                          ? s.t('กำลังอ่าน...', 'Scanning...')
                          : '${s.scanningSlips} (${provider.scanProgressChecked}/${provider.scanProgressTotal})',
                      style: TextStyle(color: secondaryText, fontSize: 12),
                    ),
                  ] else ...[
                    if (provider.deviceAlbums.isNotEmpty) ...[
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                s.all,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              selected: _selectedAlbumId == null,
                              onSelected: (_) =>
                                  setState(() => _selectedAlbumId = null),
                            ),
                            const SizedBox(width: 6),
                            ...provider.deviceAlbums.take(12).map((alb) {
                              final selected = _selectedAlbumId == alb.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${alb.name} (${alb.assetCount})',
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  selected: selected,
                                  onSelected: (_) =>
                                      setState(() => _selectedAlbumId = alb.id),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _runDeviceScan(forceRescan: false),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        icon: const Icon(Icons.qr_code_scanner_rounded,
                            size: 18),
                        label: Text(
                          s.scanDeviceSlips,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickManualSlips,
                            icon: const Icon(Icons.photo_library_outlined,
                                size: 16),
                            label: Text(
                              s.t('เลือกรูป', 'Photos'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _captureCameraSlip,
                            icon:
                                const Icon(Icons.camera_alt_outlined, size: 16),
                            label: Text(
                              s.t('กล้อง', 'Camera'),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        DropdownButton<int>(
                          value: [30, 90, 365, 0]
                                  .contains(provider.scanLookbackDays)
                              ? provider.scanLookbackDays
                              : 90,
                          underline: const SizedBox.shrink(),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.onSurface,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 30,
                              child: Text(s.t('30 วัน', '30d')),
                            ),
                            DropdownMenuItem(
                              value: 90,
                              child: Text(s.t('90 วัน', '90d')),
                            ),
                            DropdownMenuItem(
                              value: 365,
                              child: Text(s.t('1 ปี', '1y')),
                            ),
                            DropdownMenuItem(
                              value: 0,
                              child: Text(s.all),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              provider.setAutoScanSettings(lookbackDays: v);
                            }
                          },
                        ),
                        TextButton.icon(
                          onPressed: () => _runDeviceScan(forceRescan: true),
                          icon: const Icon(Icons.refresh_rounded, size: 15),
                          label: Text(
                            s.t('สแกนซ้ำ', 'Rescan'),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (provider.lastScanSummary != null &&
                      (provider.lastScanSummary!.permissionDenied ||
                          provider.lastScanSummary!.permissionLimited)) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              size: 18, color: AppColors.warning),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.t('เปิดสิทธิ์รูปภาพทั้งหมด',
                                  'Allow all photos access'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: () => PhotoManager.openSetting(),
                            child: Text(s.t('ตั้งค่า', 'Fix')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          if (provider.pendingSlips.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 36,
                      color: secondaryText,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.t('ไม่มีสลิปค้าง', 'All caught up'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...provider.pendingSlips.map(
              (slip) => _buildSlipCard(context, provider, slip, subtleSurface,
                  secondaryText),
            ),
        ],
      ),
    );
  }

  Widget _buildSlipCard(
    BuildContext context,
    AppProvider provider,
    PendingSlipModel slip,
    Color subtleSurface,
    Color secondaryText,
  ) {
    final s = provider.strings;
    final bankInfo = SeedData.bankByCode(slip.bankCode);
    final shortBank = bankInfo?.shortName ?? slip.bankName;
    final hasFile =
        slip.imagePath.isNotEmpty && File(slip.imagePath).existsSync();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SlipImageViewer(
                            imagePath: slip.imagePath,
                            title: shortBank,
                            subtitle: slip.slipRefId,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 52,
                      height: 66,
                      decoration: BoxDecoration(
                        color: subtleSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasFile
                          ? Image.file(File(slip.imagePath), fit: BoxFit.cover)
                          : Icon(
                              Icons.receipt_long_rounded,
                              color: secondaryText,
                              size: 24,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.formatBaht(slip.amount),
                          style: AppTheme.numericStyle.copyWith(fontSize: 22),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (shortBank != null && shortBank.isNotEmpty)
                              shortBank,
                            '${s.formatDate(slip.transactionDate)} ${s.formatTime(slip.transactionDate)}',
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: secondaryText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton(
                    onPressed: () => provider.ignorePendingSlip(slip),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.expense,
                    ),
                    child: Text(s.t('ข้าม', 'Ignore')),
                  ),
                  TextButton(
                    onPressed: () => _editSlipDialog(slip),
                    child: Text(s.edit),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () async {
                      if (slip.amount <= 0) {
                        _editSlipDialog(slip);
                        return;
                      }
                      await provider.approvePendingSlip(
                        slip,
                        learnMerchantRule: false,
                      );
                    },
                    child: Text(s.save),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
