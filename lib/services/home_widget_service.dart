import 'dart:io';

import 'package:flutter/services.dart';

/// Pushes current monthly financial summary, Investment/FX portfolio, and Bill To-Do
/// to all sizes of the native Android Home Screen Widget.
/// Gracefully no-ops in unit tests and non-Android platforms.
class HomeWidgetService {
  static const MethodChannel _channel = MethodChannel('com.finslip/widget');
  static bool _unavailable = false;

  static void listenQuickActions(void Function(String action) onAction) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onQuickAction' && call.arguments is String) {
        onAction(call.arguments as String);
      }
    });
    _channel
        .invokeMethod<String?>('getInitialQuickAction')
        .then((action) {
      if (action != null && action.isNotEmpty) {
        onAction(action);
      }
    }).catchError((_) {});
  }

  static Future<void> updateWidget({
    required String title,
    required String monthLabel,
    required String txCountLabel,
    required String netLabel,
    required String netAmount,
    required bool isNetPositive,
    required String incomeText,
    required String expenseText,
    required String recentTitle,
    required List<Map<String, String>> recentItems,
    required String budgetLeftLabel,
    required String budgetRightLabel,
    required int budgetPercent,
    bool isOverBudget = false,
    required String investLabel,
    required String investAmount,
    required String investFxLabel,
    required String todoLabel,
    required String todoStatus,
    required String todoRemaining,
  }) async {
    if (_unavailable) return;
    if (!Platform.isAndroid) return;
    try {
      String itemField(int idx, String key) =>
          recentItems.length > idx ? (recentItems[idx][key] ?? '') : '';

      await _channel.invokeMethod('updateWidget', {
        'title': title,
        'monthLabel': monthLabel,
        'txCountLabel': txCountLabel,
        'netLabel': netLabel,
        'netAmount': netAmount,
        'isNetPositive': isNetPositive,
        'incomeText': incomeText,
        'expenseText': expenseText,
        'recentTitle': recentTitle,
        'recent1Title': itemField(0, 'title'),
        'recent1Amount': itemField(0, 'amount'),
        'recent2Title': itemField(1, 'title'),
        'recent2Amount': itemField(1, 'amount'),
        'recent3Title': itemField(2, 'title'),
        'recent3Amount': itemField(2, 'amount'),
        'recent4Title': itemField(3, 'title'),
        'recent4Amount': itemField(3, 'amount'),
        'recent5Title': itemField(4, 'title'),
        'recent5Amount': itemField(4, 'amount'),
        'budgetLeftLabel': budgetLeftLabel,
        'budgetRightLabel': budgetRightLabel,
        'budgetPercent': budgetPercent.clamp(0, 100),
        'isOverBudget': isOverBudget,
        'investLabel': investLabel,
        'investAmount': investAmount,
        'investFxLabel': investFxLabel,
        'todoLabel': todoLabel,
        'todoStatus': todoStatus,
        'todoRemaining': todoRemaining,
      });
    } on MissingPluginException {
      _unavailable = true;
    } catch (_) {
      // Non-fatal
    }
  }
}
