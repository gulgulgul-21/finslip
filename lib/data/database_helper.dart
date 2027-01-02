import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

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
import 'seed_data.dart';

class DatabaseHelper {
  static const _dbName = 'finslip_v1.db';
  static const _dbVersion = 7;

  Database? _db;
  final String? customPath;
  final DatabaseFactory? customFactory;

  DatabaseHelper({this.customPath, this.customFactory});

  static final DatabaseHelper instance = DatabaseHelper();

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _initDatabase();
    return _db!;
  }

  Future<Database> _initDatabase() async {
    final factory = customFactory ?? databaseFactory;
    final dbPath = customPath ?? p.join(await getDatabasesPath(), _dbName);
    return factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _safeAddColumn(db, 'accounts', 'account_last4 TEXT');
      await _safeAddColumn(db, 'pending_slips', 'suggested_to_account_id TEXT');
      await _safeAddColumn(db, 'pending_slips', 'classification_reason TEXT');
    }
    if (oldVersion < 3) {
      await db.delete('merchant_rules', where: 'is_built_in = 1');
      final batch = db.batch();
      for (final rule in SeedData.defaultMerchantRules()) {
        batch.insert(
          'merchant_rules',
          rule.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    }
    if (oldVersion < 4) {
      await _safeAddColumn(db, 'transactions', 'folder_id TEXT');
      await _createV4Tables(db);
    }
    if (oldVersion < 5) {
      await _safeAddColumn(db, 'transactions', 'foreign_currency TEXT');
      await _safeAddColumn(db, 'transactions', 'foreign_amount REAL');
      await _safeAddColumn(db, 'transactions', 'exchange_rate REAL');
      await _safeAddColumn(db, 'transactions', 'asset_symbol TEXT');
      final batch = db.batch();
      for (final cat in SeedData.defaultInvestmentCategories()) {
        batch.insert(
          'categories',
          cat.toMap(),
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }
      await batch.commit(noResult: true);
    }
    if (oldVersion < 6) {
      await _safeAddColumn(db, 'pending_slips', 'foreign_currency TEXT');
      await _safeAddColumn(db, 'pending_slips', 'foreign_amount REAL');
      await _safeAddColumn(db, 'pending_slips', 'exchange_rate REAL');
    }
    if (oldVersion < 7) {
      await _safeAddColumn(
        db,
        'bill_todos',
        "frequency TEXT NOT NULL DEFAULT 'monthly'",
      );
      await _safeAddColumn(
        db,
        'bill_todos',
        'due_month INTEGER NOT NULL DEFAULT 1',
      );
      await _safeAddColumn(
        db,
        'bill_todos',
        'log_as_invest INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        "UPDATE bill_todos SET frequency = 'installment' WHERE is_installment = 1 AND frequency = 'monthly'",
      );
    }
  }

  Future<void> _createV4Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS folders (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        icon_key TEXT NOT NULL DEFAULT 'folder',
        color_value INTEGER NOT NULL DEFAULT 4279286145,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_todos (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        category_id TEXT NOT NULL DEFAULT 'cat_bills',
        frequency TEXT NOT NULL DEFAULT 'monthly',
        is_installment INTEGER NOT NULL DEFAULT 0,
        total_installments INTEGER NOT NULL DEFAULT 0,
        initial_paid_installments INTEGER NOT NULL DEFAULT 0,
        due_month INTEGER NOT NULL DEFAULT 1,
        due_day INTEGER NOT NULL DEFAULT 1,
        log_as_invest INTEGER NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_todo_payments (
        id TEXT PRIMARY KEY,
        todo_id TEXT NOT NULL,
        cycle_key TEXT NOT NULL,
        linked_transaction_id TEXT,
        created_transaction INTEGER NOT NULL DEFAULT 0,
        paid_amount REAL NOT NULL,
        paid_at INTEGER NOT NULL
      )
    ''');
  }

  Future<void> _safeAddColumn(Database db, String table, String columnDef) async {
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $columnDef');
    } catch (_) {
      // Ignore if column already exists
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        bank_code TEXT,
        account_last4 TEXT,
        icon_key TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        initial_balance REAL NOT NULL DEFAULT 0,
        include_in_total INTEGER NOT NULL DEFAULT 1,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name_th TEXT NOT NULL,
        name_en TEXT NOT NULL,
        kind TEXT NOT NULL,
        icon_key TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        category_id TEXT NOT NULL,
        account_id TEXT NOT NULL,
        to_account_id TEXT,
        date_time INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        merchant_name TEXT,
        slip_image_path TEXT,
        slip_ref_id TEXT,
        bank_code TEXT,
        bank_name TEXT,
        is_auto_detected INTEGER NOT NULL DEFAULT 0,
        tags TEXT NOT NULL DEFAULT '',
        folder_id TEXT,
        foreign_currency TEXT,
        foreign_amount REAL,
        exchange_rate REAL,
        asset_symbol TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_tx_date ON transactions (date_time DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_tx_slip_ref ON transactions (slip_ref_id)',
    );

    await db.execute('''
      CREATE TABLE budgets (
        id TEXT PRIMARY KEY,
        category_id TEXT,
        monthly_limit REAL NOT NULL,
        alert_threshold_percent INTEGER NOT NULL DEFAULT 80,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE goals (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        current_amount REAL NOT NULL DEFAULT 0,
        target_date INTEGER,
        icon_key TEXT NOT NULL,
        color_value INTEGER NOT NULL,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE recurrings (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        type TEXT NOT NULL,
        amount REAL NOT NULL,
        category_id TEXT NOT NULL,
        account_id TEXT NOT NULL,
        frequency TEXT NOT NULL,
        next_due_date INTEGER NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        auto_post INTEGER NOT NULL DEFAULT 1,
        note TEXT NOT NULL DEFAULT ''
      )
    ''');

    await db.execute('''
      CREATE TABLE pending_slips (
        id TEXT PRIMARY KEY,
        media_asset_id TEXT,
        image_path TEXT NOT NULL,
        amount REAL NOT NULL,
        suggested_type TEXT NOT NULL,
        suggested_category_id TEXT NOT NULL,
        suggested_account_id TEXT NOT NULL,
        suggested_to_account_id TEXT,
        classification_reason TEXT,
        transaction_date INTEGER NOT NULL,
        bank_code TEXT,
        bank_name TEXT,
        slip_ref_id TEXT,
        merchant_or_recipient TEXT,
        foreign_currency TEXT,
        foreign_amount REAL,
        exchange_rate REAL,
        raw_ocr_text TEXT NOT NULL DEFAULT '',
        raw_qr_payload TEXT,
        confidence REAL NOT NULL DEFAULT 0,
        is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending',
        detected_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE scanned_assets (
        asset_id TEXT PRIMARY KEY,
        scanned_at INTEGER NOT NULL,
        was_slip INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE merchant_rules (
        id TEXT PRIMARY KEY,
        keyword TEXT NOT NULL,
        category_id TEXT NOT NULL,
        preferred_account_id TEXT,
        is_built_in INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await _createV4Tables(db);

    // Seed default Thai banks, categories, and smart merchant rules
    final batch = db.batch();
    for (final acc in SeedData.defaultAccounts()) {
      batch.insert('accounts', acc.toMap());
    }
    for (final cat in SeedData.defaultCategories()) {
      batch.insert('categories', cat.toMap());
    }
    for (final rule in SeedData.defaultMerchantRules()) {
      batch.insert('merchant_rules', rule.toMap());
    }
    await batch.commit(noResult: true);
  }

  // --- Accounts ---
  Future<List<AccountModel>> getAccounts() async {
    final db = await database;
    final rows = await db.query('accounts', orderBy: 'sort_order ASC, name ASC');
    return rows.map(AccountModel.fromMap).toList();
  }

  Future<void> upsertAccount(AccountModel account) async {
    final db = await database;
    await db.insert(
      'accounts',
      account.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAccount(String id) async {
    final db = await database;
    await db.delete('accounts', where: 'id = ?', whereArgs: [id]);
  }

  // --- Categories ---
  Future<List<CategoryModel>> getCategories() async {
    final db = await database;
    final rows = await db.query(
      'categories',
      orderBy: 'kind ASC, sort_order ASC, name_th ASC',
    );
    return rows.map(CategoryModel.fromMap).toList();
  }

  Future<void> upsertCategory(CategoryModel category) async {
    final db = await database;
    await db.insert(
      'categories',
      category.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteCategory(String id) async {
    final db = await database;
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }

  // --- Transactions ---
  Future<List<TransactionModel>> getTransactions() async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      orderBy: 'date_time DESC, created_at DESC',
    );
    return rows.map(TransactionModel.fromMap).toList();
  }

  Future<void> upsertTransaction(TransactionModel tx) async {
    final db = await database;
    await db.insert(
      'transactions',
      tx.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTransaction(String id) async {
    final db = await database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<bool> hasTransactionWithSlipRef(String slipRefId) async {
    if (slipRefId.trim().isEmpty) return false;
    final db = await database;
    final rows = await db.query(
      'transactions',
      columns: ['id'],
      where: 'slip_ref_id = ?',
      whereArgs: [slipRefId.trim()],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Bulk-updates category (and optionally type) for all past transactions matching a merchant name.
  Future<int> bulkUpdateTransactionsByMerchant({
    required String merchantName,
    required String categoryId,
    TransactionType? type,
  }) async {
    final clean = merchantName.trim();
    if (clean.isEmpty) return 0;
    final db = await database;
    final values = <String, Object?>{'category_id': categoryId};
    if (type != null) {
      values['type'] = type.name;
    }
    return db.update(
      'transactions',
      values,
      where: 'LOWER(TRIM(merchant_name)) = LOWER(?)',
      whereArgs: [clean],
    );
  }

  // --- Budgets ---
  Future<List<BudgetModel>> getBudgets() async {
    final db = await database;
    final rows = await db.query('budgets');
    return rows.map(BudgetModel.fromMap).toList();
  }

  Future<void> upsertBudget(BudgetModel budget) async {
    final db = await database;
    await db.insert(
      'budgets',
      budget.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBudget(String id) async {
    final db = await database;
    await db.delete('budgets', where: 'id = ?', whereArgs: [id]);
  }

  // --- Goals ---
  Future<List<GoalModel>> getGoals() async {
    final db = await database;
    final rows = await db.query('goals');
    return rows.map(GoalModel.fromMap).toList();
  }

  Future<void> upsertGoal(GoalModel goal) async {
    final db = await database;
    await db.insert(
      'goals',
      goal.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteGoal(String id) async {
    final db = await database;
    await db.delete('goals', where: 'id = ?', whereArgs: [id]);
  }

  // --- Recurring Rules ---
  Future<List<RecurringModel>> getRecurrings() async {
    final db = await database;
    final rows = await db.query('recurrings', orderBy: 'next_due_date ASC');
    return rows.map(RecurringModel.fromMap).toList();
  }

  Future<void> upsertRecurring(RecurringModel recurring) async {
    final db = await database;
    await db.insert(
      'recurrings',
      recurring.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRecurring(String id) async {
    final db = await database;
    await db.delete('recurrings', where: 'id = ?', whereArgs: [id]);
  }

  // --- Pending Slips & Scanned Assets ---
  Future<List<PendingSlipModel>> getPendingSlips({bool onlyPending = true}) async {
    final db = await database;
    final rows = await db.query(
      'pending_slips',
      where: onlyPending ? 'status = ?' : null,
      whereArgs: onlyPending ? [SlipStatus.pending.name] : null,
      orderBy: 'transaction_date DESC, detected_at DESC',
    );
    return rows.map(PendingSlipModel.fromMap).toList();
  }

  Future<void> upsertPendingSlip(PendingSlipModel slip) async {
    final db = await database;
    await db.insert(
      'pending_slips',
      slip.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updatePendingSlipStatus(String id, SlipStatus status) async {
    final db = await database;
    await db.update(
      'pending_slips',
      {'status': status.name},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<bool> isAssetScanned(String assetId) async {
    final db = await database;
    final rows = await db.query(
      'scanned_assets',
      columns: ['asset_id'],
      where: 'asset_id = ?',
      whereArgs: [assetId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> markAssetScanned(String assetId, {required bool wasSlip}) async {
    final db = await database;
    await db.insert(
      'scanned_assets',
      {
        'asset_id': assetId,
        'scanned_at': DateTime.now().millisecondsSinceEpoch,
        'was_slip': wasSlip ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearScannedAssetsHistory() async {
    final db = await database;
    await db.delete('scanned_assets');
  }

  Future<void> clearNonSlipScannedAssets() async {
    final db = await database;
    await db.delete('scanned_assets', where: 'was_slip = 0');
  }

  // --- Merchant Rules ---
  Future<List<MerchantRuleModel>> getMerchantRules() async {
    final db = await database;
    final rows = await db.query(
      'merchant_rules',
      orderBy: 'is_built_in ASC, keyword ASC',
    );
    return rows.map(MerchantRuleModel.fromMap).toList();
  }

  Future<void> upsertMerchantRule(MerchantRuleModel rule) async {
    final db = await database;
    await db.insert(
      'merchant_rules',
      rule.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMerchantRule(String id) async {
    final db = await database;
    await db.delete('merchant_rules', where: 'id = ?', whereArgs: [id]);
  }

  // --- Expense Folders ---
  Future<List<ExpenseFolderModel>> getFolders() async {
    final db = await database;
    final rows = await db.query('folders', orderBy: 'created_at DESC');
    return rows.map(ExpenseFolderModel.fromMap).toList();
  }

  Future<void> upsertFolder(ExpenseFolderModel folder) async {
    final db = await database;
    await db.insert(
      'folders',
      folder.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteFolder(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.update(
        'transactions',
        {'folder_id': null},
        where: 'folder_id = ?',
        whereArgs: [id],
      );
      await txn.delete('folders', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> setTransactionFolder(String txId, String? folderId) async {
    final db = await database;
    await db.update(
      'transactions',
      {'folder_id': folderId},
      where: 'id = ?',
      whereArgs: [txId],
    );
  }

  // --- Bill To-Do & Payments ---
  Future<List<BillTodoModel>> getBillTodos() async {
    final db = await database;
    final rows = await db.query(
      'bill_todos',
      orderBy: 'due_day ASC, created_at DESC',
    );
    return rows.map(BillTodoModel.fromMap).toList();
  }

  Future<void> upsertBillTodo(BillTodoModel todo) async {
    final db = await database;
    await db.insert(
      'bill_todos',
      todo.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBillTodo(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('bill_todo_payments', where: 'todo_id = ?', whereArgs: [id]);
      await txn.delete('bill_todos', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<BillTodoPaymentModel>> getBillTodoPayments() async {
    final db = await database;
    final rows = await db.query(
      'bill_todo_payments',
      orderBy: 'paid_at DESC',
    );
    return rows.map(BillTodoPaymentModel.fromMap).toList();
  }

  Future<void> upsertBillTodoPayment(BillTodoPaymentModel payment) async {
    final db = await database;
    await db.insert(
      'bill_todo_payments',
      payment.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBillTodoPayment(String id) async {
    final db = await database;
    await db.delete('bill_todo_payments', where: 'id = ?', whereArgs: [id]);
  }

  // --- Full Backup Export & Restore ---
  Future<Map<String, dynamic>> exportAllData() async {
    final db = await database;
    return {
      'app': 'Money Track',
      'schema_version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'accounts': await db.query('accounts'),
      'categories': await db.query('categories'),
      'transactions': await db.query('transactions'),
      'budgets': await db.query('budgets'),
      'goals': await db.query('goals'),
      'recurrings': await db.query('recurrings'),
      'merchant_rules': await db.query('merchant_rules'),
      'pending_slips': await db.query('pending_slips'),
      'folders': await db.query('folders'),
      'bill_todos': await db.query('bill_todos'),
      'bill_todo_payments': await db.query('bill_todo_payments'),
    };
  }

  Future<void> importAllData(Map<String, dynamic> backup) async {
    final db = await database;
    await db.transaction((txn) async {
      const tables = [
        'accounts',
        'categories',
        'transactions',
        'budgets',
        'goals',
        'recurrings',
        'merchant_rules',
        'pending_slips',
        'folders',
        'bill_todos',
        'bill_todo_payments',
      ];
      for (final table in tables) {
        if (backup[table] is List) {
          await txn.delete(table);
          for (final item in backup[table] as List) {
            if (item is Map) {
              await txn.insert(
                table,
                Map<String, dynamic>.from(item),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        }
      }
    });
  }

  Future<void> loadDemoData() async {
    final db = await database;
    final demo = SeedData.buildDemoDataset();
    await db.transaction((txn) async {
      for (final tx in demo.transactions) {
        await txn.insert(
          'transactions',
          tx.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final b in demo.budgets) {
        await txn.insert(
          'budgets',
          b.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final g in demo.goals) {
        await txn.insert(
          'goals',
          g.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final r in demo.recurrings) {
        await txn.insert(
          'recurrings',
          r.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final s in demo.pendingSlips) {
        await txn.insert(
          'pending_slips',
          s.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
