import 'package:finslip/data/database_helper.dart';
import 'package:finslip/models/transaction_model.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
