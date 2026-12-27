import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/merchant_rule_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/icon_picker_helper.dart';
import 'slip_inbox_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _showManageWallets(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (ctx, p, _) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.wallets,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: () => _showAddOrEditWalletDialog(ctx),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(s.add),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: p.accounts.length,
                    itemBuilder: (_, i) {
                      final acc = p.accounts[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              Color(acc.colorValue).withValues(alpha: 0.14),
                          child: Icon(
                            AppIcons.fromKey(acc.iconKey),
                            color: Color(acc.colorValue),
                            size: 20,
                          ),
                        ),
                        title: Text(acc.name),
                        subtitle: Text(
                          acc.accountLast4 != null &&
                                  acc.accountLast4!.isNotEmpty
                              ? '${acc.type.name} • เลขท้าย ${acc.accountLast4}'
                              : '${acc.type.name} • ${s.t('แตะเพื่อใส่เลขบัญชี 4 หลักท้าย', 'Tap to set last 4 digits')}',
                        ),
                        onTap: () => _showAddOrEditWalletDialog(ctx, existing: acc),
                        trailing: p.accounts.length > 1
                            ? IconButton(
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 19),
                                onPressed: () => p.deleteAccount(acc.id),
                              )
                            : null,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddOrEditWalletDialog(BuildContext context, {AccountModel? existing}) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final last4Ctrl = TextEditingController(text: existing?.accountLast4 ?? '');
    final initCtrl = TextEditingController(
      text: existing != null ? existing.initialBalance.toStringAsFixed(0) : '0',
    );
    var type = existing?.type ?? AccountType.bank;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            existing == null
                ? s.t('เพิ่มกระเป๋าเงิน/บัญชีใหม่', 'New Wallet / Account')
                : s.t('แก้ไขบัญชี', 'Edit Account'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('ชื่อบัญชี (เช่น K PLUS, บัตร KTC)', 'Name'),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: last4Ctrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  decoration: InputDecoration(
                    labelText: s.t(
                      'เลขบัญชี 4 หลักท้าย (ใช้แยกโอนเข้าบัญชีตัวเอง)',
                      'Last 4 Digits (for auto Transfer detection)',
                    ),
                    hintText: '1234',
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<AccountType>(
                  initialValue: type,
                  decoration: InputDecoration(labelText: s.t('ประเภท', 'Type')),
                  items: AccountType.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.name)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => type = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: initCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('ยอดเงินตั้งต้น (บาท)', 'Initial Balance'),
                    prefixText: '฿ ',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final bal = double.tryParse(
                        initCtrl.text.replaceAll(',', '').trim()) ??
                    0;
                final cleanLast4 =
                    last4Ctrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                await provider.saveAccount(
                  existing != null
                      ? existing.copyWith(
                          name: nameCtrl.text.trim(),
                          type: type,
                          accountLast4: cleanLast4.isEmpty ? null : cleanLast4,
                          initialBalance: bal,
                        )
                      : AccountModel(
                          id: const Uuid().v4(),
                          name: nameCtrl.text.trim(),
                          type: type,
                          accountLast4: cleanLast4.isEmpty ? null : cleanLast4,
                          iconKey: type == AccountType.creditCard
                              ? 'credit_card'
                              : (type == AccountType.cash ? 'cash' : 'bank'),
                          colorValue: 0xFF18181B,
                          initialBalance: bal,
                          sortOrder: provider.accounts.length,
                        ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  void _showOwnerProfileDialog(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final ctrl = TextEditingController(
      text: provider.ownerNameKeywords.join(', '),
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          s.t('ชื่อเจ้าของบัญชี (แยกโอนเงินตัวเอง)', 'Owner Name (Transfer Detector)'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.t(
                'ใส่ชื่อของคุณ (คั่นด้วยเครื่องหมาย , เช่น Somchai, สมชาย) เพื่อให้ระบบรู้ทันทีเมื่อสลิปเป็นการโอนเข้าบัญชีตัวเอง',
                'Enter your name(s) separated by commas (e.g., Somchai, S. Jaidee) so self-transfers are detected automatically.',
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: InputDecoration(
                hintText: s.t('เช่น Somchai, สมชาย', 'e.g. Somchai, Jaidee'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () async {
              final parts = ctrl.text.split(',');
              await provider.setOwnerNameKeywords(parts);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }

  void _showManageMerchantRules(BuildContext context) {
    final s = context.read<AppProvider>().strings;
    final kwCtrl = TextEditingController();
    String catId = 'cat_food';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (ctx, p, _) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.t('กฎจัดหมวดหมู่สลิปอัจฉริยะ', 'Smart Auto-Category Rules'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.t(
                    'เมื่อสลิปมีคำเหล่านี้ ระบบจะเลือกหมวดหมู่ให้อัตโนมัติทันที',
                    'Slips containing these keywords are auto-categorized offline.',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                StatefulBuilder(
                  builder: (_, setRowState) {
                    final expenseCats = p.categories
                        .where((c) => c.kind == CategoryKind.expense)
                        .toList();
                    return Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: kwCtrl,
                            decoration: InputDecoration(
                              hintText: s.t('คำค้น (เช่น Grab)', 'Keyword'),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: catId,
                            isDense: true,
                            items: expenseCats
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Text(
                                      c.displayName(p.isThai),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) setRowState(() => catId = v);
                            },
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle_rounded,
                              color: AppColors.primary),
                          onPressed: () async {
                            if (kwCtrl.text.trim().isEmpty) return;
                            await p.saveMerchantRule(
                              MerchantRuleModel(
                                id: const Uuid().v4(),
                                keyword: kwCtrl.text.trim(),
                                categoryId: catId,
                              ),
                            );
                            kwCtrl.clear();
                          },
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: p.merchantRules.length,
                    itemBuilder: (_, i) {
                      final r = p.merchantRules[i];
                      final cat = p.categoryMap[r.categoryId];
                      return ListTile(
                        dense: true,
                        title: Text(
                          r.keyword,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(cat?.displayName(p.isThai) ?? r.categoryId),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 18),
                          onPressed: () => p.deleteMerchantRule(r.id),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPinSetupDialog(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final pinCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('ตั้งรหัสผ่าน PIN 4 หลัก', 'Set 4-Digit App PIN')),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          maxLength: 4,
          obscureText: true,
          decoration: const InputDecoration(hintText: '••••'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () async {
              final pin = pinCtrl.text.trim();
              if (pin.length != 4) return;
              await provider.securityService.setPin(pin);
              await provider.refreshSecurityState();
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(s.t('เปิดใช้งานล็อกแอปแล้ว', 'App lock enabled')),
                  ),
                );
              }
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;

    return Scaffold(
      appBar: AppBar(title: Text(s.navSettings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // Section 1: Auto Slip Scanner
          _SectionHeader(
            title: s.t('ระบบอ่านสลิปอัตโนมัติ (Offline 100%)',
                'Offline Auto Slip Scanner'),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded,
                      color: AppColors.primary),
                  title: Text(s.autoSlipInbox),
                  subtitle: Text(
                    s.t(
                      'รอตรวจสอบ ${provider.pendingSlips.length} รายการ',
                      '${provider.pendingSlips.length} pending slip(s)',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const SlipInboxScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.auto_mode_rounded),
                  title: Text(s.t('สแกนสลิปอัตโนมัติเมื่อเปิดแอป',
                      'Auto-scan slips on app open')),
                  subtitle: Text(
                    s.t('ตรวจจับรูปสลิปใหม่จากโฟลเดอร์ธนาคารอัตโนมัติ',
                        'Detect new bank slips from gallery folders'),
                  ),
                  value: provider.autoScanOnOpen,
                  onChanged: (v) => provider.setAutoScanSettings(onOpen: v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.flash_on_rounded),
                  title: Text(s.t('บันทึกอัตโนมัติเมื่อความแม่นยำสูง (≥85%)',
                      'Auto-approve high confidence slips (≥85%)')),
                  subtitle: Text(
                    s.t('ข้ามขั้นตอนกดยืนยันสำหรับสลิปที่มี MiniQR ชัดเจน',
                        'Skip review queue for verified non-duplicate slips'),
                  ),
                  value: provider.autoApproveHighConfidence,
                  onChanged: (v) =>
                      provider.setAutoScanSettings(autoApprove: v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: Text(s.t('ช่วงเวลาย้อนหลังในการสแกน', 'Scan Lookback')),
                  trailing: DropdownButton<int>(
                    value: [7, 14, 30, 90, 365, 0]
                            .contains(provider.scanLookbackDays)
                        ? provider.scanLookbackDays
                        : 90,
                    underline: const SizedBox.shrink(),
                    items: [
                      const DropdownMenuItem(value: 7, child: Text('7 วัน / days')),
                      const DropdownMenuItem(value: 14, child: Text('14 วัน / days')),
                      const DropdownMenuItem(value: 30, child: Text('30 วัน / days')),
                      const DropdownMenuItem(value: 90, child: Text('90 วัน / days')),
                      const DropdownMenuItem(value: 365, child: Text('1 ปี / year')),
                      DropdownMenuItem(
                        value: 0,
                        child: Text(s.t('ทั้งหมด', 'All time')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        provider.setAutoScanSettings(lookbackDays: v);
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.swap_horiz_rounded),
                  title: Text(s.t('จำแนกโอนเงินตัวเอง vs ใช้เงินจริง',
                      'Transfer vs Real Spend Setup')),
                  subtitle: Text(
                    provider.ownerNameKeywords.isEmpty
                        ? s.t('แตะเพื่อระบุชื่อเจ้าของบัญชี (หรือใส่เลขท้าย 4 หลักในเมนูบัญชี)',
                            'Set owner name(s) or last 4 digits on wallets')
                        : provider.ownerNameKeywords.join(', '),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showOwnerProfileDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_fix_high_rounded),
                  title: Text(s.t('กฎจัดหมวดหมู่ร้านค้าอัตโนมัติ',
                      'Smart Merchant Category Rules')),
                  subtitle: Text('${provider.merchantRules.length} rules'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showManageMerchantRules(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.refresh_rounded),
                  title: Text(s.t('รีเซ็ตประวัติการสแกนรูปภาพ',
                      'Reset Scanned Photos Cache')),
                  subtitle: Text(
                    s.t('อนุญาตให้สแกนรูปเก่าในเครื่องซ้ำอีกครั้ง',
                        'Allow re-scanning previously inspected gallery images'),
                  ),
                  onTap: () async {
                    await provider.resetScannedHistory();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(s.t('รีเซ็ตแคชการสแกนแล้ว',
                            'Scan cache cleared')),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Section 2: Wallets & Appearance
          _SectionHeader(
            title: s.t('บัญชี ธีม และภาษา', 'Accounts, Theme & Language'),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined),
                  title: Text(s.t('จัดการกระเป๋าเงิน & บัญชีธนาคาร',
                      'Manage Wallets & Bank Accounts')),
                  subtitle: Text('${provider.accounts.length} accounts'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showManageWallets(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language_rounded),
                  title: Text(s.t('ภาษา / Language', 'Language / ภาษา')),
                  trailing: SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('ไทย')),
                      ButtonSegment(value: false, label: Text('EN')),
                    ],
                    selected: {provider.isThai},
                    onSelectionChanged: (set) => provider.setLanguage(set.first),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined),
                  title: Text(s.t('ธีมการแสดงผล', 'Theme Mode')),
                  trailing: DropdownButton<ThemeMode>(
                    value: provider.themeMode,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text(s.t('สว่าง Minimal', 'Light Minimal')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text(s.t('มืด Minimal', 'Dark Minimal')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text(s.t('ตามระบบ', 'System')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) provider.setThemeMode(v);
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Section 3: Security
          _SectionHeader(
            title: s.t('ความปลอดภัยและความเป็นส่วนตัว', 'Security & Privacy'),
          ),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded),
                  title: Text(s.t('ล็อกแอปด้วยรหัส PIN', 'PIN App Lock')),
                  value: provider.lockEnabled,
                  onChanged: (enable) async {
                    if (enable) {
                      _showPinSetupDialog(context);
                    } else {
                      await provider.securityService.disableLock();
                      await provider.refreshSecurityState();
                    }
                  },
                ),
                if (provider.lockEnabled) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: Text(s.t('ปลดล็อกด้วยลายนิ้วมือ / ใบหน้า',
                        'Biometric Unlock')),
                    value: provider.biometricEnabled,
                    onChanged: (v) async {
                      await provider.securityService.setBiometricEnabled(v);
                      await provider.refreshSecurityState();
                    },
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Section 4: Data, Export & Backup
          _SectionHeader(
            title: s.t('ส่งออกและสำรองข้อมูล (Offline)', 'Export & Local Backup'),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined,
                      color: AppColors.income),
                  title: Text(s.t('ส่งออกไฟล์ CSV (รองรับ Excel ภาษาไทย)',
                      'Export CSV (Excel Thai Ready)')),
                  subtitle: Text(
                    s.t('ส่งออกรายการทั้งหมด ${provider.transactions.length} รายการ',
                        'Export all ${provider.transactions.length} transactions'),
                  ),
                  onTap: () async {
                    try {
                      await provider.backupService.exportTransactionsCsv(
                        transactions: provider.transactions,
                        categoryMap: provider.categoryMap,
                        accountMap: provider.accountMap,
                      );
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Export error: $e')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined,
                      color: AppColors.indigo),
                  title: Text(
                      s.t('สำรองข้อมูลทั้งหมด (JSON)', 'Export Full JSON Backup')),
                  onTap: () async {
                    try {
                      await provider.backupService.exportJsonBackup();
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Backup error: $e')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_rounded,
                      color: AppColors.gold),
                  title: Text(s.t('กู้คืนข้อมูลจากไฟล์ Backup JSON',
                      'Restore from JSON Backup')),
                  onTap: () async {
                    try {
                      final restored =
                          await provider.backupService.importJsonBackup();
                      if (restored) {
                        await provider.reloadAll();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(s.t('กู้คืนข้อมูลสำเร็จแล้ว!',
                                'Backup restored successfully!')),
                          ),
                        );
                      }
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            s.t('ไฟล์ Backup ไม่ถูกต้อง: $e',
                                'Invalid backup file: $e'),
                          ),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: Text(s.t('โหลดข้อมูลตัวอย่าง (Demo Data)',
                      'Load Sample Demo Data')),
                  subtitle: Text(
                    s.t('เพิ่มรายการ งบประมาณ เป้าหมาย และสลิปตัวอย่าง',
                        'Adds sample transactions, budgets, goals & slips'),
                  ),
                  onTap: () async {
                    await provider.loadDemoData();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          s.t('โหลดข้อมูลตัวอย่างเรียบร้อยแล้ว',
                              'Demo data loaded'),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: isDark
              ? AppColors.darkTextSecondary
              : AppColors.lightTextSecondary,
        ),
      ),
    );
  }
}
