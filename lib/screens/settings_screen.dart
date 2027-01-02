import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/category_model.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/balance_mode_sheet.dart';
import '../widgets/category_editor_sheet.dart';
import '../widgets/icon_picker_helper.dart';
import 'slip_inbox_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _showManageCategories(BuildContext context) {
    final s = context.read<AppProvider>().strings;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (ctx, p, _) => DefaultTabController(
          length: 3,
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.t('หมวดหมู่', 'Categories'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => showCategoryEditorSheet(ctx),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(s.t('เพิ่ม', 'Add')),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TabBar(
                  tabs: [
                    Tab(text: s.t('รายจ่าย', 'Expense')),
                    Tab(text: s.t('รายรับ', 'Income')),
                    Tab(text: s.t('ลงทุน/ออม', 'Invest')),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _buildCategoryList(ctx, p, CategoryKind.expense),
                      _buildCategoryList(ctx, p, CategoryKind.income),
                      _buildCategoryList(ctx, p, CategoryKind.invest),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryList(
    BuildContext context,
    AppProvider p,
    CategoryKind kind,
  ) {
    final list = p.categories.where((c) => c.kind == kind).toList();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      itemCount: list.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final cat = list[i];
        final color = Color(cat.colorValue);
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.14),
            child: Icon(AppIcons.fromKey(cat.iconKey), color: color, size: 20),
          ),
          title: Text(
            cat.displayName(p.isThai),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          onTap: () => showCategoryEditorSheet(
            context,
            existing: cat,
            initialKind: kind,
          ),
          trailing: list.length > 1
              ? IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  onPressed: () => p.deleteCategory(cat.id),
                )
              : null,
        );
      },
    );
  }

  void _showPinSetupDialog(BuildContext context) {
    final provider = context.read<AppProvider>();
    final s = provider.strings;
    final pinCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.t('ตั้งรหัส PIN', 'Set PIN')),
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
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }

  void _showWidgetBudgetPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => Consumer<AppProvider>(
        builder: (ctx, p, _) {
          final s = p.strings;
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final secondaryText = isDark
              ? AppColors.darkTextSecondary
              : AppColors.lightTextSecondary;
          final activeBudgets = p.budgets.where((b) => b.isActive).toList();
          final selectedId = p.selectedWidgetBudget?.id;

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('เลือกงบประมาณบน Widget', 'Widget Budget'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.t(
                      'เลือกหมวดงบประมาณที่ต้องการให้แถบงบใน Widget แสดงผล',
                      'Choose which budget bar appears on your Home Widgets',
                    ),
                    style: TextStyle(fontSize: 12.5, color: secondaryText),
                  ),
                  const SizedBox(height: 14),
                  if (activeBudgets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: Text(
                          s.t(
                            'ยังไม่มีงบประมาณ — ไปที่แท็บ To-Do → งบประมาณ เพื่อสร้างก่อน',
                            'No budgets yet — create one in To-Do → Budgets',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: secondaryText),
                        ),
                      ),
                    )
                  else
                    ...activeBudgets.map((b) {
                      final isSelected = b.id == selectedId;
                      final cat = b.categoryId != null
                          ? p.categoryMap[b.categoryId!]
                          : null;
                      final spent = p.spentForBudget(b, p.selectedMonth);
                      final pct = b.monthlyLimit > 0
                          ? ((spent / b.monthlyLimit) * 100).round()
                          : 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            cat != null
                                ? AppIcons.fromKey(cat.iconKey)
                                : Icons.pie_chart_rounded,
                            color: isSelected
                                ? AppColors.incomeColor(isDark)
                                : secondaryText,
                          ),
                          title: Text(
                            p.budgetDisplayName(b),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${AppStrings.formatBaht(spent, hide: p.hideBalances, compact: true)} / ${AppStrings.formatBaht(b.monthlyLimit, hide: p.hideBalances, compact: true)} ($pct%)',
                            style: AppTheme.numericStyle.copyWith(
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.incomeColor(isDark),
                                )
                              : const Icon(Icons.radio_button_unchecked_rounded),
                          onTap: () async {
                            await p.setWidgetBudgetId(b.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                      );
                    }),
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

    return Scaffold(
      appBar: AppBar(title: Text(s.navSettings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // Section 1: Slips
          _SectionHeader(title: s.t('สลิป', 'Slips')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded, size: 21),
                  title: Text(s.autoSlipInbox),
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
                  secondary: const Icon(Icons.auto_mode_rounded, size: 21),
                  title: Text(s.t('สแกนเมื่อเปิดแอป', 'Scan on open')),
                  value: provider.autoScanOnOpen,
                  onChanged: (v) => provider.setAutoScanSettings(onOpen: v),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.flash_on_rounded, size: 21),
                  title: Text(s.t('จดลงบัญชีทันที', 'Auto-log slips')),
                  value: provider.autoApproveHighConfidence,
                  onChanged: (v) =>
                      provider.setAutoScanSettings(autoApprove: v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.history_rounded, size: 21),
                  title: Text(s.t('สแกนย้อนหลัง', 'Lookback')),
                  trailing: DropdownButton<int>(
                    value: [7, 14, 30, 90, 365, 0]
                            .contains(provider.scanLookbackDays)
                        ? provider.scanLookbackDays
                        : 90,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(value: 7, child: Text(s.t('7 วัน', '7d'))),
                      DropdownMenuItem(value: 14, child: Text(s.t('14 วัน', '14d'))),
                      DropdownMenuItem(value: 30, child: Text(s.t('30 วัน', '30d'))),
                      DropdownMenuItem(value: 90, child: Text(s.t('90 วัน', '90d'))),
                      DropdownMenuItem(value: 365, child: Text(s.t('1 ปี', '1y'))),
                      DropdownMenuItem(value: 0, child: Text(s.all)),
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
                  leading: const Icon(Icons.refresh_rounded, size: 21),
                  title: Text(s.t('ล้างแคชการสแกน', 'Reset scan cache')),
                  onTap: () async {
                    await provider.resetScannedHistory();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(s.t('ล้างแคชแล้ว', 'Cache cleared')),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Section 2: General
          _SectionHeader(title: s.t('ทั่วไป', 'General')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_repeat_rounded, size: 21),
                  title: Text(s.t('วันตัดรอบเดือน', 'Cycle Start Day')),
                  trailing: DropdownButton<int>(
                    value: provider.cycleStartDay,
                    underline: const SizedBox.shrink(),
                    items: List.generate(
                      28,
                      (i) => DropdownMenuItem(
                        value: i + 1,
                        child: Text(s.t('วันที่ ${i + 1}', 'Day ${i + 1}')),
                      ),
                    ),
                    onChanged: (v) {
                      if (v != null) provider.setCycleStartDay(v);
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 21,
                  ),
                  title: Text(s.t('สูตรยอดคงเหลือ', 'Balance Formula')),
                  subtitle: Text(
                    provider.balanceModeChipLabel,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showBalanceModeSheet(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.widgets_outlined, size: 21),
                  title: Text(s.t('งบประมาณบน Widget', 'Widget Budget')),
                  subtitle: Text(
                    provider.selectedWidgetBudget != null
                        ? provider.budgetDisplayName(
                            provider.selectedWidgetBudget!,
                          )
                        : s.t('ยังไม่ได้ตั้งงบประมาณ', 'No budget set'),
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkTextSecondary
                          : AppColors.lightTextSecondary,
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showWidgetBudgetPicker(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.category_outlined, size: 21),
                  title: Text(s.t('หมวดหมู่', 'Categories')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${provider.categories.length}',
                        style: TextStyle(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () => _showManageCategories(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language_rounded, size: 21),
                  title: Text(s.t('ภาษา', 'Language')),
                  trailing: SegmentedButton<bool>(
                    showSelectedIcon: false,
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
                  leading: const Icon(Icons.dark_mode_outlined, size: 21),
                  title: Text(s.t('ธีม', 'Theme')),
                  trailing: DropdownButton<ThemeMode>(
                    value: provider.themeMode,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text(s.t('ตามระบบ', 'Auto')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text(s.t('สว่าง', 'Light')),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text(s.t('มืด', 'Dark')),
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

          const SizedBox(height: 16),

          // Section 3: Security
          _SectionHeader(title: s.t('ความปลอดภัย', 'Security')),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lock_outline_rounded, size: 21),
                  title: Text(s.t('ล็อกด้วย PIN', 'PIN Lock')),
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
                    secondary: const Icon(Icons.fingerprint_rounded, size: 21),
                    title: Text(s.t('สแกนนิ้ว / ใบหน้า', 'Biometric')),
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

          const SizedBox(height: 16),

          // Section 4: Data
          _SectionHeader(title: s.t('ข้อมูล', 'Data')),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.table_chart_outlined, size: 21),
                  title: Text(s.t('ส่งออก CSV', 'Export CSV')),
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
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined, size: 21),
                  title: Text(s.t('สำรองข้อมูล JSON', 'Backup JSON')),
                  onTap: () async {
                    try {
                      await provider.backupService.exportJsonBackup();
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_rounded, size: 21),
                  title: Text(s.t('กู้คืนข้อมูล', 'Restore JSON')),
                  onTap: () async {
                    try {
                      final restored =
                          await provider.backupService.importJsonBackup();
                      if (restored) {
                        await provider.reloadAll();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(s.t('กู้คืนแล้ว', 'Restored')),
                          ),
                        );
                      }
                    } catch (e) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.science_outlined, size: 21),
                  title: Text(s.t('โหลดข้อมูลตัวอย่าง', 'Load Demo')),
                  onTap: () async {
                    await provider.loadDemoData();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(s.t('โหลดแล้ว', 'Loaded')),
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
