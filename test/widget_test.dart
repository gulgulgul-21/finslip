import 'package:finslip/data/database_helper.dart';
import 'package:finslip/main.dart';
import 'package:finslip/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('FinSlipApp renders Home dashboard and navigates tabs',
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

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const FinSlipApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Money Track'), findsOneWidget);
    expect(find.text('ยอดเงินคงเหลือรวม'), findsOneWidget);

    // Switch to Analytics tab
    await tester.tap(find.text('วิเคราะห์'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('วิเคราะห์การเงิน'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('ตั้งค่า'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ระบบอ่านสลิปอัตโนมัติ (Offline 100%)'), findsOneWidget);

    await tester.runAsync(() async {
      await db.close();
    });
  });
}
