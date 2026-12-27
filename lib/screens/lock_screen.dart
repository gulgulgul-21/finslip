import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _enteredPin = '';
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tryBiometrics();
    });
  }

  Future<void> _tryBiometrics() async {
    final provider = context.read<AppProvider>();
    if (!provider.biometricEnabled) return;
    final ok = await provider.securityService.authenticateWithBiometrics(
      reason: provider.strings.t(
        'ยืนยันตัวตนเพื่อเข้าใช้งาน Money Track',
        'Authenticate to unlock Money Track',
      ),
    );
    if (ok && mounted) {
      provider.unlockApp();
    }
  }

  Future<void> _onDigit(String digit) async {
    if (_enteredPin.length >= 4) return;
    setState(() {
      _hasError = false;
      _enteredPin += digit;
    });

    if (_enteredPin.length == 4) {
      final provider = context.read<AppProvider>();
      final ok = await provider.securityService.verifyPin(_enteredPin);
      if (ok && mounted) {
        provider.unlockApp();
      } else if (mounted) {
        setState(() {
          _hasError = true;
          _enteredPin = '';
        });
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isEmpty) return;
    setState(() {
      _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      _hasError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final s = provider.strings;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 16),
              Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.darkSurfaceElevated
                          : AppColors.lightSurfaceElevated,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                    ),
                    child: Icon(
                      Icons.lock_outline_rounded,
                      color: Theme.of(context).colorScheme.onSurface,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Money Track',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _hasError
                        ? s.t('รหัส PIN ไม่ถูกต้อง กรุณาลองใหม่', 'Incorrect PIN. Try again.')
                        : s.t('ใส่รหัส PIN 4 หลักเพื่อปลดล็อก', 'Enter 4-digit PIN to unlock'),
                    style: TextStyle(
                      color: _hasError
                          ? AppColors.expense
                          : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) {
                      final filled = i < _enteredPin.length;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled
                              ? (_hasError
                                  ? AppColors.expense
                                  : Theme.of(context).colorScheme.primary)
                              : Colors.transparent,
                          border: Border.all(
                            color: _hasError
                                ? AppColors.expense
                                : Theme.of(context).colorScheme.primary,
                            width: 2,
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
              Column(
                children: [
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: row.map(_buildKey).toList(),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      SizedBox(
                        width: 74,
                        height: 74,
                        child: provider.biometricEnabled
                            ? IconButton(
                                onPressed: _tryBiometrics,
                                icon: Icon(
                                  Icons.fingerprint_rounded,
                                  size: 32,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      _buildKey('0'),
                      SizedBox(
                        width: 74,
                        height: 74,
                        child: IconButton(
                          onPressed: _onBackspace,
                          icon: const Icon(Icons.backspace_outlined, size: 26),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKey(String digit) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => _onDigit(digit),
      borderRadius: BorderRadius.circular(40),
      child: Container(
        width: 74,
        height: 74,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: isDark
              ? AppColors.darkSurfaceElevated
              : AppColors.lightSurfaceElevated,
        ),
        child: Text(
          digit,
          style: AppTheme.numericStyle.copyWith(fontSize: 26),
        ),
      ),
    );
  }
}
