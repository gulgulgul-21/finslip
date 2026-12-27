import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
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

  Future<void> _runDeviceScan() async {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final summary = await provider.scanDeviceForSlips();
    if (!mounted) return;

    if (summary.permissionDenied) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'กรุณาอนุญาตสิทธิ์เข้าถึงรูปภาพเพื่อให้แอปอ่านสลิปในเครื่องอัตโนมัติ',
              'Please allow photo library access to auto-scan slips.',
            ),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          summary.slipsFound > 0
              ? s.t(
                  'พบสลิปใหม่ ${summary.slipsFound} รายการ (ตรวจ ${summary.imagesChecked} รูป)',
                  'Found ${summary.slipsFound} new slip(s) (checked ${summary.imagesChecked} photos)',
                )
              : s.t(
                  'ไม่พบสลิปใหม่ (ตรวจ ${summary.imagesChecked} รูป, ข้ามที่เคยสแกน ${summary.skippedAlreadyScanned} รูป)',
                  'No new slips found (checked ${summary.imagesChecked}, skipped ${summary.skippedAlreadyScanned})',
                ),
        ),
      ),
    );
  }

  Future<void> _pickManualSlips() async {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final files = await _picker.pickMultiImage();
    if (files.isEmpty || !mounted) return;

    int added = 0;
    for (final f in files) {
      final res = await provider.scanSingleSlipFile(f.path);
      if (res != null) added++;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t('สแกนสลิปเพิ่ม $added รายการแล้ว', 'Scanned $added slip(s) offline'),
        ),
      ),
    );
  }

  Future<void> _captureCameraSlip() async {
    final provider = context.read<AppProvider>();
    final picked = await _picker.pickImage(source: ImageSource.camera);
    if (picked == null || !mounted) return;
    await provider.scanSingleSlipFile(picked.path);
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
                    s.t('แก้ไขข้อมูลสลิปก่อนบันทึก', 'Review & Edit Slip'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<TransactionType>(
                    segments: [
                      ButtonSegment(
                        value: TransactionType.expense,
                        label: Text(s.expense),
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
                      if (v != null) setModalState(() => selectedCategoryId = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: provider.accounts
                            .any((a) => a.id == selectedAccountId)
                        ? selectedAccountId
                        : (provider.accounts.isNotEmpty
                            ? provider.accounts.first.id
                            : null),
                    decoration: InputDecoration(
                      labelText: s.t('บัญชี / กระเป๋าเงิน', 'Wallet / Account'),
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // Offline Scanner Control Hero Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: isDark
                  ? AppColors.heroDarkGradient
                  : AppColors.heroLightGradient,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.qr_code_scanner_rounded,
                        color: AppColors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t('อ่านสลิปในเครื่องอัตโนมัติ 100% Offline',
                                '100% Offline On-Device Slip Engine'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.t(
                              'รองรับ ML Kit OCR + PromptPay MiniQR ข้อมูลไม่ออกนอกเครื่อง',
                              'ML Kit OCR + PromptPay MiniQR • Zero cloud upload',
                            ),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (provider.isScanningSlips) ...[
                  LinearProgressIndicator(
                    value: provider.scanProgressTotal > 0
                        ? provider.scanProgressChecked /
                            provider.scanProgressTotal
                        : null,
                    borderRadius: BorderRadius.circular(8),
                    color: AppColors.primary,
                    backgroundColor: Colors.white12,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${s.scanningSlips} (${provider.scanProgressChecked}/${provider.scanProgressTotal})',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ] else ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _runDeviceScan,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: const Color(0xFF042F2E),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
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
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.photo_library_outlined,
                              size: 16),
                          label: Text(
                            s.t('เลือกรูปสลิปเอง', 'Pick Photos'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _captureCameraSlip,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: Text(
                            s.t('ถ่ายใบเสร็จ', 'Camera'),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Supported Thai Banks Strip
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: SeedData.thaiBanks.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final bank = SeedData.thaiBanks[i];
                final color = Color(bank.colorValue);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    bank.shortName,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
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
                s.t('ย้อนหลัง ${provider.scanLookbackDays} วัน',
                    'Last ${provider.scanLookbackDays} days'),
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                ),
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
                      Icons.verified_rounded,
                      size: 48,
                      color: AppColors.primary.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.t('ไม่มีสลิปค้างตรวจสอบ', 'All Caught Up!'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'กดปุ่มด้านบนเพื่อสแกนหาสลิปใหม่จากโฟลเดอร์ธนาคารในเครื่อง หรือแชร์สลิปจากแอปธนาคารมาที่ FinSlip ได้ทันที',
                        'Tap above to scan bank slip folders on your device, or share a slip directly from your banking app into FinSlip.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                      ),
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
    final cat = provider.categoryMap[slip.suggestedCategoryId];
    final acc = provider.accountMap[slip.suggestedAccountId];
    final bankInfo = SeedData.bankByCode(slip.bankCode);
    final bankColor = Color(bankInfo?.colorValue ?? 0xFF10B981);
    final hasFile =
        slip.imagePath.isNotEmpty && File(slip.imagePath).existsSync();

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
                            rawOcrText: slip.rawOcrText,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 60,
                      height: 76,
                      decoration: BoxDecoration(
                        color: bankColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: bankColor.withValues(alpha: 0.35),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasFile
                          ? Image.file(File(slip.imagePath), fit: BoxFit.cover)
                          : Icon(
                              Icons.receipt_long_rounded,
                              color: bankColor,
                              size: 28,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: bankColor.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                bankInfo?.shortName ??
                                    slip.bankName ??
                                    'SLIP',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: bankColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${(slip.confidence * 100).round()}%',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            if (slip.isPossibleDuplicate) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.warning.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  s.t('อาจซ้ำ', 'DUP'),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          AppStrings.formatBaht(slip.amount),
                          style: AppTheme.numericStyle.copyWith(
                            fontSize: 22,
                            color: slip.suggestedType == TransactionType.income
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          slip.merchantOrRecipient ??
                              slip.bankName ??
                              s.t('รายการจากสลิป', 'Bank Slip'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${s.formatDate(slip.transactionDate)} ${s.formatTime(slip.transactionDate)}'
                          '${slip.slipRefId != null ? ' • Ref ${slip.slipRefId!.substring(0, slip.slipRefId!.length > 10 ? 10 : slip.slipRefId!.length)}…' : ''}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? AppColors.darkTextSecondary
                                : AppColors.lightTextSecondary,
                          ),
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
                  if (cat != null)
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
                        acc.name,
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
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: const Color(0xFF042F2E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      s.t('ยืนยันบันทึก', 'Approve'),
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
