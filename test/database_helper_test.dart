import 'package:finslip/data/database_helper.dart';
import 'package:finslip/models/bill_todo_model.dart';
import 'package:finslip/models/folder_model.dart';
import 'package:finslip/models/transaction_model.dart';
import 'package:finslip/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('DatabaseHelper seeds defaults, tracks slip duplicates, and backups/restores',
      () async {
    final dbHelper = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );

    final accounts = await dbHelper.getAccounts();
    final categories = await dbHelper.getCategories();
    final rules = await dbHelper.getMerchantRules();

    expect(accounts.length, greaterThanOrEqualTo(5));
    expect(categories.length, greaterThanOrEqualTo(18));
    expect(rules.length, greaterThanOrEqualTo(40));

    // Insert transaction with slip Ref ID
    final now = DateTime.now();
    await dbHelper.upsertTransaction(
      TransactionModel(
        id: 'tx_test_1',
        type: TransactionType.expense,
        amount: 250.50,
        categoryId: 'cat_food',
        accountId: 'acc_kbank',
        dateTime: now,
        note: 'Lunch',
        slipRefId: 'REF_UNIQUE_998877',
        isAutoDetected: true,
        createdAt: now,
      ),
    );

    expect(await dbHelper.hasTransactionWithSlipRef('REF_UNIQUE_998877'), isTrue);
    expect(await dbHelper.hasTransactionWithSlipRef('OTHER_REF'), isFalse);

    // Export full backup JSON and restore into same DB after deletion
    final backup = await dbHelper.exportAllData();
    expect(backup['app'], 'Money Track');

    await dbHelper.deleteTransaction('tx_test_1');
    expect((await dbHelper.getTransactions()).isEmpty, isTrue);

    await dbHelper.importAllData(backup);
    final restoredTx = await dbHelper.getTransactions();
    expect(restoredTx.length, 1);
    expect(restoredTx.first.amount, closeTo(250.50, 0.001));
    expect(restoredTx.first.slipRefId, 'REF_UNIQUE_998877');

    // Demo dataset loader works cleanly
    await dbHelper.loadDemoData();
    expect((await dbHelper.getTransactions()).length, greaterThan(10));
    expect((await dbHelper.getPendingSlips()).length, 3);

    await dbHelper.close();
  });

  test('Expense Folders and Bill To-Do slip-sync prevent double deduction',
      () async {
    SharedPreferences.setMockInitialValues({'auto_scan_on_open': false});
    final dbHelper = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );
    final provider = AppProvider(databaseHelper: dbHelper);
    await provider.initialize();

    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    provider.setSelectedMonth(month);

    // 1. Create a Trip Folder and assign an expense slip to it
    final tripFolder = ExpenseFolderModel(
      id: 'folder_trang',
      name: 'ตรัง',
      iconKey: 'vacation',
      createdAt: now,
    );
    await provider.saveFolder(tripFolder);

    final slipTx = TransactionModel(
      id: 'slip_bill_400',
      type: TransactionType.expense,
      amount: 400.0,
      categoryId: 'cat_bills',
      accountId: 'acc_kbank',
      dateTime: DateTime(now.year, now.month, 10, 12, 0),
      bankCode: '004',
      bankName: 'KBANK',
      isAutoDetected: true,
      folderId: tripFolder.id,
      createdAt: now,
    );
    await provider.saveTransaction(slipTx);

    expect(provider.totalExpenseForFolder('folder_trang'), closeTo(400.0, 0.01));

    // 2. Create a Monthly Bill To-Do for ฿400 and an Installment 2/6 for ฿230
    final billTodo = BillTodoModel(
      id: 'todo_net',
      title: 'ค่าเน็ต',
      amount: 400.0,
      createdAt: now,
    );
    final instTodo = BillTodoModel(
      id: 'todo_inst',
      title: 'ผ่อนหูฟัง',
      amount: 230.0,
      isInstallment: true,
      totalInstallments: 6,
      initialPaidInstallments: 2,
      createdAt: now,
    );
    await provider.saveBillTodo(billTodo);
    await provider.saveBillTodo(instTodo);

    // 3. Auto-sync matches the existing ฿400 bank slip WITHOUT double-deducting!
    final synced = await provider.autoSyncBillTodosWithSlips(month);
    expect(synced, 1);
    expect(provider.paymentForTodoInCycle('todo_net', month), isNotNull);
    expect(provider.transactions.length, 1); // Still only 1 tx (zero double deduction!)
    expect(provider.expenseForMonth(month), closeTo(400.0, 0.01));

    // 4. Unmarking a slip-linked To-Do does NOT delete the real bank slip
    await provider.unmarkBillTodoPaid(billTodo, month);
    expect(provider.paymentForTodoInCycle('todo_net', month), isNull);
    expect(provider.transactions.length, 1);

    // 5. Marking installment paid with createTransaction increments count from 2 -> 3
    await provider.markBillTodoPaid(
      todo: instTodo,
      month: month,
      createTransaction: true,
    );
    expect(provider.paidInstallmentsCount(instTodo), 3);
    expect(provider.expenseForMonth(month), closeTo(630.0, 0.01));

    // Deleting folder preserves its transactions
    await provider.deleteFolder('folder_trang');
    expect(provider.folders, isEmpty);
    expect(provider.transactions.length, 2);

    await dbHelper.close();
  });

  test('Investment & FX transactions exclude budget spend and compute weighted-average FX rate', () async {
    SharedPreferences.setMockInitialValues({'auto_scan_on_open': false});

    final dbHelper = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );
    final provider = AppProvider(databaseHelper: dbHelper);
    await provider.initialize();

    final now = DateTime.now();
    final month = DateTime(now.year, now.month);

    // Seed income (฿50,000) and real expense (฿5,000)
    await provider.saveTransaction(
      TransactionModel(
        id: 'inc_1',
        type: TransactionType.income,
        amount: 50000,
        categoryId: 'cat_salary',
        accountId: 'acc_kbank',
        dateTime: now,
        createdAt: now,
      ),
    );
    await provider.saveTransaction(
      TransactionModel(
        id: 'exp_1',
        type: TransactionType.expense,
        amount: 5000,
        categoryId: 'cat_food',
        accountId: 'acc_kbank',
        dateTime: now,
        createdAt: now,
      ),
    );

    // Create a portfolio folder for US stocks
    final usFolder = ExpenseFolderModel(
      id: 'folder_us_stocks',
      name: 'พอร์ตหุ้น US',
      iconKey: 'us_stock',
      colorValue: 0xFF7C3AED,
      createdAt: now,
    );
    await provider.saveFolder(usFolder);

    // Buy $300 USD @ 34.00 (฿10,200) and $200 USD @ 33.00 (฿6,600)
    await provider.saveTransaction(
      TransactionModel(
        id: 'inv_1',
        type: TransactionType.invest,
        amount: 10200,
        categoryId: 'cat_inv_us_stock',
        accountId: 'acc_kbank',
        dateTime: now,
        merchantName: 'Dime!',
        folderId: usFolder.id,
        foreignCurrency: 'USD',
        foreignAmount: 300,
        exchangeRate: 34.0,
        assetSymbol: 'VOO',
        createdAt: now,
      ),
    );
    await provider.saveTransaction(
      TransactionModel(
        id: 'inv_2',
        type: TransactionType.invest,
        amount: 6600,
        categoryId: 'cat_inv_us_stock',
        accountId: 'acc_kbank',
        dateTime: now,
        merchantName: 'Dime!',
        folderId: usFolder.id,
        foreignCurrency: 'USD',
        foreignAmount: 200,
        exchangeRate: 33.0,
        assetSymbol: 'VOO',
        createdAt: now,
      ),
    );

    // Verify math:
    // - Expense remains ฿5,000 (investments NEVER inflate expense or eat budget)
    expect(provider.expenseForMonth(month), closeTo(5000, 0.01));
    // - Total invested = ฿16,800
    expect(provider.totalInvested, closeTo(16800, 0.01));
    expect(provider.investForMonth(month), closeTo(16800, 0.01));
    // - Available cash = 50,000 - 5,000 - 16,800 = ฿28,200
    expect(provider.availableCashBalance, closeTo(28200, 0.01));
    // - Net worth = 50,000 - 5,000 = ฿45,000
    expect(provider.totalNetWorth, closeTo(45000, 0.01));

    // Weighted average FX rate: 16,800 / 500 USD = ฿33.60/USD
    final fx = provider.investFxHoldings;
    expect(fx.length, 1);
    expect(fx.first.currency, 'USD');
    expect(fx.first.foreignTotal, closeTo(500, 0.01));
    expect(fx.first.avgRate, closeTo(33.60, 0.01));

    // Asset symbol summary
    final assets = provider.investAssetHoldings;
    expect(assets.length, 1);
    expect(assets.first.symbol, 'VOO');
    expect(assets.first.foreignTotal, closeTo(500, 0.01));

    // Folder sums invest items and computes FX holdings
    expect(provider.totalExpenseForFolder('folder_us_stocks'), closeTo(16800, 0.01));
    expect(provider.folderFxHoldings('folder_us_stocks').first.foreignTotal, closeTo(500, 0.01));

    await dbHelper.close();
  });
}
