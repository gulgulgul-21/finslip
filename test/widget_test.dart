import 'package:finslip/data/database_helper.dart';
import 'package:finslip/main.dart';
import 'package:finslip/models/bill_todo_model.dart';
import 'package:finslip/models/budget_model.dart';
import 'package:finslip/models/transaction_model.dart';
import 'package:finslip/providers/app_provider.dart';
import 'package:finslip/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets(
      'Bento Pastel UI renders 3 Hero cards, Balance Formula, Annual Bills & Widget Budget',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'auto_scan_on_open': false});

    late DatabaseHelper db;
    late AppProvider provider;

    await tester.runAsync(() async {
      db = DatabaseHelper(
        customPath: inMemoryDatabasePath,
        customFactory: databaseFactoryFfi,
      );
      provider = AppProvider(databaseHelper: db);
      await provider.initialize();
      await provider.loadDemoData();
    });

    // Defaults to system theme mode and Payday Cycle balance deducting investments
    expect(provider.themeMode, ThemeMode.system);
    expect(provider.balanceScope, BalanceScope.cycle);
    expect(provider.deductInvestFromBalance, isTrue);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const FinSlipApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 1) Home — Hero Mint Card + Customizable Balance chip + Investment Portfolio strip
    expect(find.text('Money Track'), findsOneWidget);
    expect(find.text('คงเหลือรอบนี้'), findsOneWidget);
    expect(find.text('รอบนี้ · หักลงทุน'), findsOneWidget);
    expect(find.text('รายรับรวม'), findsOneWidget);
    expect(find.text('รายจ่ายรวม'), findsOneWidget);
    expect(find.text('พอร์ตลงทุน / ออมสะสม'), findsOneWidget);

    // Open customizable Balance Formula bottom sheet directly from Hero Mint chip
    await tester.tap(find.text('รอบนี้ · หักลงทุน'));
    await tester.pumpAndSettle();
    expect(find.text('ปรับแต่งยอดคงเหลือ'), findsOneWidget);
    expect(find.text('หักยอดลงทุน/ออมออก'), findsOneWidget);
    await tester.tap(find.text('สะสมทั้งหมด'));
    await tester.pumpAndSettle();
    expect(provider.balanceScope, BalanceScope.allTime);
    Navigator.of(tester.element(find.text('ปรับแต่งยอดคงเหลือ'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('เงินสดสะสม'), findsOneWidget);

    // Verify Light & Dark Bento backgrounds
    expect(
      AppTheme.lightTheme().scaffoldBackgroundColor,
      const Color(0xFFF6F7F4),
    );
    expect(
      AppTheme.darkTheme().scaffoldBackgroundColor,
      const Color(0xFF0C110E),
    );

    // 2) Switch to Insights tab — Hero Sky Blue Card, Lavender Investment Portfolio & Folders
    await tester.tap(find.text('วิเคราะห์'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('YOUR DAILY RHYTHM'), findsOneWidget);
    expect(find.text('พอร์ตลงทุน / ออมสะสม'), findsWidgets);
    expect(find.text('USD'), findsWidgets);
    await tester.drag(find.text('YOUR DAILY RHYTHM'), const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('โฟลเดอร์รวมยอด'), findsOneWidget);

    // 3) Switch to To-Do tab — Hero Warm Peach Card & Annual Bills section
    await tester.tap(find.text('To-Do').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('รายการที่ต้องจ่ายเดือนนี้'), findsOneWidget);
    await tester.drag(find.text('รายการที่ต้องจ่ายเดือนนี้'), const Offset(0, -350));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('บิลรายปี / ประกัน'), findsOneWidget);

    // 4) Open Settings via circular Bento button & verify Balance Formula + Widget Budget + Dark Mode
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('วันตัดรอบเดือน'), findsOneWidget);
    expect(find.text('สูตรยอดคงเหลือ'), findsOneWidget);
    expect(find.text('งบประมาณบน Widget'), findsOneWidget);

    await tester.runAsync(() async {
      await provider.setThemeMode(ThemeMode.dark);
    });
    await tester.pumpAndSettle();
    expect(provider.themeMode, ThemeMode.dark);

    await tester.runAsync(() async {
      await db.close();
    });
  });

  test(
      'Customizable balance formula computes all 4 payday-cycle and all-time modes accurately',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_scan_on_open': false,
      'cycle_start_day': 25,
    });

    final db = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );
    final provider = AppProvider(databaseHelper: db);
    await provider.initialize();

    final cycleAnchor = DateTime(2026, 12); // Cycle: 25 Dec 2026 – 24 Jan 2027
    final now = DateTime(2026, 12, 30);
    provider.transactions = [
      // Prior cycle expense (-2,465.67)
      TransactionModel(
        id: 't_prev',
        type: TransactionType.expense,
        amount: 2465.67,
        categoryId: 'cat_food',
        accountId: 'acc_kbank',
        dateTime: DateTime(2026, 12, 10, 12, 0),
        createdAt: now,
      ),
      // Current cycle income (+106,453.00)
      TransactionModel(
        id: 't_inc',
        type: TransactionType.income,
        amount: 106453.00,
        categoryId: 'cat_salary',
        accountId: 'acc_kbank',
        dateTime: DateTime(2026, 12, 25, 9, 0),
        createdAt: now,
      ),
      // Current cycle expense (-18,219.93)
      TransactionModel(
        id: 't_exp',
        type: TransactionType.expense,
        amount: 18219.93,
        categoryId: 'cat_food',
        accountId: 'acc_kbank',
        dateTime: DateTime(2026, 12, 28, 18, 0),
        createdAt: now,
      ),
      // Current cycle investment (-22,999.82)
      TransactionModel(
        id: 't_inv',
        type: TransactionType.invest,
        amount: 22999.82,
        categoryId: 'cat_inv_us_stock',
        accountId: 'acc_kbank',
        dateTime: DateTime(2026, 12, 30, 0, 31),
        createdAt: now,
      ),
    ];

    // 1) Default: Payday Cycle + Deduct Invest => 65,233.25
    expect(provider.balanceScope, BalanceScope.cycle);
    expect(provider.deductInvestFromBalance, isTrue);
    expect(
      provider.displayedBalanceForMonth(cycleAnchor),
      closeTo(65233.25, 0.001),
    );

    // 2) Payday Cycle + Keep Invest => 88,233.07
    await provider.setBalanceDisplaySettings(deductInvest: false);
    expect(
      provider.displayedBalanceForMonth(cycleAnchor),
      closeTo(88233.07, 0.001),
    );

    // 3) All-Time + Deduct Invest => 62,767.58
    await provider.setBalanceDisplaySettings(
      scope: BalanceScope.allTime,
      deductInvest: true,
    );
    expect(
      provider.displayedBalanceForMonth(cycleAnchor),
      closeTo(62767.58, 0.001),
    );

    // 4) All-Time + Keep Invest (Net Worth) => 85,767.40
    await provider.setBalanceDisplaySettings(deductInvest: false);
    expect(
      provider.displayedBalanceForMonth(cycleAnchor),
      closeTo(85767.40, 0.001),
    );

    await db.close();
  });

  test(
      'Annual Bill To-Do computes Sinking Fund reserve, matches payday due cycle, and logs as Invest',
      () async {
    SharedPreferences.setMockInitialValues({
      'auto_scan_on_open': false,
      'cycle_start_day': 25,
    });

    final db = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );
    final provider = AppProvider(databaseHelper: db);
    await provider.initialize();

    final insurance = BillTodoModel(
      id: 'annual_life_ins',
      title: 'ประกันชีวิตสะสมทรัพย์',
      amount: 24000,
      categoryId: 'cat_inv_other',
      frequency: BillFrequency.annual,
      dueMonth: 1,
      dueDay: 15,
      logAsInvest: true,
      createdAt: DateTime(2026, 12, 1),
    );
    await provider.saveBillTodo(insurance);

    // Sinking fund monthly reserve = 24,000 / 12 = 2,000
    expect(provider.totalAnnualBillsPerYear, closeTo(24000, 0.001));
    expect(provider.totalAnnualMonthlyReserve, closeTo(2000, 0.001));

    // Cycle 25 Dec 2026 – 24 Jan 2027 includes 15 Jan 2027 => due!
    final decCycle = DateTime(2026, 12);
    expect(
      provider.activeBillTodosForMonth(decCycle).map((t) => t.id),
      contains('annual_life_ins'),
    );

    // Cycle 25 Feb 2027 – 24 Mar 2027 does NOT include 15 Jan => stays out of monthly due list!
    final febCycle = DateTime(2027, 2);
    expect(
      provider.activeBillTodosForMonth(febCycle).map((t) => t.id),
      isNot(contains('annual_life_ins')),
    );
    expect(
      provider.annualBillTodosForMonth(febCycle).map((t) => t.id),
      contains('annual_life_ins'),
    );

    // Mark paid + log investment => creates TransactionType.invest & persists annual-2027 key
    await provider.markBillTodoPaid(
      todo: insurance,
      month: decCycle,
      createTransaction: true,
    );
    expect(provider.paymentForTodoInCycle('annual_life_ins', decCycle)?.cycleKey,
        'annual-2027');
    expect(
      provider.transactions.any(
        (t) =>
            t.type == TransactionType.invest &&
            t.amount == 24000 &&
            t.note == 'ประกันชีวิตสะสมทรัพย์',
      ),
      isTrue,
    );

    await db.close();
  });

  test(
      'Selectable Widget Budget pins any category budget (e.g. Food) and falls back cleanly on delete',
      () async {
    SharedPreferences.setMockInitialValues({'auto_scan_on_open': false});

    final db = DatabaseHelper(
      customPath: inMemoryDatabasePath,
      customFactory: databaseFactoryFfi,
    );
    final provider = AppProvider(databaseHelper: db);
    await provider.initialize();

    final month = DateTime(2027, 1);
    final overallBudget = BudgetModel(
      id: 'b_overall',
      categoryId: null,
      monthlyLimit: 11550,
    );
    final foodBudget = BudgetModel(
      id: 'b_food',
      categoryId: 'cat_food',
      monthlyLimit: 3000,
    );
    await provider.saveBudget(overallBudget);
    await provider.saveBudget(foodBudget);

    final now = DateTime(2027, 1, 10);
    await provider.saveTransaction(
      TransactionModel(
        id: 'tx_food',
        type: TransactionType.expense,
        amount: 2400,
        categoryId: 'cat_food',
        accountId: 'acc_kbank',
        dateTime: now,
        createdAt: now,
      ),
    );
    await provider.saveTransaction(
      TransactionModel(
        id: 'tx_shop',
        type: TransactionType.expense,
        amount: 15819.93,
        categoryId: 'cat_shopping',
        accountId: 'acc_kbank',
        dateTime: now,
        createdAt: now,
      ),
    );

    // 1) Default auto -> Overall Budget (18,219.93 / 11,550 = 158%, Over Budget!)
    final defaultSummary = provider.widgetBudgetSummaryForMonth(month);
    expect(defaultSummary.rawPercent, 158);
    expect(defaultSummary.progressPercent, 100);
    expect(defaultSummary.isOverBudget, isTrue);
    expect(defaultSummary.leftLabel, contains('158%'));

    // 2) Pin Food Budget -> Widget switches to Food & Drink (2,400 / 3,000 = 80%, not over!)
    await provider.setWidgetBudgetId('b_food');
    final foodSummary = provider.widgetBudgetSummaryForMonth(month);
    expect(foodSummary.rawPercent, 80);
    expect(foodSummary.progressPercent, 80);
    expect(foodSummary.isOverBudget, isFalse);
    expect(foodSummary.leftLabel, contains('อาหาร'));
    expect(foodSummary.leftLabel, contains('80%'));
    expect(foodSummary.rightLabel, '฿2,400/3,000');

    // 3) Delete pinned Food Budget -> gracefully falls back to Overall Budget
    await provider.deleteBudget('b_food');
    expect(provider.widgetBudgetId, isNull);
    expect(provider.selectedWidgetBudget?.id, 'b_overall');

    await db.close();
  });
}
