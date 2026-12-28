import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../l10n/app_strings.dart';
import '../models/account_model.dart';
import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../models/goal_model.dart';
import '../models/merchant_rule_model.dart';
import '../models/pending_slip_model.dart';
import '../models/recurring_model.dart';
import '../models/transaction_model.dart';
import '../services/backup_export_service.dart';
import '../services/security_service.dart';
import '../services/slip_scanner_service.dart';

class AppProvider extends ChangeNotifier {
  final DatabaseHelper db;
  late final SlipScannerService slipScanner;
  late final BackupExportService backupService;
  final SecurityService securityService = SecurityService();
  final Uuid _uuid = const Uuid();

  AppProvider({DatabaseHelper? databaseHelper})
      : db = databaseHelper ?? DatabaseHelper.instance {
    slipScanner = SlipScannerService(db);
    backupService = BackupExportService(db);
  }

  // Core data
  List<AccountModel> accounts = [];
  List<CategoryModel> categories = [];
  List<TransactionModel> transactions = [];
  List<BudgetModel> budgets = [];
  List<GoalModel> goals = [];
  List<RecurringModel> recurrings = [];
  List<PendingSlipModel> pendingSlips = [];
  List<MerchantRuleModel> merchantRules = [];

  // UI & Preferences state
  bool isLoading = true;
  bool isScanningSlips = false;
  int scanProgressChecked = 0;
  int scanProgressTotal = 0;
  DeviceScanSummary? lastScanSummary;
  List<DeviceAlbumInfo> deviceAlbums = [];

  ThemeMode themeMode = ThemeMode.light;
  bool isThai = true;
  bool hideBalances = false;
  bool autoScanOnOpen = true;
  bool autoApproveHighConfidence = false;
  int scanLookbackDays = 90; // 0 = All Time
  List<String> ownerNameKeywords = [];
  List<String> ownAccountLast4List = [];
  DateTime selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);

  // Security state
  bool isAppLocked = false;
  bool lockEnabled = false;
  bool biometricEnabled = false;

  AppStrings get strings => AppStrings(isThai);

  Map<String, AccountModel> get accountMap =>
      {for (final a in accounts) a.id: a};

  Map<String, CategoryModel> get categoryMap =>
      {for (final c in categories) c.id: c};

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('theme_mode_v2') ?? ThemeMode.light.index;
    themeMode = ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)];
    isThai = prefs.getBool('is_thai') ?? true;
    hideBalances = prefs.getBool('hide_balances') ?? false;
    autoScanOnOpen = prefs.getBool('auto_scan_on_open') ?? true;
    autoApproveHighConfidence =
        prefs.getBool('auto_approve_high_confidence') ?? false;
    scanLookbackDays = prefs.getInt('scan_lookback_days') ?? 90;
    ownerNameKeywords = prefs.getStringList('owner_name_keywords') ?? [];
    ownAccountLast4List = prefs.getStringList('own_account_last4_list') ?? [];

    // Clear old scan cache on v4 scanner engine upgrade (after ML Kit R8 fix)
    final scannerVer = prefs.getInt('scanner_engine_version') ?? 1;
    if (scannerVer < 4) {
      await db.clearScannedAssetsHistory();
      await prefs.setInt('scanner_engine_version', 4);
    }

    lockEnabled = await securityService.isLockEnabled();
    biometricEnabled = await securityService.isBiometricEnabled();
    isAppLocked = lockEnabled;

    await reloadAll();
    await _processDueRecurrings();

    isLoading = false;
    notifyListeners();
  }

  Future<void> reloadAll() async {
    accounts = await db.getAccounts();
    categories = await db.getCategories();
    transactions = await db.getTransactions();
    budgets = await db.getBudgets();
    goals = await db.getGoals();
    recurrings = await db.getRecurrings();
    pendingSlips = await db.getPendingSlips(onlyPending: true);
    merchantRules = await db.getMerchantRules();
    notifyListeners();
  }

  // --- Preferences ---
  Future<void> setTransferProfile({
    required List<String> ownerNames,
    required List<String> accountLast4,
  }) async {
    ownerNameKeywords =
        ownerNames.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    ownAccountLast4List = accountLast4
        .map((e) => e.replaceAll(RegExp(r'[^0-9]'), ''))
        .where((e) => e.length >= 3)
        .toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('owner_name_keywords', ownerNameKeywords);
    await prefs.setStringList('own_account_last4_list', ownAccountLast4List);
    notifyListeners();
  }

  Future<void> setOwnerNameKeywords(List<String> keywords) async {
    await setTransferProfile(
      ownerNames: keywords,
      accountLast4: ownAccountLast4List,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode_v2', mode.index);
    notifyListeners();
  }

  Future<void> setLanguage(bool thai) async {
    isThai = thai;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_thai', thai);
    notifyListeners();
  }

  Future<void> toggleHideBalances() async {
    hideBalances = !hideBalances;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hide_balances', hideBalances);
    notifyListeners();
  }

  Future<void> setAutoScanSettings({
    bool? onOpen,
    bool? autoApprove,
    int? lookbackDays,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (onOpen != null) {
      autoScanOnOpen = onOpen;
      await prefs.setBool('auto_scan_on_open', onOpen);
    }
    if (autoApprove != null) {
      autoApproveHighConfidence = autoApprove;
      await prefs.setBool('auto_approve_high_confidence', autoApprove);
    }
    if (lookbackDays != null) {
      scanLookbackDays = lookbackDays;
      await prefs.setInt('scan_lookback_days', lookbackDays);
    }
    notifyListeners();
  }

  void setSelectedMonth(DateTime month) {
    selectedMonth = DateTime(month.year, month.month);
    notifyListeners();
  }

  void changeMonth(int delta) {
    selectedMonth = DateTime(selectedMonth.year, selectedMonth.month + delta);
    notifyListeners();
  }

  // --- Security ---
  void unlockApp() {
    isAppLocked = false;
    notifyListeners();
  }

  void lockAppIfEnabled() {
    if (lockEnabled) {
      isAppLocked = true;
      notifyListeners();
    }
  }

  Future<void> refreshSecurityState() async {
    lockEnabled = await securityService.isLockEnabled();
    biometricEnabled = await securityService.isBiometricEnabled();
    if (!lockEnabled) isAppLocked = false;
    notifyListeners();
  }

  // --- Financial Calculations ---
  double balanceForAccount(String accountId) {
    final acc = accountMap[accountId];
    if (acc == null) return 0;
    double bal = acc.initialBalance;
    for (final tx in transactions) {
      if (tx.type == TransactionType.income && tx.accountId == accountId) {
        bal += tx.amount;
      } else if (tx.type == TransactionType.expense && tx.accountId == accountId) {
        bal -= tx.amount;
      } else if (tx.type == TransactionType.transfer) {
        if (tx.accountId == accountId) bal -= tx.amount;
        if (tx.toAccountId == accountId) bal += tx.amount;
      }
    }
    return bal;
  }

  double get totalNetWorth {
    double total = 0;
    for (final tx in transactions) {
      if (tx.type == TransactionType.income) {
        total += tx.amount;
      } else if (tx.type == TransactionType.expense) {
        total -= tx.amount;
      }
    }
    return total;
  }

  List<TransactionModel> transactionsForMonth(DateTime month) {
    return transactions
        .where((t) => t.dateTime.year == month.year && t.dateTime.month == month.month)
        .toList();
  }

  double incomeForMonth(DateTime month) {
    return transactionsForMonth(month)
        .where((t) => t.type == TransactionType.income)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double expenseForMonth(DateTime month) {
    return transactionsForMonth(month)
        .where((t) => t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  Map<String, double> expenseByCategoryForMonth(DateTime month) {
    final map = <String, double>{};
    for (final tx in transactionsForMonth(month)) {
      if (tx.type == TransactionType.expense) {
        map[tx.categoryId] = (map[tx.categoryId] ?? 0) + tx.amount;
      }
    }
    return map;
  }

  double spentForBudget(BudgetModel budget, DateTime month) {
    if (budget.categoryId == null) return expenseForMonth(month);
    return transactionsForMonth(month)
        .where(
          (t) =>
              t.type == TransactionType.expense &&
              t.categoryId == budget.categoryId,
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  // --- Transactions CRUD ---
  Future<void> saveTransaction(TransactionModel tx) async {
    await db.upsertTransaction(tx);
    await reloadAll();
  }

  Future<void> deleteTransaction(String id) async {
    await db.deleteTransaction(id);
    await reloadAll();
  }

  // --- Accounts CRUD ---
  Future<void> saveAccount(AccountModel account) async {
    await db.upsertAccount(account);
    await reloadAll();
  }

  Future<void> deleteAccount(String id) async {
    await db.deleteAccount(id);
    await reloadAll();
  }

  // --- Categories CRUD ---
  Future<void> saveCategory(CategoryModel category) async {
    await db.upsertCategory(category);
    await reloadAll();
  }

  Future<void> deleteCategory(String id) async {
    await db.deleteCategory(id);
    await reloadAll();
  }

  // --- Budgets CRUD ---
  Future<void> saveBudget(BudgetModel budget) async {
    await db.upsertBudget(budget);
    await reloadAll();
  }

  Future<void> deleteBudget(String id) async {
    await db.deleteBudget(id);
    await reloadAll();
  }

  // --- Goals CRUD ---
  Future<void> saveGoal(GoalModel goal) async {
    await db.upsertGoal(goal);
    await reloadAll();
  }

  Future<void> contributeToGoal(GoalModel goal, double delta) async {
    final updated = goal.copyWith(
      currentAmount: (goal.currentAmount + delta).clamp(0.0, 999999999.0),
    );
    await db.upsertGoal(updated);
    await reloadAll();
  }

  Future<void> deleteGoal(String id) async {
    await db.deleteGoal(id);
    await reloadAll();
  }

  // --- Recurring CRUD & Auto-Post ---
  Future<void> saveRecurring(RecurringModel recurring) async {
    await db.upsertRecurring(recurring);
    await reloadAll();
  }

  Future<void> deleteRecurring(String id) async {
    await db.deleteRecurring(id);
    await reloadAll();
  }

  Future<void> _processDueRecurrings() async {
    final now = DateTime.now();
    bool changed = false;

    for (final rec in recurrings) {
      if (!rec.isActive || !rec.autoPost) continue;
      var cursor = rec;
      int guard = 0;
      while (!cursor.nextDueDate.isAfter(now) && guard < 12) {
        guard++;
        final tx = TransactionModel(
          id: _uuid.v4(),
          type: cursor.type,
          amount: cursor.amount,
          categoryId: cursor.categoryId,
          accountId: cursor.accountId,
          dateTime: cursor.nextDueDate,
          note: cursor.note.isEmpty ? cursor.title : '${cursor.title} — ${cursor.note}',
          merchantName: cursor.title,
          createdAt: now,
        );
        await db.upsertTransaction(tx);
        cursor = cursor.copyWith(nextDueDate: cursor.calculateNextDate());
        await db.upsertRecurring(cursor);
        changed = true;
      }
    }

    if (changed) {
      await reloadAll();
    }
  }

  // --- Merchant Rules ---
  Future<void> saveMerchantRule(MerchantRuleModel rule) async {
    await db.upsertMerchantRule(rule);
    await reloadAll();
  }

  Future<void> deleteMerchantRule(String id) async {
    await db.deleteMerchantRule(id);
    await reloadAll();
  }

  // --- Offline Auto Slip Scanner ---
  Future<void> loadDeviceAlbums() async {
    deviceAlbums = await slipScanner.listDeviceAlbums();
    notifyListeners();
  }

  Future<DeviceScanSummary> scanDeviceForSlips({
    bool forceRescan = false,
    String? targetAlbumId,
  }) async {
    if (isScanningSlips) {
      return lastScanSummary ??
          const DeviceScanSummary(
            imagesChecked: 0,
            slipsFound: 0,
            skippedAlreadyScanned: 0,
            permissionDenied: false,
            detectedSlips: [],
          );
    }

    isScanningSlips = true;
    scanProgressChecked = 0;
    scanProgressTotal = 0;
    notifyListeners();

    try {
      final summary = await slipScanner.scanDeviceForNewSlips(
        merchantRules: merchantRules,
        accounts: accounts,
        ownerNameKeywords: ownerNameKeywords,
        ownAccountLast4: ownAccountLast4List,
        lookbackDays: scanLookbackDays,
        targetAlbumId: targetAlbumId,
        forceRescan: forceRescan,
        onProgress: (checked, total) {
          scanProgressChecked = checked;
          scanProgressTotal = total;
          notifyListeners();
        },
      );
      lastScanSummary = summary;

      // Refresh album list after permission is granted
      if (!summary.permissionDenied) {
        deviceAlbums = await slipScanner.listDeviceAlbums();
      }

      // Optional Auto-Approve mode for high-confidence non-duplicate slips
      if (autoApproveHighConfidence && summary.detectedSlips.isNotEmpty) {
        for (final slip in summary.detectedSlips) {
          if (slip.amount > 0 &&
              slip.confidence >= 0.85 &&
              !slip.isPossibleDuplicate) {
            await approvePendingSlip(slip, learnMerchantRule: false);
          }
        }
      }

      await reloadAll();
      return summary;
    } catch (e) {
      final errSummary = DeviceScanSummary(
        imagesChecked: scanProgressChecked,
        slipsFound: 0,
        skippedAlreadyScanned: 0,
        permissionDenied: false,
        permissionStateLabel: 'error',
        lastError: e.toString(),
        detectedSlips: const [],
      );
      lastScanSummary = errSummary;
      notifyListeners();
      return errSummary;
    } finally {
      isScanningSlips = false;
      notifyListeners();
    }
  }

  Future<PendingSlipModel?> scanSingleSlipFile(String filePath) async {
    final slip = await slipScanner.scanSingleFile(
      filePath: filePath,
      merchantRules: merchantRules,
      accounts: accounts,
      ownerNameKeywords: ownerNameKeywords,
      ownAccountLast4: ownAccountLast4List,
      forceAccept: true,
    );
    if (slip != null) {
      await db.upsertPendingSlip(slip);
      await reloadAll();
    }
    return slip;
  }

  Future<void> updatePendingSlip(PendingSlipModel slip) async {
    await db.upsertPendingSlip(slip);
    await reloadAll();
  }

  Future<void> approvePendingSlip(
    PendingSlipModel slip, {
    bool learnMerchantRule = true,
  }) async {
    String? toAccId;
    if (slip.suggestedType == TransactionType.transfer) {
      toAccId = slip.suggestedToAccountId;
      if (toAccId == null || toAccId == slip.suggestedAccountId) {
        final alt = accounts
            .where((a) => a.id != slip.suggestedAccountId)
            .firstOrNull;
        toAccId = alt?.id;
      }
    }

    final tx = TransactionModel(
      id: _uuid.v4(),
      type: slip.suggestedType,
      amount: slip.amount,
      categoryId: slip.suggestedCategoryId,
      accountId: slip.suggestedAccountId,
      toAccountId: toAccId,
      dateTime: slip.transactionDate,
      note: slip.merchantOrRecipient ??
          (slip.suggestedType == TransactionType.transfer
              ? (slip.classificationReason ?? 'โอนระหว่างบัญชี')
              : (slip.bankName != null
                  ? 'สลิป ${slip.bankName}'
                  : 'สลิปอัตโนมัติ')),
      merchantName: slip.merchantOrRecipient,
      slipImagePath: slip.imagePath.isEmpty ? null : slip.imagePath,
      slipRefId: slip.slipRefId,
      bankCode: slip.bankCode,
      bankName: slip.bankName,
      isAutoDetected: true,
      createdAt: DateTime.now(),
    );
    await db.upsertTransaction(tx);
    await db.updatePendingSlipStatus(slip.id, SlipStatus.approved);

    // Smart Learning: only learn merchant category rules for real spending
    if (learnMerchantRule &&
        slip.suggestedType == TransactionType.expense &&
        slip.merchantOrRecipient != null &&
        slip.merchantOrRecipient!.trim().length >= 3 &&
        slip.suggestedCategoryId != 'cat_other_exp') {
      final kw = slip.merchantOrRecipient!.trim().toLowerCase();
      final exists = merchantRules.any((r) => r.keyword.toLowerCase() == kw);
      if (!exists) {
        await db.upsertMerchantRule(
          MerchantRuleModel(
            id: _uuid.v4(),
            keyword: slip.merchantOrRecipient!.trim(),
            categoryId: slip.suggestedCategoryId,
            preferredAccountId: slip.suggestedAccountId,
          ),
        );
      }
    }

    await reloadAll();
  }

  Future<int> approveAllPendingSlips() async {
    int count = 0;
    final items = List<PendingSlipModel>.from(pendingSlips);
    for (final slip in items) {
      if (slip.amount > 0 && !slip.isPossibleDuplicate) {
        await approvePendingSlip(slip, learnMerchantRule: false);
        count++;
      }
    }
    return count;
  }

  Future<void> ignorePendingSlip(PendingSlipModel slip) async {
    await db.updatePendingSlipStatus(slip.id, SlipStatus.ignored);
    await reloadAll();
  }

  Future<void> resetScannedHistory() async {
    await db.clearScannedAssetsHistory();
    notifyListeners();
  }

  // --- Demo Data & Backup ---
  Future<void> loadDemoData() async {
    await db.loadDemoData();
    await reloadAll();
  }
}
