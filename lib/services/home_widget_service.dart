import 'dart:io';

import 'package:flutter/services.dart';

/// Pushes current monthly financial summary to the native Android Home Screen Widget.
/// Gracefully no-ops in unit tests and non-Android platforms.
class HomeWidgetService {
  static const MethodChannel _channel = MethodChannel('com.finslip/widget');
  static bool _unavailable = false;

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
  }) async {
    if (_unavailable) return;
    if (!Platform.isAndroid) return;
    try {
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
        'recent1Title': recentItems.isNotEmpty ? recentItems[0]['title'] ?? '' : '',
        'recent1Amount': recentItems.isNotEmpty ? recentItems[0]['amount'] ?? '' : '',
        'recent2Title': recentItems.length > 1 ? recentItems[1]['title'] ?? '' : '',
        'recent2Amount': recentItems.length > 1 ? recentItems[1]['amount'] ?? '' : '',
        'recent3Title': recentItems.length > 2 ? recentItems[2]['title'] ?? '' : '',
        'recent3Amount': recentItems.length > 2 ? recentItems[2]['amount'] ?? '' : '',
        'budgetLeftLabel': budgetLeftLabel,
        'budgetRightLabel': budgetRightLabel,
        'budgetPercent': budgetPercent.clamp(0, 100),
      });
    } on MissingPluginException {
      _unavailable = true;
    } catch (_) {
      // Non-fatal
    }
  }
}
