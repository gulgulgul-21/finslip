import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'providers/app_provider.dart';
import 'screens/add_edit_transaction_screen.dart';
import 'screens/analytics_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/planning_screen.dart';
import 'screens/slip_inbox_screen.dart';
import 'screens/transactions_screen.dart';
import 'services/home_widget_service.dart';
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
          : (provider.isAppLocked ? const LockScreen() : const MainShell()),
    );
  }
}

class _SplashView extends StatelessWidget {
  const _SplashView();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mint = BentoCardColors.mint(isDark);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: mint.bg,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                Icons.account_balance_wallet_rounded,
                size: 34,
                color: mint.ink,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Money Track',
              style: AppTheme.heroNumericStyle(
                fontSize: 22,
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
  int _currentIndex = 0; // 0: Home, 1: Insights, 2: Activity, 3: To-Do
  bool _ranInitialAutoScan = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setupShareIntentListener();
    _setupWidgetQuickActionListener();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _triggerAutoScanIfEnabled();
    });
  }

  void _setupWidgetQuickActionListener() {
    HomeWidgetService.listenQuickActions((action) {
      if (!mounted) return;
      if (action == 'add_transaction') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const AddEditTransactionScreen(),
            ),
          );
        });
      }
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
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final pages = [
      HomeScreen(
        onOpenTransactionsTab: () => setState(() => _currentIndex = 2),
        onOpenPlanningTab: () => setState(() => _currentIndex = 3),
        onOpenAnalyticsTab: () => setState(() => _currentIndex = 1),
      ),
      const AnalyticsScreen(),
      const TransactionsScreen(),
      const PlanningScreen(),
    ];

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: isDark ? AppColors.darkBg : AppColors.lightBg,
      systemNavigationBarIconBrightness:
          isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: Scaffold(
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _currentIndex,
            children: pages,
          ),
        ),
        bottomNavigationBar: _BentoFloatingNavBar(
          currentIndex: _currentIndex,
          pendingSlipCount: provider.pendingSlips.length,
          homeLabel: s.navHome,
          insightsLabel: s.navAnalytics,
          activityLabel: s.navTransactions,
          todoLabel: 'To-Do',
          addTooltip: s.t('จดบันทึก', 'Add'),
          onSelectTab: (idx) => setState(() => _currentIndex = idx),
          onAddTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AddEditTransactionScreen(),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BentoFloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final int pendingSlipCount;
  final String homeLabel;
  final String insightsLabel;
  final String activityLabel;
  final String todoLabel;
  final String addTooltip;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onAddTap;

  const _BentoFloatingNavBar({
    required this.currentIndex,
    required this.pendingSlipCount,
    required this.homeLabel,
    required this.insightsLabel,
    required this.activityLabel,
    required this.todoLabel,
    required this.addTooltip,
    required this.onSelectTab,
    required this.onAddTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mint = BentoCardColors.mint(isDark);
    final pillSurface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final inactiveColor =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Container(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: pillSurface.withValues(alpha: isDark ? 0.96 : 0.98),
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.42 : 0.09),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: _BentoNavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: homeLabel,
                  selected: currentIndex == 0,
                  badgeCount: pendingSlipCount,
                  mint: mint,
                  inactiveColor: inactiveColor,
                  onTap: () => onSelectTab(0),
                ),
              ),
              Expanded(
                child: _BentoNavItem(
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  label: insightsLabel,
                  selected: currentIndex == 1,
                  mint: mint,
                  inactiveColor: inactiveColor,
                  onTap: () => onSelectTab(1),
                ),
              ),
              // Center circular '+' Quick Add button (like reference screenshots)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Tooltip(
                  message: addTooltip,
                  child: Material(
                    color:
                        isDark ? AppColors.mintBgLight : AppColors.inkLight,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onAddTap,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.add_rounded,
                          size: 26,
                          color: isDark ? AppColors.mintInkLight : Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _BentoNavItem(
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  label: activityLabel,
                  selected: currentIndex == 2,
                  mint: mint,
                  inactiveColor: inactiveColor,
                  onTap: () => onSelectTab(2),
                ),
              ),
              Expanded(
                child: _BentoNavItem(
                  icon: Icons.check_box_outlined,
                  activeIcon: Icons.check_box_rounded,
                  label: todoLabel,
                  selected: currentIndex == 3,
                  mint: mint,
                  inactiveColor: inactiveColor,
                  onTap: () => onSelectTab(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BentoNavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final int badgeCount;
  final BentoCardColors mint;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _BentoNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    this.badgeCount = 0,
    required this.mint,
    required this.inactiveColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = selected ? mint.ink : inactiveColor;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? mint.bg : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: badgeCount > 0,
              label: Text('$badgeCount'),
              child: Icon(selected ? activeIcon : icon, size: 20, color: fg),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
