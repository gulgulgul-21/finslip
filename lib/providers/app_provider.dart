import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../l10n/app_strings.dart';
import '../models/account_model.dart';
import '../models/bill_todo_model.dart';
import '../models/budget_model.dart';
import '../models/category_model.dart';
import '../models/folder_model.dart';
import '../models/goal_model.dart';
import '../models/merchant_rule_model.dart';
import '../models/pending_slip_model.dart';
import '../models/recurring_model.dart';
import '../models/transaction_model.dart';
import '../services/backup_export_service.dart';
import '../services/home_widget_service.dart';
import '../services/security_service.dart';
import '../services/slip_scanner_service.dart';

enum BalanceScope {
  cycle,
  allTime,
}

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
  List<ExpenseFolderModel> folders = [];
  List<BillTodoModel> billTodos = [];
  List<BillTodoPaymentModel> billTodoPayments = [];

  // UI & Preferences state
  bool isLoading = true;
  bool isScanningSlips = false;
  int scanProgressChecked = 0;
  int scanProgressTotal = 0;
  DeviceScanSummary? lastScanSummary;
  List<DeviceAlbumInfo> deviceAlbums = [];

  ThemeMode themeMode = ThemeMode.system;
  bool isThai = true;
  bool hideBalances = false;
  bool autoScanOnOpen = true;

  /// MeowJot-style Zero-Friction Auto-Log:
  /// Enabled by default (`true`) so detected non-duplicate bank slips are logged
  /// straight into the main ledger without forcing manual 1-by-1 approval.
  bool autoApproveHighConfidence = true;
  int scanLookbackDays = 90; // 0 = All Time
  int cycleStartDay = 1; // 1..28 (Custom Payday Month Start Date)

  /// Customizable Net Balance formula (synced 100% between HomeScreen & all Android Widgets).
  /// Defaults to Payday Cycle cash remaining (`Income - Expense - Invest` for selected cycle).
  BalanceScope balanceScope = BalanceScope.cycle;
  bool deductInvestFromBalance = true;

  /// Optional pinned BudgetModel.id to display on Android Home Widgets (null = Overall Budget).
  String? widgetBudgetId;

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

  /// Parses `#tag1 #tag2` or `tag1, tag2` into clean unique tag tokens (without leading `#`).
  static List<String> parseTags(String raw) {
    if (raw.trim().isEmpty) return const [];
    final tokens = raw
        .split(RegExp(r'[\s,;]+'))
        .map((t) => t.trim().replaceFirst(RegExp(r'^#+'), ''))
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    return tokens;
  }

  /// Formats a list of tag names into normalized `#tag1 #tag2` storage format.
  static String encodeTags(List<String> tags) {
    final cleaned = tags
        .map((t) => t.trim().replaceFirst(RegExp(r'^#+'), ''))
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
    return cleaned.map((t) => '#$t').join(' ');
  }

  /// All distinct `#tags` currently used across transactions.
  List<String> get allUsedTags {
    final set = <String>{};
    for (final tx in transactions) {
      set.addAll(parseTags(tx.tags));
    }
    final list = set.toList()..sort();
    return list;
  }

  /// Distinct bank codes found in user's transactions (for MeowJot-style bank filter chips).
  List<String> get detectedBankCodes {
    final set = <String>{};
    for (final tx in transactions) {
      if (tx.bankCode != null && tx.bankCode!.isNotEmpty) {
        set.add(tx.bankCode!);
      }
    }
    return set.toList();
  }

  Future<void> initialize() async {
    isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final themeIndex = prefs.getInt('theme_mode_v3') ?? ThemeMode.system.index;
    themeMode =
        ThemeMode.values[themeIndex.clamp(0, ThemeMode.values.length - 1)];
    isThai = prefs.getBool('is_thai') ?? true;
    hideBalances = prefs.getBool('hide_balances') ?? false;
    autoScanOnOpen = prefs.getBool('auto_scan_on_open') ?? true;
    // v2.0 defaults to Zero-Friction Auto-Log (true) like MeowJot
    autoApproveHighConfidence =
        prefs.getBool('auto_log_slips_directly_v2') ?? true;
    scanLookbackDays = prefs.getInt('scan_lookback_days') ?? 90;
    cycleStartDay = (prefs.getInt('cycle_start_day') ?? 1).clamp(1, 28);
    final scopeIdx =
        prefs.getInt('balance_scope_v1') ?? BalanceScope.cycle.index;
    balanceScope = BalanceScope
        .values[scopeIdx.clamp(0, BalanceScope.values.length - 1)];
    deductInvestFromBalance =
        prefs.getBool('deduct_invest_from_balance_v1') ?? true;
    widgetBudgetId = prefs.getString('widget_budget_id_v1');
    ownerNameKeywords = prefs.getStringList('owner_name_keywords') ?? [];
    ownAccountLast4List = prefs.getStringList('own_account_last4_list') ?? [];

    // Align initial selectedMonth with custom payday cycle
    final now = DateTime.now();
    if (cycleStartDay > 1 && now.day < cycleStartDay) {
      selectedMonth = DateTime(now.year, now.month - 1);
    } else {
      selectedMonth = DateTime(now.year, now.month);
    }

    // Clear old scan cache on v5 upgrade, or non-slip cache on v6 (Dime! FX slip support)
    final scannerVer = prefs.getInt('scanner_engine_version') ?? 1;
    if (scannerVer < 5) {
      await db.clearScannedAssetsHistory();
      await prefs.setInt('scanner_engine_version', 6);
    } else if (scannerVer < 6) {
      await db.clearNonSlipScannedAssets();
      await prefs.setInt('scanner_engine_version', 6);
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
    folders = await db.getFolders();
    billTodos = await db.getBillTodos();
    billTodoPayments = await db.getBillTodoPayments();
    notifyListeners();
    syncHomeWidget();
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

  Future<void> setCycleStartDay(int day) async {
    cycleStartDay = day.clamp(1, 28);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('cycle_start_day', cycleStartDay);
    final now = DateTime.now();
    selectedMonth = (cycleStartDay > 1 && now.day < cycleStartDay)
        ? DateTime(now.year, now.month - 1)
        : DateTime(now.year, now.month);
    notifyListeners();
    syncHomeWidget();
  }

  Future<void> setBalanceDisplaySettings({
    BalanceScope? scope,
    bool? deductInvest,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (scope != null) {
      balanceScope = scope;
      await prefs.setInt('balance_scope_v1', scope.index);
    }
    if (deductInvest != null) {
      deductInvestFromBalance = deductInvest;
      await prefs.setBool('deduct_invest_from_balance_v1', deductInvest);
    }
    notifyListeners();
    syncHomeWidget();
  }

  /// Active Budget displayed on all Android Home Screen Widgets.
  /// Returns the user-pinned budget if still active, else falls back to Overall Budget.
  BudgetModel? get selectedWidgetBudget {
    final active = budgets.where((b) => b.isActive).toList();
    if (active.isEmpty) return null;
    if (widgetBudgetId != null && widgetBudgetId!.isNotEmpty) {
      final pinned = active.where((b) => b.id == widgetBudgetId).firstOrNull;
      if (pinned != null) return pinned;
    }
    return active.where((b) => b.categoryId == null).firstOrNull ?? active.first;
  }

  String budgetDisplayName(BudgetModel budget) {
    if (budget.categoryId == null) {
      return strings.t('งบประมาณรวมทั้งเดือน', 'Overall Monthly Budget');
    }
    return categoryMap[budget.categoryId!]?.displayName(isThai) ??
        strings.t('งบหมวดหมู่', 'Category Budget');
  }

  Future<void> setWidgetBudgetId(String? budgetId) async {
    widgetBudgetId = (budgetId == null || budgetId.isEmpty) ? null : budgetId;
    final prefs = await SharedPreferences.getInstance();
    if (widgetBudgetId == null) {
      await prefs.remove('widget_budget_id_v1');
    } else {
      await prefs.setString('widget_budget_id_v1', widgetBudgetId!);
    }
    notifyListeners();
    syncHomeWidget();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('theme_mode_v3', mode.index);
    notifyListeners();
  }

  Future<void> setLanguage(bool thai) async {
    isThai = thai;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_thai', thai);
    notifyListeners();
    syncHomeWidget();
  }

  Future<void> toggleHideBalances() async {
    hideBalances = !hideBalances;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('hide_balances', hideBalances);
    notifyListeners();
    syncHomeWidget();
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
      await prefs.setBool('auto_log_slips_directly_v2', autoApprove);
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
    syncHomeWidget();
  }

  void changeMonth(int delta) {
    selectedMonth = DateTime(selectedMonth.year, selectedMonth.month + delta);
    notifyListeners();
    syncHomeWidget();
  }

  /// Computes `[start, endExclusive)` for the given month respecting `cycleStartDay`.
  /// Example: if `cycleStartDay == 25` and `anchorMonth == Dec 2026`, returns
  /// `[2026-12-25 00:00, 2027-01-25 00:00)`.
  ({DateTime start, DateTime endExclusive}) cycleRangeForMonth(
    DateTime anchorMonth,
  ) {
    if (cycleStartDay <= 1) {
      final start = DateTime(anchorMonth.year, anchorMonth.month, 1);
      final endExclusive = DateTime(anchorMonth.year, anchorMonth.month + 1, 1);
      return (start: start, endExclusive: endExclusive);
    }
    final daysInStartMonth =
        DateTime(anchorMonth.year, anchorMonth.month + 1, 0).day;
    final sDay = cycleStartDay.clamp(1, daysInStartMonth);
    final start = DateTime(anchorMonth.year, anchorMonth.month, sDay);

    final nextMonthAnchor = DateTime(anchorMonth.year, anchorMonth.month + 1, 1);
    final daysInNextMonth =
        DateTime(nextMonthAnchor.year, nextMonthAnchor.month + 1, 0).day;
    final eDay = cycleStartDay.clamp(1, daysInNextMonth);
    final endExclusive =
        DateTime(nextMonthAnchor.year, nextMonthAnchor.month, eDay);
    return (start: start, endExclusive: endExclusive);
  }

  String formatCycleLabel(DateTime anchorMonth) {
    final s = strings;
    if (cycleStartDay <= 1) {
      return s.formatMonthYear(anchorMonth);
    }
    final range = cycleRangeForMonth(anchorMonth);
    final lastInclusive = range.endExclusive.subtract(const Duration(days: 1));
    return '${range.start.day} ${s.formatShortMonth(range.start)} – '
        '${lastInclusive.day} ${s.formatShortMonth(lastInclusive)}';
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
      } else if ((tx.type == TransactionType.expense ||
              tx.type == TransactionType.invest) &&
          tx.accountId == accountId) {
        bal -= tx.amount;
      } else if (tx.type == TransactionType.transfer) {
        if (tx.accountId == accountId) bal -= tx.amount;
        if (tx.toAccountId == accountId) bal += tx.amount;
      }
    }
    return bal;
  }

  /// Total cumulative THB allocated into Investments / Savings (`TransactionType.invest`).
  double get totalInvested {
    return transactions
        .where((t) => t.type == TransactionType.invest)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// Available cash balance ready to spend (`Income - Expense - Invest`).
  double get availableCashBalance {
    double total = 0;
    for (final tx in transactions) {
      if (tx.type == TransactionType.income) {
        total += tx.amount;
      } else if (tx.type == TransactionType.expense ||
          tx.type == TransactionType.invest) {
        total -= tx.amount;
      }
    }
    return total;
  }

  /// Total net worth including both available cash and invested capital (`Income - Expense`).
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

  double get totalIncomeAll {
    return transactions
        .where((t) => t.type == TransactionType.income)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double get totalExpenseAll {
    return transactions
        .where((t) => t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// Single source of truth for the hero Net Balance shown in BOTH HomeScreen and all Android Widgets.
  /// Respects `balanceScope` (Payday Cycle vs All-Time) and `deductInvestFromBalance`.
  double displayedBalanceForMonth(DateTime month) {
    if (balanceScope == BalanceScope.cycle) {
      final inc = incomeForMonth(month);
      final exp = expenseForMonth(month);
      final inv = deductInvestFromBalance ? investForMonth(month) : 0.0;
      return inc - exp - inv;
    }
    return deductInvestFromBalance ? availableCashBalance : totalNetWorth;
  }

  /// Primary label for the Net Balance card (identical in App & Widget).
  String get displayedBalanceLabel {
    final s = strings;
    if (balanceScope == BalanceScope.cycle) {
      return deductInvestFromBalance
          ? s.t('คงเหลือรอบนี้', 'Cycle Balance')
          : s.t('สุทธิรอบนี้', 'Cycle Net');
    }
    return deductInvestFromBalance
        ? s.t('เงินสดสะสม', 'Cash Balance')
        : s.t('สินทรัพย์สุทธิ', 'Net Worth');
  }

  /// Compact summary chip showing the active customizable balance mode.
  String get balanceModeChipLabel {
    final s = strings;
    final scopeText = balanceScope == BalanceScope.cycle
        ? s.t('รอบนี้', 'Cycle')
        : s.t('สะสม', 'All-Time');
    final invText = deductInvestFromBalance
        ? s.t('หักลงทุน', 'Excl. Invest')
        : s.t('รวมลงทุน', 'Incl. Invest');
    return '$scopeText · $invText';
  }

  List<TransactionModel> transactionsInRange(
    DateTime start,
    DateTime endExclusive,
  ) {
    return transactions
        .where(
          (t) =>
              !t.dateTime.isBefore(start) && t.dateTime.isBefore(endExclusive),
        )
        .toList();
  }

  double incomeInRange(DateTime start, DateTime endExclusive) {
    return transactionsInRange(start, endExclusive)
        .where((t) => t.type == TransactionType.income)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double expenseInRange(DateTime start, DateTime endExclusive) {
    return transactionsInRange(start, endExclusive)
        .where((t) => t.type == TransactionType.expense)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double investInRange(DateTime start, DateTime endExclusive) {
    return transactionsInRange(start, endExclusive)
        .where((t) => t.type == TransactionType.invest)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  Map<String, double> expenseByCategoryInRange(
    DateTime start,
    DateTime endExclusive,
  ) {
    final map = <String, double>{};
    for (final tx in transactionsInRange(start, endExclusive)) {
      if (tx.type == TransactionType.expense) {
        map[tx.categoryId] = (map[tx.categoryId] ?? 0) + tx.amount;
      }
    }
    return map;
  }

  Map<String, double> investByCategoryAll() {
    final map = <String, double>{};
    for (final tx in transactions) {
      if (tx.type == TransactionType.invest) {
        map[tx.categoryId] = (map[tx.categoryId] ?? 0) + tx.amount;
      }
    }
    return map;
  }

  /// Weighted-average foreign currency holdings from a transaction subset.
  List<FxHoldingSummary> fxHoldingsFor(Iterable<TransactionModel> items) {
    final foreignSums = <String, double>{};
    final thbSums = <String, double>{};
    final counts = <String, int>{};

    for (final tx in items) {
      if (!tx.hasForeignCurrency) continue;
      final code = tx.foreignCurrency!.toUpperCase();
      foreignSums[code] = (foreignSums[code] ?? 0) + (tx.foreignAmount ?? 0);
      thbSums[code] = (thbSums[code] ?? 0) + tx.amount;
      counts[code] = (counts[code] ?? 0) + 1;
    }

    final result = foreignSums.keys
        .map(
          (code) => FxHoldingSummary(
            currency: code,
            foreignTotal: foreignSums[code]!,
            thbTotal: thbSums[code]!,
            count: counts[code]!,
          ),
        )
        .toList()
      ..sort((a, b) => b.thbTotal.compareTo(a.thbTotal));
    return result;
  }

  List<FxHoldingSummary> get investFxHoldings => fxHoldingsFor(
        transactions.where((t) => t.type == TransactionType.invest),
      );

  /// Aggregated investment cost by asset symbol (e.g. VOO, NVDA, GOLD).
  List<AssetHoldingSummary> get investAssetHoldings {
    final thbSums = <String, double>{};
    final foreignSums = <String, double>{};
    final currencies = <String, String>{};
    final counts = <String, int>{};

    for (final tx in transactions) {
      if (tx.type != TransactionType.invest) continue;
      final sym = tx.assetSymbol?.trim().toUpperCase() ?? '';
      if (sym.isEmpty) continue;
      thbSums[sym] = (thbSums[sym] ?? 0) + tx.amount;
      counts[sym] = (counts[sym] ?? 0) + 1;
      if (tx.hasForeignCurrency) {
        final code = tx.foreignCurrency!.toUpperCase();
        if (!currencies.containsKey(sym) || currencies[sym] == code) {
          currencies[sym] = code;
          foreignSums[sym] = (foreignSums[sym] ?? 0) + (tx.foreignAmount ?? 0);
        }
      }
    }

    final list = thbSums.keys
        .map(
          (sym) => AssetHoldingSummary(
            symbol: sym,
            thbTotal: thbSums[sym]!,
            foreignCurrency: currencies[sym],
            foreignTotal: foreignSums[sym],
            count: counts[sym]!,
          ),
        )
        .toList()
      ..sort((a, b) => b.thbTotal.compareTo(a.thbTotal));
    return list;
  }

  Map<String, double> expenseByTagInRange(
    DateTime start,
    DateTime endExclusive,
  ) {
    final map = <String, double>{};
    for (final tx in transactionsInRange(start, endExclusive)) {
      if (tx.type == TransactionType.expense) {
        for (final tag in parseTags(tx.tags)) {
          map[tag] = (map[tag] ?? 0) + tx.amount;
        }
      }
    }
    return map;
  }

  List<TransactionModel> transactionsForMonth(DateTime month) {
    final range = cycleRangeForMonth(month);
    return transactionsInRange(range.start, range.endExclusive);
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

  double investForMonth(DateTime month) {
    return transactionsForMonth(month)
        .where((t) => t.type == TransactionType.invest)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  Map<String, double> expenseByCategoryForMonth(DateTime month) {
    final range = cycleRangeForMonth(month);
    return expenseByCategoryInRange(range.start, range.endExclusive);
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

  // --- Transactions CRUD & Smart Learning ---
  Future<void> saveTransaction(TransactionModel tx) async {
    await db.upsertTransaction(tx);
    await reloadAll();
  }

  /// Saves a transaction and optionally learns its merchant rule + applies it
  /// retroactively to all past transactions from the exact same merchant/recipient!
  Future<int> saveTransactionWithLearning(
    TransactionModel tx, {
    bool learnRule = false,
    bool applyToPast = false,
  }) async {
    await db.upsertTransaction(tx);

    int updatedPast = 0;
    final merchant = tx.merchantName?.trim() ?? '';

    if (learnRule && merchant.length >= 2) {
      if (tx.type == TransactionType.expense &&
          tx.categoryId != 'cat_other_exp') {
        final lower = merchant.toLowerCase();
        final existingRule = merchantRules
            .where((r) => !r.isBuiltIn && r.keyword.toLowerCase() == lower)
            .firstOrNull;
        await db.upsertMerchantRule(
          MerchantRuleModel(
            id: existingRule?.id ?? _uuid.v4(),
            keyword: merchant,
            categoryId: tx.categoryId,
            preferredAccountId: tx.accountId,
            isBuiltIn: false,
          ),
        );
      } else if (tx.type == TransactionType.transfer) {
        // Remember this recipient as user's own account name for future self-transfer detection
        if (!ownerNameKeywords
            .any((k) => k.toLowerCase() == merchant.toLowerCase())) {
          await setTransferProfile(
            ownerNames: [...ownerNameKeywords, merchant],
            accountLast4: ownAccountLast4List,
          );
        }
      }
    }

    if (applyToPast && merchant.length >= 2) {
      updatedPast = await db.bulkUpdateTransactionsByMerchant(
        merchantName: merchant,
        categoryId: tx.categoryId,
        type: tx.type,
      );
    }

    await reloadAll();
    return updatedPast;
  }

  int countOtherTransactionsWithMerchant(String? merchantName, String? excludeId) {
    final clean = merchantName?.trim().toLowerCase() ?? '';
    if (clean.length < 2) return 0;
    return transactions
        .where(
          (t) =>
              t.id != excludeId &&
              (t.merchantName?.trim().toLowerCase() ?? '') == clean,
        )
        .length;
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
    if (widgetBudgetId == id) {
      widgetBudgetId = null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('widget_budget_id_v1');
    }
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
          note: cursor.note.isEmpty
              ? cursor.title
              : '${cursor.title} — ${cursor.note}',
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

  // --- Offline Auto Slip Scanner (MeowJot Zero-Friction Flow) ---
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
      final rawSummary = await slipScanner.scanDeviceForNewSlips(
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

      if (!rawSummary.permissionDenied) {
        deviceAlbums = await slipScanner.listDeviceAlbums();
      }

      // MeowJot-style Zero-Friction Auto-Log:
      // Immediately post valid non-duplicate slips straight into `transactions`!
      int autoLogged = 0;
      if (autoApproveHighConfidence && rawSummary.detectedSlips.isNotEmpty) {
        for (final slip in rawSummary.detectedSlips) {
          if (slip.amount > 0 &&
              slip.confidence >= 0.45 &&
              !slip.isPossibleDuplicate) {
            await _approvePendingSlipInternal(slip, learnMerchantRule: false);
            autoLogged++;
          } else if (slip.isPossibleDuplicate) {
            // Silently ignore duplicate slips so the user never sees clutter
            await db.updatePendingSlipStatus(slip.id, SlipStatus.ignored);
          }
        }
      }

      final finalSummary = rawSummary.copyWith(autoLoggedCount: autoLogged);
      lastScanSummary = finalSummary;

      await reloadAll();
      if (autoLogged > 0) {
        await autoSyncBillTodosWithSlips(selectedMonth);
      }
      return finalSummary;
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
      if (autoApproveHighConfidence &&
          slip.amount > 0 &&
          !slip.isPossibleDuplicate) {
        await _approvePendingSlipInternal(slip, learnMerchantRule: false);
      }
      await reloadAll();
    }
    return slip;
  }

  Future<void> updatePendingSlip(PendingSlipModel slip) async {
    await db.upsertPendingSlip(slip);
    await reloadAll();
  }

  Future<void> _approvePendingSlipInternal(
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

    final cleanNote = slip.merchantOrRecipient?.trim() ?? '';

    final tx = TransactionModel(
      id: _uuid.v4(),
      type: slip.suggestedType,
      amount: slip.amount,
      categoryId: slip.suggestedCategoryId,
      accountId: slip.suggestedAccountId,
      toAccountId: toAccId,
      dateTime: slip.transactionDate,
      note: cleanNote,
      merchantName: slip.merchantOrRecipient,
      slipImagePath: slip.imagePath.isEmpty ? null : slip.imagePath,
      slipRefId: slip.slipRefId,
      bankCode: slip.bankCode,
      bankName: slip.bankName,
      isAutoDetected: true,
      foreignCurrency: slip.foreignCurrency,
      foreignAmount: slip.foreignAmount,
      exchangeRate: slip.exchangeRate,
      createdAt: DateTime.now(),
    );
    await db.upsertTransaction(tx);
    await db.updatePendingSlipStatus(slip.id, SlipStatus.approved);

    if (learnMerchantRule &&
        slip.suggestedType == TransactionType.expense &&
        slip.merchantOrRecipient != null &&
        slip.merchantOrRecipient!.trim().length >= 2 &&
        slip.suggestedCategoryId != 'cat_other_exp') {
      final kw = slip.merchantOrRecipient!.trim().toLowerCase();
      final exists = merchantRules.any(
        (r) => !r.isBuiltIn && r.keyword.toLowerCase() == kw,
      );
      if (!exists) {
        await db.upsertMerchantRule(
          MerchantRuleModel(
            id: _uuid.v4(),
            keyword: slip.merchantOrRecipient!.trim(),
            categoryId: slip.suggestedCategoryId,
            preferredAccountId: slip.suggestedAccountId,
            isBuiltIn: false,
          ),
        );
      }
    }
  }

  Future<void> approvePendingSlip(
    PendingSlipModel slip, {
    bool learnMerchantRule = true,
  }) async {
    await _approvePendingSlipInternal(
      slip,
      learnMerchantRule: learnMerchantRule,
    );
    await reloadAll();
  }

  Future<int> approveAllPendingSlips() async {
    int count = 0;
    final items = List<PendingSlipModel>.from(pendingSlips);
    for (final slip in items) {
      if (slip.amount > 0 && !slip.isPossibleDuplicate) {
        await _approvePendingSlipInternal(slip, learnMerchantRule: false);
        count++;
      }
    }
    await reloadAll();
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

  // --- Expense Folders (Trips / Events) ---
  Map<String, ExpenseFolderModel> get folderMap =>
      {for (final f in folders) f.id: f};

  List<TransactionModel> transactionsForFolder(String folderId) {
    return transactions.where((t) => t.folderId == folderId).toList();
  }

  double totalExpenseForFolder(String folderId) {
    return transactions
        .where(
          (t) =>
              t.folderId == folderId &&
              (t.type == TransactionType.expense ||
                  t.type == TransactionType.invest),
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  List<FxHoldingSummary> folderFxHoldings(String folderId) {
    return fxHoldingsFor(transactionsForFolder(folderId));
  }

  Future<void> saveFolder(ExpenseFolderModel folder) async {
    await db.upsertFolder(folder);
    await reloadAll();
  }

  Future<void> deleteFolder(String id) async {
    await db.deleteFolder(id);
    await reloadAll();
  }

  Future<void> setTransactionFolder(String txId, String? folderId) async {
    await db.setTransactionFolder(txId, folderId);
    await reloadAll();
  }

  // --- Monthly & Annual Bill To-Do + Anti-Double-Deduction Slip Sync ---
  String cycleKeyForMonth(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  /// Cycle payment key for a given BillTodoModel:
  /// - Monthly / Installment -> `YYYY-MM` (per payday cycle)
  /// - Annual -> `annual-YYYY` (tracks yearly payment cleanly even if paid early)
  String cycleKeyForTodo(BillTodoModel todo, DateTime month) {
    if (!todo.isAnnual) return cycleKeyForMonth(month);
    final range = cycleRangeForMonth(month);
    final dueInCycle = todo.annualDueDateInCycle(range.start, range.endExclusive);
    if (dueInCycle != null) {
      return 'annual-${dueInCycle.year}';
    }
    final nextDue = todo.nextAnnualDueDate(range.start);
    return 'annual-${nextDue.year}';
  }

  BillTodoPaymentModel? paymentForTodoInCycle(String todoId, DateTime month) {
    final todo = billTodos.where((t) => t.id == todoId).firstOrNull;
    final key =
        todo != null ? cycleKeyForTodo(todo, month) : cycleKeyForMonth(month);
    for (final p in billTodoPayments) {
      if (p.todoId == todoId && p.cycleKey == key) return p;
    }
    return null;
  }

  int paidInstallmentsCount(BillTodoModel todo) {
    final loggedPayments =
        billTodoPayments.where((p) => p.todoId == todo.id).length;
    return todo.initialPaidInstallments + loggedPayments;
  }

  /// Active bills due in the given payday cycle:
  /// - All active monthly bills
  /// - Ongoing installments (or already paid in this cycle)
  /// - Annual bills whose due date falls inside this payday cycle!
  List<BillTodoModel> activeBillTodosForMonth(DateTime month) {
    final range = cycleRangeForMonth(month);
    return billTodos.where((todo) {
      if (!todo.isActive) return false;
      if (todo.isAnnual) {
        return todo.annualDueDateInCycle(range.start, range.endExclusive) != null;
      }
      if (!todo.isInstallmentPlan || todo.totalInstallments <= 0) return true;
      final alreadyPaidThisCycle = paymentForTodoInCycle(todo.id, month) != null;
      if (alreadyPaidThisCycle) return true;
      return paidInstallmentsCount(todo) < todo.totalInstallments;
    }).toList();
  }

  /// All active annual bills sorted by nearest upcoming due date.
  List<BillTodoModel> annualBillTodosForMonth(DateTime month) {
    final range = cycleRangeForMonth(month);
    final list = billTodos.where((t) => t.isActive && t.isAnnual).toList();
    list.sort((a, b) {
      final aDueNow = a.annualDueDateInCycle(range.start, range.endExclusive);
      final bDueNow = b.annualDueDateInCycle(range.start, range.endExclusive);
      if (aDueNow != null && bDueNow == null) return -1;
      if (aDueNow == null && bDueNow != null) return 1;
      final nextA = aDueNow ?? a.nextAnnualDueDate(range.start);
      final nextB = bDueNow ?? b.nextAnnualDueDate(range.start);
      return nextA.compareTo(nextB);
    });
    return list;
  }

  /// Sum of all active annual bills per year (e.g. life insurance, car insurance).
  double get totalAnnualBillsPerYear {
    return billTodos
        .where((t) => t.isActive && t.isAnnual)
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  /// Monthly Sinking Fund set-aside (`totalAnnualBillsPerYear / 12`).
  double get totalAnnualMonthlyReserve => totalAnnualBillsPerYear / 12.0;

  Future<void> saveBillTodo(BillTodoModel todo) async {
    await db.upsertBillTodo(todo);
    await reloadAll();
  }

  Future<void> deleteBillTodo(String id) async {
    await db.deleteBillTodo(id);
    await reloadAll();
  }

  /// Finds unlinked expense (or invest, for saving-insurance annual bills) slips
  /// in the given cycle matching a Bill To-Do amount (±฿1) to prevent double-counting.
  List<TransactionModel> findMatchingSlipsForTodo(
    BillTodoModel todo,
    DateTime month, {
    double tolerance = 1.0,
  }) {
    final linkedTxIds = billTodoPayments
        .map((p) => p.linkedTransactionId)
        .whereType<String>()
        .toSet();

    final matches = transactionsForMonth(month).where((tx) {
      final typeOk = tx.type == TransactionType.expense ||
          (todo.logAsInvest && tx.type == TransactionType.invest);
      if (!typeOk) return false;
      if (linkedTxIds.contains(tx.id)) return false;
      return (tx.amount - todo.amount).abs() <= tolerance;
    }).toList();

    matches.sort((a, b) {
      final diffA = (a.amount - todo.amount).abs();
      final diffB = (b.amount - todo.amount).abs();
      if (diffA != diffB) return diffA.compareTo(diffB);
      return b.dateTime.compareTo(a.dateTime);
    });
    return matches;
  }

  /// Marks a monthly/annual Bill To-Do as paid:
  /// - If `linkedTransaction` is provided -> links to that existing slip/tx (ZERO double deduction!).
  /// - If `createTransaction == false` -> marks paid without creating a duplicate tx.
  /// - If `createTransaction == true` -> creates 1 expense (or invest) tx and links it.
  Future<void> markBillTodoPaid({
    required BillTodoModel todo,
    required DateTime month,
    TransactionModel? linkedTransaction,
    bool createTransaction = false,
  }) async {
    final existing = paymentForTodoInCycle(todo.id, month);
    if (existing != null) return;

    String? txId = linkedTransaction?.id;
    bool createdTx = false;
    double paidAmount = linkedTransaction?.amount ?? todo.amount;

    if (linkedTransaction == null && createTransaction) {
      final defaultAccId =
          accounts.isNotEmpty ? accounts.first.id : 'acc_default';
      final newTx = TransactionModel(
        id: _uuid.v4(),
        type: todo.logAsInvest ? TransactionType.invest : TransactionType.expense,
        amount: todo.amount,
        categoryId: todo.categoryId,
        accountId: defaultAccId,
        dateTime: DateTime.now(),
        note: todo.title,
        merchantName: todo.title,
        createdAt: DateTime.now(),
      );
      await db.upsertTransaction(newTx);
      txId = newTx.id;
      createdTx = true;
    }

    final payment = BillTodoPaymentModel(
      id: _uuid.v4(),
      todoId: todo.id,
      cycleKey: cycleKeyForTodo(todo, month),
      linkedTransactionId: txId,
      createdTransaction: createdTx,
      paidAmount: paidAmount,
      paidAt: DateTime.now(),
    );
    await db.upsertBillTodoPayment(payment);
    await reloadAll();
  }

  /// Unchecks a paid Bill To-Do item for the cycle.
  /// Only removes a transaction if it was auto-created by To-Do (NEVER deletes a real bank slip!).
  Future<void> unmarkBillTodoPaid(BillTodoModel todo, DateTime month) async {
    final existing = paymentForTodoInCycle(todo.id, month);
    if (existing == null) return;
    await db.deleteBillTodoPayment(existing.id);
    if (existing.createdTransaction && existing.linkedTransactionId != null) {
      await db.deleteTransaction(existing.linkedTransactionId!);
    }
    await reloadAll();
  }

  /// Automatically matches unpaid Bill To-Do items (monthly, installments, and due annual bills)
  /// against unlinked slips/expenses/investments with exact amount match (±฿0.01).
  Future<int> autoSyncBillTodosWithSlips(DateTime month) async {
    final active = activeBillTodosForMonth(month);
    int matchedCount = 0;

    final usedTxIds = billTodoPayments
        .map((p) => p.linkedTransactionId)
        .whereType<String>()
        .toSet();

    final cycleTxs = transactionsForMonth(month)
        .where(
          (t) =>
              t.type == TransactionType.expense ||
              t.type == TransactionType.invest,
        )
        .toList();

    for (final todo in active) {
      if (paymentForTodoInCycle(todo.id, month) != null) continue;
      final exactHit = cycleTxs.where((tx) {
        if (usedTxIds.contains(tx.id)) return false;
        final typeOk = tx.type == TransactionType.expense ||
            (todo.logAsInvest && tx.type == TransactionType.invest);
        if (!typeOk) return false;
        return (tx.amount - todo.amount).abs() < 0.01;
      }).firstOrNull;

      if (exactHit != null) {
        usedTxIds.add(exactHit.id);
        await db.upsertBillTodoPayment(
          BillTodoPaymentModel(
            id: _uuid.v4(),
            todoId: todo.id,
            cycleKey: cycleKeyForTodo(todo, month),
            linkedTransactionId: exactHit.id,
            createdTransaction: false,
            paidAmount: exactHit.amount,
            paidAt: exactHit.dateTime,
          ),
        );
        matchedCount++;
      }
    }

    if (matchedCount > 0) {
      await reloadAll();
    }
    return matchedCount;
  }

  /// Computes the budget summary shown on all Android Home Screen Widgets
  /// (honoring the user-selected `widgetBudgetId` — overall or any category budget).
  ({
    String leftLabel,
    String rightLabel,
    int progressPercent,
    int rawPercent,
    bool isOverBudget,
  }) widgetBudgetSummaryForMonth(DateTime month) {
    final s = strings;
    final inc = incomeForMonth(month);
    final exp = expenseForMonth(month);
    final widgetBudget = selectedWidgetBudget;
    final double budgetLimit = widgetBudget?.monthlyLimit ?? 0;
    final double budgetSpent =
        widgetBudget != null ? spentForBudget(widgetBudget, month) : exp;

    final int rawPct = budgetLimit > 0
        ? ((budgetSpent / budgetLimit) * 100).round()
        : (inc > 0 ? ((exp / inc) * 100).round() : 0);
    final int progressPct = rawPct.clamp(0, 100);
    final bool isOverBudget = budgetLimit > 0 && budgetSpent > budgetLimit;

    final String leftLabel;
    if (widgetBudget != null && widgetBudget.categoryId != null) {
      final catName = categoryMap[widgetBudget.categoryId!]?.displayName(isThai) ??
          s.t('งบหมวด', 'Budget');
      leftLabel = '$catName $rawPct%';
    } else if (isOverBudget) {
      leftLabel = s.t('เกินงบ $rawPct%', 'Over $rawPct%');
    } else if (budgetLimit > 0) {
      leftLabel = s.t('งบ $rawPct%', 'Budget $rawPct%');
    } else {
      leftLabel = s.t('ใช้ไป $rawPct%', 'Spent $rawPct%');
    }

    final String rightLabel = budgetLimit > 0
        ? '${AppStrings.formatBaht(budgetSpent, hide: hideBalances, compact: true)}/${AppStrings.formatBaht(budgetLimit, hide: hideBalances, compact: true).replaceFirst('฿', '')}'
        : AppStrings.formatBaht(exp, hide: hideBalances, compact: true);

    return (
      leftLabel: leftLabel,
      rightLabel: rightLabel,
      progressPercent: progressPct,
      rawPercent: rawPct,
      isOverBudget: isOverBudget,
    );
  }

  // --- Android Home Screen App Widget Sync ---
  Future<void> syncHomeWidget() async {
    final s = strings;
    final monthTxs = transactionsForMonth(selectedMonth);
    final inc = incomeForMonth(selectedMonth);
    final exp = expenseForMonth(selectedMonth);
    final net = displayedBalanceForMonth(selectedMonth);
    final budgetSummary = widgetBudgetSummaryForMonth(selectedMonth);

    final recent = monthTxs.take(5).map((tx) {
      final cat = categoryMap[tx.categoryId];
      final sym = tx.assetSymbol?.trim() ?? '';
      final title = tx.merchantName?.trim().isNotEmpty == true
          ? tx.merchantName!.trim()
          : (sym.isNotEmpty
              ? sym
              : (tx.note.trim().isNotEmpty
                  ? tx.note.trim()
                  : (tx.type == TransactionType.transfer
                      ? s.transfer
                      : (cat?.displayName(isThai) ?? s.expense))));
      final signed = tx.type == TransactionType.income
          ? tx.amount
          : (tx.type == TransactionType.transfer ||
                  tx.type == TransactionType.invest
              ? tx.amount
              : -tx.amount);
      return {
        'title': title,
        'amount': AppStrings.formatBaht(
          signed,
          hide: hideBalances,
          showSign: tx.type != TransactionType.transfer &&
              tx.type != TransactionType.invest,
          compact: true,
        ),
      };
    }).toList();

    // Investment & FX Portfolio summary for Large Widget
    final invested = totalInvested;
    final topFx = investFxHoldings.firstOrNull;
    final fxLabel = topFx != null
        ? '${AppStrings.formatForeignAmount(topFx.currency, topFx.foreignTotal, hide: hideBalances, compact: true)} ${topFx.currency} · ฿${topFx.avgRate.toStringAsFixed(2)}'
        : '';

    // Bill To-Do cycle summary for Large Widget (includes due annual bills only in their due cycle)
    final activeTodos = activeBillTodosForMonth(selectedMonth);
    int paidCount = 0;
    double totalDue = 0;
    double totalPaid = 0;
    for (final todo in activeTodos) {
      totalDue += todo.amount;
      if (paymentForTodoInCycle(todo.id, selectedMonth) != null) {
        paidCount++;
        totalPaid += todo.amount;
      }
    }
    final todoLeft = (totalDue - totalPaid).clamp(0.0, double.infinity);

    final monthShort = cycleStartDay <= 1
        ? '${s.formatShortMonth(selectedMonth)} ${isThai ? selectedMonth.year + 543 : selectedMonth.year}'
        : formatCycleLabel(selectedMonth);

    await HomeWidgetService.updateWidget(
      title: s.t('สรุปรายรับ-รายจ่าย', 'Money Track'),
      monthLabel: monthShort,
      txCountLabel: s.t('${monthTxs.length} รายการ', '${monthTxs.length} items'),
      netLabel: displayedBalanceLabel,
      netAmount: AppStrings.formatBaht(
        net,
        hide: hideBalances,
        showSign: false,
        compact: true,
      ),
      isNetPositive: net >= 0,
      incomeText:
          '${s.t('รับ', 'In')} ${AppStrings.formatBaht(inc, hide: hideBalances, showSign: true, compact: true)}',
      expenseText:
          '${s.t('จ่าย', 'Out')} ${AppStrings.formatBaht(-exp, hide: hideBalances, showSign: true, compact: true)}',
      recentTitle: s.recentTransactions,
      recentItems: recent,
      budgetLeftLabel: budgetSummary.leftLabel,
      budgetRightLabel: budgetSummary.rightLabel,
      budgetPercent: budgetSummary.progressPercent,
      isOverBudget: budgetSummary.isOverBudget,
      investLabel: s.t('พอร์ตลงทุน', 'Invested'),
      investAmount: AppStrings.formatBaht(
        invested,
        hide: hideBalances,
        compact: true,
      ),
      investFxLabel: fxLabel,
      todoLabel: 'To-Do',
      todoStatus: '$paidCount/${activeTodos.length}',
      todoRemaining: activeTodos.isEmpty
          ? s.t('ไม่มีบิลค้าง', 'No bills')
          : '${s.t('เหลือ', 'Left')} ${AppStrings.formatBaht(todoLeft, hide: hideBalances, compact: true)}',
    );
  }

  // --- Demo Data & Backup ---
  Future<void> loadDemoData() async {
    await db.loadDemoData();
    await reloadAll();
  }
}

class FxHoldingSummary {
  final String currency;
  final double foreignTotal;
  final double thbTotal;
  final int count;

  const FxHoldingSummary({
    required this.currency,
    required this.foreignTotal,
    required this.thbTotal,
    required this.count,
  });

  double get avgRate => foreignTotal > 0 ? thbTotal / foreignTotal : 0.0;
}

class AssetHoldingSummary {
  final String symbol;
  final double thbTotal;
  final String? foreignCurrency;
  final double? foreignTotal;
  final int count;

  const AssetHoldingSummary({
    required this.symbol,
    required this.thbTotal,
    this.foreignCurrency,
    this.foreignTotal,
    required this.count,
  });
}
