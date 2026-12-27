import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/app_provider.dart';
import 'screens/add_edit_transaction_screen.dart';
import 'screens/analytics_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/planning_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/slip_inbox_screen.dart';
import 'screens/transactions_screen.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider()..initialize(),
      child: const FinSlipApp(),
    ),
  );
}

class FinSlipApp extends StatelessWidget {
  const FinSlipApp({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();

    return MaterialApp(
      title: 'Money Track',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: provider.themeMode,
      locale: Locale(provider.isThai ? 'th' : 'en'),
      supportedLocales: const [Locale('th'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: provider.isLoading
          ? const _SplashView()
          : (provider.isAppLocked
              ? const LockScreen()
              : const MainShell()),
    );
  }
}

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 46,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 14),
            const Text(
              'Money Track',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 16),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ],
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const _shareChannel = MethodChannel('com.finslip/share_intent');
  int _currentIndex = 0;
  bool _ranInitialAutoScan = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupShareIntentListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _triggerAutoScanIfEnabled();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final provider = context.read<AppProvider>();
    if (state == AppLifecycleState.resumed) {
      if (provider.autoScanOnOpen && !provider.isAppLocked) {
        provider.scanDeviceForSlips();
      }
    }
  }

  Future<void> _triggerAutoScanIfEnabled() async {
    if (_ranInitialAutoScan) return;
    _ranInitialAutoScan = true;
    final provider = context.read<AppProvider>();
    if (provider.autoScanOnOpen && !provider.isAppLocked) {
      try {
        await provider.scanDeviceForSlips();
      } catch (_) {
        // Ignore on platforms without MediaStore (e.g., widget tests)
      }
    }
  }

  void _setupShareIntentListener() {
    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedImage' && call.arguments is String) {
        await _handleSharedSlipImage(call.arguments as String);
      }
    });

    _shareChannel
        .invokeMethod<String?>('getInitialSharedImage')
        .then((path) {
      if (path != null && path.isNotEmpty) {
        _handleSharedSlipImage(path);
      }
    }).catchError((_) {});
  }

  Future<void> _handleSharedSlipImage(String path) async {
    if (!mounted) return;
    final provider = context.read<AppProvider>();
    final slip = await provider.scanSingleSlipFile(path);
    if (!mounted || slip == null) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SlipInboxScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;

    final pages = [
      HomeScreen(
        onOpenTransactionsTab: () => setState(() => _currentIndex = 1),
        onOpenPlanningTab: () => setState(() => _currentIndex = 3),
      ),
      const TransactionsScreen(),
      const AnalyticsScreen(),
      const PlanningScreen(),
      const SettingsScreen(),
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const AddEditTransactionScreen(),
            ),
          );
        },
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        elevation: 2,
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text(
          s.t('จดบันทึก', 'Add'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: provider.pendingSlips.isNotEmpty,
              label: Text('${provider.pendingSlips.length}'),
              child: const Icon(Icons.home_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: provider.pendingSlips.isNotEmpty,
              label: Text('${provider.pendingSlips.length}'),
              child: const Icon(Icons.home_rounded),
            ),
            label: s.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.receipt_long_outlined),
            selectedIcon: const Icon(Icons.receipt_long_rounded),
            label: s.navTransactions,
          ),
          NavigationDestination(
            icon: const Icon(Icons.donut_large_outlined),
            selectedIcon: const Icon(Icons.donut_large_rounded),
            label: s.navAnalytics,
          ),
          NavigationDestination(
            icon: const Icon(Icons.savings_outlined),
            selectedIcon: const Icon(Icons.savings_rounded),
            label: s.navPlanning,
          ),
          NavigationDestination(
            icon: const Icon(Icons.tune_outlined),
            selectedIcon: const Icon(Icons.tune_rounded),
            label: s.navSettings,
          ),
        ],
      ),
    );
  }
}
