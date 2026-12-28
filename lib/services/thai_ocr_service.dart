import 'dart:io';

import 'package:flutter/services.dart';

/// 100% Offline Thai + English OCR bridge backed by Tesseract 5.5 (Tesseract4Android)
/// with bundled `tessdata_fast` (`tha.traineddata` + `eng.traineddata`).
/// Gracefully returns `null` on unsupported platforms or during unit tests.
class ThaiOcrService {
  static const MethodChannel _channel = MethodChannel('com.finslip/thai_ocr');

  static bool _unavailable = false;

  /// Runs offline `tha+eng` OCR on the given local image file path.
  /// Returns recognized UTF-8 text (with full Thai script support), or `null` if unavailable.
  static Future<String?> recognizeText(String imagePath) async {
    if (_unavailable) return null;
    if (!Platform.isAndroid) return null;
    try {
      final result = await _channel.invokeMethod<String>(
        'recognizeThaiText',
        {'imagePath': imagePath},
      );
      if (result == null || result.trim().isEmpty) return null;
      return result;
    } on MissingPluginException {
      _unavailable = true;
      return null;
    } catch (_) {
      return null;
    }
  }
}
