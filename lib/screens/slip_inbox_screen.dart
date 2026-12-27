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
import '../widgets/icon_picker_helper.dart';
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
          duration: const Duration(seconds: 5),
          content: Text(
            s.t(
              'ยังไม่ได้รับสิทธิ์เข้าถึงรูปภาพ (${summary.permissionStateLabel}) กรุณาเปิดสิทธิ์ "รูปภาพและวิดีโอ"',
              'Photo permission denied (${summary.permissionStateLabel}). Please allow Photos access.',
            ),
          ),
          action: SnackBarAction(
            label: s.t('ตั้งค่า', 'Settings'),
            onPressed: () => PhotoManager.openSetting(),
          ),
        ),
      );
      return;
    }

    final errorHint =
        summary.lastError != null ? ' • Error: ${summary.lastError}' : '';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        content: Text(
          summary.slipsFound > 0
              ? s.t(
                  'พบสลิปใหม่ ${summary.slipsFound} รายการ (ตรวจ ${summary.imagesChecked} รูป, อ่าน QR ${summary.qrDecodedCount})',
                  'Found ${summary.slipsFound} slip(s) (checked ${summary.imagesChecked}, QR ${summary.qrDecodedCount})',
                )
              : s.t(
                  'ไม่พบสลิปใหม่ (อัลบั้ม ${summary.albumsFound}, ตรวจ ${summary.imagesChecked} รูป, OCR ${summary.ocrNonEmptyCount}, QR ${summary.qrDecodedCount})$errorHint',
                  'No new slips (albums ${summary.albumsFound}, checked ${summary.imagesChecked}, OCR ${summary.ocrNonEmptyCount}, QR ${summary.qrDecodedCount})$errorHint',
                ),
        ),
      ),
    );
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
          content: Text(
            s.t('สแกนสลิปเพิ่ม $added รายการแล้ว', 'Scanned $added slip(s)'),
          ),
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
    final merchantCtrl =
        TextEditingController(text: slip.merchantOrRecipient ?? '');
    var selectedType = slip.suggestedType;
    var selectedCategoryId = slip.suggestedCategoryId;
    var selectedAccountId = slip.suggestedAccountId;
    var selectedToAccountId = slip.suggestedToAccountId ??
        provider.accounts
            .where((a) => a.id != selectedAccountId)
            .firstOrNull
            ?.id;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cats = provider.categories
              .where(
                (c) =>
                    c.kind ==
                    (selectedType == TransactionType.income
                        ? CategoryKind.income
                        : CategoryKind.expense),
              )
              .toList();
          if (!cats.any((c) => c.id == selectedCategoryId) && cats.isNotEmpty) {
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
                    s.t('ตรวจสอบและแก้ไขสลิป', 'Review & Edit Slip'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<TransactionType>(
                    segments: [
                      ButtonSegment(
                        value: TransactionType.expense,
                        label: Text(s.t('ใช้เงินจริง', 'Spend')),
                      ),
                      ButtonSegment(
                        value: TransactionType.transfer,
                        label: Text(s.t('โอนบัญชีตัวเอง', 'Transfer')),
                      ),
                      ButtonSegment(
                        value: TransactionType.income,
                        label: Text(s.income),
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
                      labelText: s.t('จำนวนเงิน (บาท)', 'Amount (THB)'),
                      prefixText: '฿ ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: merchantCtrl,
                    decoration: InputDecoration(
                      labelText: s.t('ร้านค้า / ผู้รับเงิน', 'Merchant / Recipient'),
                    ),
                  ),
                  if (selectedType != TransactionType.transfer) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategoryId,
                      decoration: InputDecoration(
                        labelText: s.t('หมวดหมู่', 'Category'),
                      ),
                      items: cats
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(c.displayName(provider.isThai)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() => selectedCategoryId = v);
                        }
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: provider.accounts
                            .any((a) => a.id == selectedAccountId)
                        ? selectedAccountId
                        : (provider.accounts.isNotEmpty
                            ? provider.accounts.first.id
                            : null),
                    decoration: InputDecoration(
                      labelText: selectedType == TransactionType.transfer
                          ? s.t('จากบัญชีต้นทาง', 'From Account')
                          : s.t('บัญชี / กระเป๋าเงิน', 'Wallet / Account'),
                    ),
                    items: provider.accounts
                        .map(
                          (a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(a.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedAccountId = v);
                    },
                  ),
                  if (selectedType == TransactionType.transfer) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: provider.accounts
                              .any((a) => a.id == selectedToAccountId)
                          ? selectedToAccountId
                          : null,
                      decoration: InputDecoration(
                        labelText: s.t('ไปยังบัญชีปลายทาง', 'To Account'),
                      ),
                      items: provider.accounts
                          .where((a) => a.id != selectedAccountId)
                          .map(
                            (a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() => selectedToAccountId = v);
                        }
                      },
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
                              suggestedAccountId: selectedAccountId,
                              suggestedToAccountId:
                                  selectedType == TransactionType.transfer
                                      ? selectedToAccountId
                                      : null,
                              merchantOrRecipient:
                                  merchantCtrl.text.trim().isEmpty
                                      ? null
                                      : merchantCtrl.text.trim(),
                            );
                            await provider.approvePendingSlip(updated);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: Text(s.t('ยืนยันและบันทึก', 'Approve & Save')),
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
            TextButton.icon(
              onPressed: () async {
                final count = await provider.approveAllPendingSlips();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      s.t('บันทึกอัตโนมัติแล้ว $count รายการ',
                          'Approved $count slip(s)'),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: Text(s.t('บันทึกทั้งหมด', 'Approve All')),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
        children: [
          // Clean Minimal Scanner Control Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.t('อ่านสลิปในเครื่องอัตโนมัติ (Offline)',
                                  'On-Device Offline Slip Scanner'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.t(
                                'ML Kit OCR + ระบบครอปซูมอ่าน MiniQR ธนาคารไทย',
                                'ML Kit OCR + Enhanced MiniQR Crop Decoder',
                              ),
                              style: TextStyle(
                                color: secondaryText,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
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
                          ? s.t('กำลังอ่านสลิปที่เลือก...', 'Reading selected slips...')
                          : '${s.scanningSlips} (${provider.scanProgressChecked}/${provider.scanProgressTotal})',
                      style: TextStyle(color: secondaryText, fontSize: 12),
                    ),
                  ] else ...[
                    // Device Album Picker Chips (lets user target their exact bank slip folder!)
                    if (provider.deviceAlbums.isNotEmpty) ...[
                      Text(
                        s.t('เลือกอัลบั้มที่จะสแกน:', 'Folder to scan:'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                s.t('อัตโนมัติ (ทุกโฟลเดอร์)', 'Auto (All)'),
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
                        icon: const Icon(Icons.search_rounded, size: 18),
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
                              s.t('เลือกรูปสลิป', 'Pick Photos'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _captureCameraSlip,
                            icon: const Icon(Icons.camera_alt_outlined,
                                size: 16),
                            label: Text(
                              s.t('ถ่ายใบเสร็จ', 'Camera'),
                              style: const TextStyle(fontSize: 12),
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
                            fontSize: 12,
                            color: theme.colorScheme.onSurface,
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 30,
                              child: Text(s.t('ย้อนหลัง 30 วัน', 'Last 30d')),
                            ),
                            DropdownMenuItem(
                              value: 90,
                              child: Text(s.t('ย้อนหลัง 90 วัน', 'Last 90d')),
                            ),
                            DropdownMenuItem(
                              value: 365,
                              child: Text(s.t('ย้อนหลัง 1 ปี', 'Last 1y')),
                            ),
                            DropdownMenuItem(
                              value: 0,
                              child: Text(s.t('ทั้งหมด (ทุกช่วงเวลา)', 'All time')),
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
                            s.t('ล้างแคชแล้วสแกนซ้ำ', 'Force Rescan'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (provider.lastScanSummary != null) ...[
                    const Divider(height: 16),
                    Builder(
                      builder: (_) {
                        final sum = provider.lastScanSummary!;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (sum.permissionDenied || sum.permissionLimited)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.warning
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.warning_amber_rounded,
                                          size: 18, color: AppColors.warning),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          sum.permissionDenied
                                              ? s.t(
                                                  'ยังไม่ได้อนุญาตสิทธิ์เข้าถึงรูปภาพ กรุณากดเปิดสิทธิ์ "อนุญาตทั้งหมด"',
                                                  'Photo access denied. Tap to allow all photos.',
                                                )
                                              : s.t(
                                                  'สิทธิ์รูปภาพจำกัด (Limited) แนะนำให้เลือก "อนุญาตทั้งหมด" เพื่ออ่านสลิปทุกใบ',
                                                  'Limited photo access. Allow All Photos to read all slips.',
                                                ),
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            PhotoManager.openSetting(),
                                        child: Text(s.t('ตั้งค่า', 'Fix')),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Text(
                              s.t(
                                'ผลล่าสุด (${sum.permissionStateLabel}): อัลบั้ม ${sum.albumsFound} • ตรวจ ${sum.imagesChecked} รูป • อ่าน OCR ${sum.ocrNonEmptyCount} • อ่าน QR ${sum.qrDecodedCount} • เจอสลิป ${sum.slipsFound}',
                                'Last scan (${sum.permissionStateLabel}): ${sum.albumsFound} albums • ${sum.imagesChecked} checked • ${sum.ocrNonEmptyCount} OCR • ${sum.qrDecodedCount} QR • ${sum.slipsFound} slips',
                              ),
                              style: TextStyle(
                                  fontSize: 11.5, color: secondaryText),
                            ),
                            if (sum.lastError != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  'Error: ${sum.lastError}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.expense,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Minimal Supported Thai Banks Strip
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: SeedData.thaiBanks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final bank = SeedData.thaiBanks[i];
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: subtleSurface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    bank.shortName,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: secondaryText,
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 18),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.t(
                  'รอตรวจสอบ (${provider.pendingSlips.length})',
                  'Pending Review (${provider.pendingSlips.length})',
                ),
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              Text(
                provider.scanLookbackDays == 0
                    ? s.t('ทุกช่วงเวลา', 'All time')
                    : s.t('ย้อนหลัง ${provider.scanLookbackDays} วัน',
                        'Last ${provider.scanLookbackDays} days'),
                style: TextStyle(fontSize: 12, color: secondaryText),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (provider.pendingSlips.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 44,
                      color: secondaryText,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.t('ไม่มีสลิปค้างตรวจสอบ', 'All Caught Up'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'กด "สแกนหาสลิปใหม่ในเครื่อง" หรือ "เลือกรูปสลิป" ด้านบน และคุณสามารถกด "แชร์" สลิปจากแอปธนาคารมาที่ Money Track ได้ทันที',
                        'Tap "Scan Device for Slips" or "Pick Photos" above, or share a slip directly from your banking app into Money Track.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: secondaryText),
                    ),
                  ],
                ),
              ),
            )
          else
            ...provider.pendingSlips.map(
              (slip) => _buildSlipCard(context, provider, slip),
            ),
        ],
      ),
    );
  }

  Widget _buildSlipCard(
    BuildContext context,
    AppProvider provider,
    PendingSlipModel slip,
  ) {
    final s = provider.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final subtleSurface =
        isDark ? AppColors.darkSurfaceElevated : AppColors.lightSurfaceElevated;

    final cat = provider.categoryMap[slip.suggestedCategoryId];
    final acc = provider.accountMap[slip.suggestedAccountId];
    final toAcc = slip.suggestedToAccountId != null
        ? provider.accountMap[slip.suggestedToAccountId!]
        : null;
    final bankInfo = SeedData.bankByCode(slip.bankCode);
    final hasFile =
        slip.imagePath.isNotEmpty && File(slip.imagePath).existsSync();

    final isTransfer = slip.suggestedType == TransactionType.transfer;
    final isIncome = slip.suggestedType == TransactionType.income;
    final classColor = isTransfer
        ? AppColors.transfer
        : (isIncome ? AppColors.income : AppColors.expense);
    final classLabel = isTransfer
        ? s.t('โอนระหว่างบัญชี', 'Transfer')
        : (isIncome ? s.t('รายรับ', 'Income') : s.t('ใช้เงินจริง', 'Real Spend'));

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SlipImageViewer(
                            imagePath: slip.imagePath,
                            title: slip.bankName,
                            subtitle: slip.slipRefId,
                            rawOcrText:
                                '${slip.rawQrPayload != null ? "QR: ${slip.rawQrPayload}\n\n" : ""}${slip.rawOcrText}',
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 60,
                      height: 76,
                      decoration: BoxDecoration(
                        color: subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasFile
                          ? Image.file(File(slip.imagePath), fit: BoxFit.cover)
                          : Icon(
                              Icons.receipt_long_rounded,
                              color: secondaryText,
                              size: 26,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: classColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isTransfer
                                        ? Icons.swap_horiz_rounded
                                        : (isIncome
                                            ? Icons.south_west_rounded
                                            : Icons.shopping_bag_outlined),
                                    size: 12,
                                    color: classColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    classLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: classColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: subtleSurface,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                bankInfo?.shortName ??
                                    slip.bankName ??
                                    'SLIP',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              '${(slip.confidence * 100).round()}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: secondaryText,
                              ),
                            ),
                            if (slip.isPossibleDuplicate)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.warning.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  s.t('อาจซ้ำ', 'DUP'),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          AppStrings.formatBaht(slip.amount),
                          style: AppTheme.numericStyle.copyWith(
                            fontSize: 22,
                            color: classColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          slip.merchantOrRecipient ??
                              (isTransfer
                                  ? '${acc?.name ?? ''} → ${toAcc?.name ?? s.t('บัญชีปลายทาง', 'Target Account')}'
                                  : (slip.bankName ??
                                      s.t('รายการจากสลิป', 'Bank Slip'))),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (slip.classificationReason != null &&
                            slip.classificationReason!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            slip.classificationReason!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: classColor.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                        const SizedBox(height: 2),
                        Text(
                          '${s.formatDate(slip.transactionDate)} ${s.formatTime(slip.transactionDate)}'
                          '${slip.slipRefId != null ? ' • Ref ${slip.slipRefId!.substring(0, slip.slipRefId!.length > 10 ? 10 : slip.slipRefId!.length)}…' : ''}',
                          style: TextStyle(fontSize: 11.5, color: secondaryText),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (!isTransfer && cat != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        AppIcons.fromKey(cat.iconKey),
                        size: 14,
                        color: Color(cat.colorValue),
                      ),
                      label: Text(
                        cat.displayName(provider.isThai),
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  if (acc != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        AppIcons.fromKey(acc.iconKey),
                        size: 14,
                        color: Color(acc.colorValue),
                      ),
                      label: Text(
                        isTransfer && toAcc != null
                            ? '${acc.name} → ${toAcc.name}'
                            : acc.name,
                        style: const TextStyle(fontSize: 11.5),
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
                  TextButton.icon(
                    onPressed: () => _editSlipDialog(slip),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(s.edit),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () async {
                      if (slip.amount <= 0) {
                        _editSlipDialog(slip);
                        return;
                      }
                      await provider.approvePendingSlip(slip);
                    },
                    icon: const Icon(Icons.check_rounded, size: 17),
                    label: Text(
                      s.t('บันทึก', 'Approve'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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
