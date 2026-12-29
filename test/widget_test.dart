import 'package:finslip/data/database_helper.dart';
import 'package:finslip/main.dart';
import 'package:finslip/providers/app_provider.dart';
import 'package:finslip/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  testWidgets('Bento Pastel UI renders 3 Hero cards, Floating Nav, and Dark Mode',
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

    // Defaults to system theme mode (prefers-color-scheme)
    expect(provider.themeMode, ThemeMode.system);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const FinSlipApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 1) Home — Hero Mint Card + Investment Portfolio strip (from demo USD trade)
    expect(find.text('Money Track'), findsOneWidget);
    expect(find.text('ยอดคงเหลือสุทธิ'), findsOneWidget);
    expect(find.text('รายรับรวม'), findsOneWidget);
    expect(find.text('รายจ่ายรวม'), findsOneWidget);
    expect(find.text('พอร์ตลงทุน / ออมสะสม'), findsOneWidget);

    // Verify Light & Dark Bento backgrounds
    expect(AppTheme.lightTheme().scaffoldBackgroundColor, const Color(0xFFF6F7F4));
    expect(AppTheme.darkTheme().scaffoldBackgroundColor, const Color(0xFF0C110E));

    // 2) Switch to Insights tab — Hero Sky Blue Card, Lavender Investment Portfolio & Folders
    await tester.tap(find.text('วิเคราะห์'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('YOUR DAILY RHYTHM'), findsOneWidget);
    expect(find.text('พอร์ตลงทุน / ออมสะสม'), findsWidgets);
    expect(find.text('USD'), findsWidgets);
    await tester.drag(find.text('YOUR DAILY RHYTHM'), const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('โฟลเดอร์รวมยอด'), findsOneWidget);

    // 3) Switch to To-Do tab — Hero Warm Peach Card
    await tester.tap(find.text('To-Do').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('รายการที่ต้องจ่ายเดือนนี้'), findsOneWidget);

    // 4) Open Settings via circular Bento button & switch to Dark Mode
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('วันตัดรอบเดือน'), findsOneWidget);

    await tester.runAsync(() async {
      await provider.setThemeMode(ThemeMode.dark);
    });
    await tester.pumpAndSettle();
    expect(provider.themeMode, ThemeMode.dark);

    await tester.runAsync(() async {
      await db.close();
    });
  });
}
