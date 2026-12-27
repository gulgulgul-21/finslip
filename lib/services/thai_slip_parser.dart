import '../data/seed_data.dart';
import '../models/account_model.dart';
import '../models/merchant_rule_model.dart';
import '../models/transaction_model.dart';

class MiniQrResult {
  final bool isThaiBankSlipQr;
  final String? bankCode;
  final String? transRef;
  final double? qrAmount;
  final String rawPayload;

  const MiniQrResult({
    required this.isThaiBankSlipQr,
    this.bankCode,
    this.transRef,
    this.qrAmount,
    required this.rawPayload,
  });
}

class ParsedSlipData {
  final bool isLikelySlip;
  final double amount;
  final DateTime transactionDate;
  final String? bankCode;
  final String? bankName;
  final String? slipRefId;
  final String? merchantOrRecipient;
  final TransactionType suggestedType;
  final String suggestedCategoryId;
  final String suggestedAccountId;
  final String rawOcrText;
  final String? rawQrPayload;
  final double confidence;

  const ParsedSlipData({
    required this.isLikelySlip,
    required this.amount,
    required this.transactionDate,
    this.bankCode,
    this.bankName,
    this.slipRefId,
    this.merchantOrRecipient,
    required this.suggestedType,
    required this.suggestedCategoryId,
    required this.suggestedAccountId,
    required this.rawOcrText,
    this.rawQrPayload,
    required this.confidence,
  });
}

/// Pure-Dart offline parser for Thai bank slips combining:
/// 1. Bank of Thailand MiniQR EMVCo TLV decoding (100% deterministic bank + Ref ID)
/// 2. Multi-bank OCR text heuristics (amount, date/time with BE conversion, merchant, ref)
/// 3. Smart auto-categorization & wallet matching
class ThaiSlipParser {
  /// Parses a Bank of Thailand MiniQR slip verification payload or PromptPay QR.
  static MiniQrResult? parseQrPayload(String? payload) {
    if (payload == null || payload.trim().length < 16) return null;
    final clean = payload.trim();

    final topTlv = _parseTlv(clean);
    if (topTlv.isEmpty) return null;

    // Standard Thai Bank Slip Verification MiniQR:
    // Tag 00 contains nested TLV:
    //   Subtag 00 = "000001" (Slip Verification API ID)
    //   Subtag 01 = 3-digit sending bank code (e.g., "004" KBANK, "014" SCB)
    //   Subtag 02 = Unique Transaction Reference ID
    final tag00 = topTlv['00'];
    if (tag00 != null && tag00.length >= 10) {
      final subTlv = _parseTlv(tag00);
      if (subTlv['00'] == '000001' &&
          subTlv['01'] != null &&
          subTlv['02'] != null) {
        return MiniQrResult(
          isThaiBankSlipQr: true,
          bankCode: subTlv['01']!.trim(),
          transRef: subTlv['02']!.trim(),
          rawPayload: clean,
        );
      }
    }

    // Fallback: PromptPay EMVCo payment QR (Tag 00 = "01", Tag 54 = Amount)
    if (topTlv['00'] == '01' &&
        (topTlv.containsKey('29') || topTlv.containsKey('30'))) {
      final amountStr = topTlv['54'];
      final amount = amountStr != null ? double.tryParse(amountStr) : null;
      return MiniQrResult(
        isThaiBankSlipQr: false,
        qrAmount: amount,
        rawPayload: clean,
      );
    }

    return null;
  }

  /// Parses EMVCo Tag-Length-Value format (`TTLLVV...`).
  static Map<String, String> _parseTlv(String input) {
    final result = <String, String>{};
    int idx = 0;
    while (idx + 4 <= input.length) {
      final tag = input.substring(idx, idx + 2);
      final lenStr = input.substring(idx + 2, idx + 4);
      final len = int.tryParse(lenStr);
      if (len == null || len < 0 || idx + 4 + len > input.length) {
        break;
      }
      final val = input.substring(idx + 4, idx + 4 + len);
      result[tag] = val;
      idx += 4 + len;
    }
    return result;
  }

  /// Main parsing pipeline combining QR payload, OCR text, folder name, and file date.
  static ParsedSlipData parse({
    required String ocrText,
    List<String> qrPayloads = const [],
    String? albumName,
    DateTime? fallbackDate,
    List<MerchantRuleModel> merchantRules = const [],
    List<AccountModel> accounts = const [],
  }) {
    final lowerOcr = ocrText.toLowerCase();
    final lowerAlbum = (albumName ?? '').toLowerCase();

    // 1. Decode any QR payloads found on the image
    MiniQrResult? miniQr;
    for (final raw in qrPayloads) {
      final parsed = parseQrPayload(raw);
      if (parsed != null) {
        if (parsed.isThaiBankSlipQr) {
          miniQr = parsed;
          break;
        }
        miniQr ??= parsed;
      }
    }

    // 2. Identify Bank (Priority: MiniQR bank code -> OCR keywords -> Album hint)
    ThaiBankInfo? bankInfo;
    if (miniQr?.bankCode != null) {
      bankInfo = SeedData.bankByCode(miniQr!.bankCode);
    }
    if (bankInfo == null) {
      for (final bank in SeedData.thaiBanks) {
        if (bank.ocrKeywords.any((kw) => lowerOcr.contains(kw))) {
          bankInfo = bank;
          break;
        }
      }
    }
    if (bankInfo == null && lowerAlbum.isNotEmpty) {
      for (final bank in SeedData.thaiBanks) {
        if (bank.folderHints.any((hint) => lowerAlbum.contains(hint))) {
          bankInfo = bank;
          break;
        }
      }
    }

    // 3. Extract Transaction Amount
    final amount = _extractAmount(ocrText) ?? miniQr?.qrAmount ?? 0.0;

    // 4. Extract Reference ID
    final refId = miniQr?.transRef ?? _extractRefId(ocrText);

    // 5. Extract Date & Time (with Buddhist Era -> Gregorian support)
    final txDate = _extractDateTime(ocrText) ?? fallbackDate ?? DateTime.now();

    // 6. Extract Merchant / Recipient
    final merchant = _extractMerchant(ocrText, merchantRules);

    // 7. Determine if this image is genuinely a bank slip + calculate confidence
    double confidence = 0.0;
    if (miniQr != null && miniQr.isThaiBankSlipQr) confidence += 0.55;
    if (bankInfo != null) confidence += 0.20;
    if (amount > 0) confidence += 0.20;
    if (refId != null && refId.isNotEmpty) confidence += 0.10;
    if (_hasSlipKeywords(lowerOcr)) confidence += 0.15;
    if (_isKnownBankAlbum(lowerAlbum)) confidence += 0.15;
    confidence = confidence.clamp(0.0, 1.0);

    final isLikelySlip = (miniQr?.isThaiBankSlipQr == true && amount > 0) ||
        (miniQr?.isThaiBankSlipQr == true) ||
        (amount > 0 && confidence >= 0.45) ||
        (amount > 0 && _isKnownBankAlbum(lowerAlbum));

    // 8. Detect Expense vs Income
    final isIncome = lowerOcr.contains('received') ||
        lowerOcr.contains('deposit') ||
        lowerOcr.contains('เงินเข้า') ||
        lowerOcr.contains('รับโอน');
    final suggestedType =
        isIncome ? TransactionType.income : TransactionType.expense;

    // 9. Smart Auto-Categorization via Merchant Rules
    final suggestedCategoryId = _suggestCategory(
      searchText: '$ocrText ${merchant ?? ''}',
      type: suggestedType,
      rules: merchantRules,
    );

    // 10. Match Detected Bank -> User's Wallet/Account
    final suggestedAccountId = _matchAccount(
      bankCode: bankInfo?.code ?? miniQr?.bankCode,
      accounts: accounts,
    );

    return ParsedSlipData(
      isLikelySlip: isLikelySlip,
      amount: amount,
      transactionDate: txDate,
      bankCode: bankInfo?.code ?? miniQr?.bankCode,
      bankName: bankInfo?.nameTh ?? (miniQr?.bankCode != null ? 'Bank ${miniQr!.bankCode}' : null),
      slipRefId: refId,
      merchantOrRecipient: merchant,
      suggestedType: suggestedType,
      suggestedCategoryId: suggestedCategoryId,
      suggestedAccountId: suggestedAccountId,
      rawOcrText: ocrText,
      rawQrPayload: miniQr?.rawPayload,
      confidence: confidence,
    );
  }

  static bool _isKnownBankAlbum(String lowerAlbum) {
    if (lowerAlbum.isEmpty) return false;
    for (final bank in SeedData.thaiBanks) {
      if (bank.folderHints.any((h) => lowerAlbum.contains(h))) return true;
    }
    return lowerAlbum.contains('slip') || lowerAlbum.contains('e-slip');
  }

  static bool _hasSlipKeywords(String lowerOcr) {
    const keywords = [
      'transfer',
      'payment',
      'successful',
      'completed',
      'promptpay',
      'thb',
      'baht',
      'amount',
      'fee',
      'ref',
      'transaction',
      'biller',
      'scan to verify',
      'verify slip',
      'e-slip',
      'โอนเงินสำเร็จ',
      'จ่ายบิลสำเร็จ',
      'จำนวนเงิน',
      'ค่าธรรมเนียม',
      'รหัสอ้างอิง',
      'เลขที่รายการ',
    ];
    int hits = 0;
    for (final kw in keywords) {
      if (lowerOcr.contains(kw)) hits++;
      if (hits >= 2) return true;
    }
    return false;
  }

  static double? _extractAmount(String ocrText) {
    final lines = ocrText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final amountRegex = RegExp(
      r'(?:THB|Baht|฿|บาท)?\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\s*(?:THB|Baht|฿|บาท)?',
      caseSensitive: false,
    );

    double? bestAmount;
    int bestScore = -100;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      final prevLower = i > 0 ? lines[i - 1].toLowerCase() : '';

      // Skip obvious fee lines (usually 0.00)
      final isFeeLine = lower.contains('fee') ||
          lower.contains('ค่าธรรมเนียม') ||
          prevLower.contains('fee') ||
          prevLower.contains('ค่าธรรมเนียม');

      // Skip balance remaining lines
      final isBalanceLine = lower.contains('balance') ||
          lower.contains('ยอดคงเหลือ') ||
          prevLower.contains('balance');

      for (final match in amountRegex.allMatches(line)) {
        final rawNum = match.group(1);
        if (rawNum == null) continue;
        final cleaned = rawNum.replaceAll(',', '');
        final val = double.tryParse(cleaned);
        if (val == null || val <= 0 || val > 50000000) continue;

        int score = 10;
        if (isFeeLine) score -= 50;
        if (isBalanceLine) score -= 35;

        // Strong positive indicators
        if (lower.contains('thb') ||
            lower.contains('baht') ||
            lower.contains('฿') ||
            lower.contains('บาท')) {
          score += 30;
        }
        if (lower.contains('amount') ||
            lower.contains('total') ||
            lower.contains('จำนวน') ||
            prevLower.contains('amount') ||
            prevLower.contains('total') ||
            prevLower.contains('จำนวน')) {
          score += 25;
        }

        // Prefer standalone clean currency lines (very common in K PLUS / SCB slips)
        if (line.length <= 20) score += 10;

        // Slightly prefer larger non-fee amount when scores tie
        if (score > bestScore ||
            (score == bestScore && (bestAmount == null || val > bestAmount))) {
          bestScore = score;
          bestAmount = val;
        }
      }
    }

    return bestAmount;
  }

  static String? _extractRefId(String ocrText) {
    final patterns = [
      RegExp(
        r'(?:Ref(?:erence)?\s*(?:ID|No\.?|Code)?|Transaction\s*ID|Trans\.?\s*ID|เลขที่รายการ|รหัสอ้างอิง)\s*[:#\-]?\s*([A-Za-z0-9\-]{8,32})',
        caseSensitive: false,
      ),
      // KBank / SCB long alphanumeric transaction IDs (e.g., 0142512270845991823 or 202612270845SCB1234)
      RegExp(r'\b([0-9]{15,24})\b'),
      RegExp(r'\b([0-9]{8,14}[A-Z]{2,6}[0-9]{4,12})\b'),
    ];

    for (final regex in patterns) {
      final match = regex.firstMatch(ocrText);
      if (match != null && match.groupCount >= 1) {
        final candidate = match.group(1)!.trim();
        if (candidate.length >= 8) return candidate;
      }
    }
    return null;
  }

  static DateTime? _extractDateTime(String ocrText) {
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
      'ม.ค.': 1, 'ก.พ.': 2, 'มี.ค.': 3, 'เม.ย.': 4, 'พ.ค.': 5, 'มิ.ย.': 6,
      'ก.ค.': 7, 'ส.ค.': 8, 'ก.ย.': 9, 'ต.ค.': 10, 'พ.ย.': 11, 'ธ.ค.': 12,
    };

    // Extract time (HH:mm or HH:mm:ss)
    int hour = DateTime.now().hour;
    int minute = DateTime.now().minute;
    final timeMatch = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?\b')
        .firstMatch(ocrText);
    if (timeMatch != null) {
      hour = int.parse(timeMatch.group(1)!);
      minute = int.parse(timeMatch.group(2)!);
    }

    // Pattern 1: "27 Dec 2026" or "27 Dec 69" or "27 ธ.ค. 69"
    final textDateMatch = RegExp(
      r'\b([0-3]?\d)\s+(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec|ม\.ค\.|ก\.พ\.|มี\.ค\.|เม\.ย\.|พ\.ค\.|มิ\.ย\.|ก\.ค\.|ส\.ค\.|ก\.ย\.|ต\.ค\.|พ\.ย\.|ธ\.ค\.)\.?\s+(\d{2,4})\b',
      caseSensitive: false,
    ).firstMatch(ocrText);

    if (textDateMatch != null) {
      final day = int.tryParse(textDateMatch.group(1)!);
      final monKey = textDateMatch.group(2)!.toLowerCase();
      final month = months[monKey] ?? months['$monKey.'];
      final rawYear = int.tryParse(textDateMatch.group(3)!);
      if (day != null && month != null && rawYear != null) {
        final year = _normalizeYear(rawYear);
        if (day >= 1 && day <= 31 && year >= 2015 && year <= 2035) {
          return DateTime(year, month, day, hour, minute);
        }
      }
    }

    // Pattern 2: "27/12/2026" or "27-12-2569"
    final slashDateMatch = RegExp(
      r'\b([0-3]?\d)[/\-]([01]?\d)[/\-](\d{2,4})\b',
    ).firstMatch(ocrText);
    if (slashDateMatch != null) {
      final day = int.tryParse(slashDateMatch.group(1)!);
      final month = int.tryParse(slashDateMatch.group(2)!);
      final rawYear = int.tryParse(slashDateMatch.group(3)!);
      if (day != null && month != null && rawYear != null) {
        final year = _normalizeYear(rawYear);
        if (day >= 1 &&
            day <= 31 &&
            month >= 1 &&
            month <= 12 &&
            year >= 2015 &&
            year <= 2035) {
          return DateTime(year, month, day, hour, minute);
        }
      }
    }

    return null;
  }

  /// Converts 4-digit Buddhist Era (e.g. 2569 -> 2026) or 2-digit BE/CE years
  /// (e.g. 69 -> 2026, 26 -> 2026) to Gregorian year.
  static int _normalizeYear(int rawYear) {
    if (rawYear >= 2500) {
      return rawYear - 543;
    }
    if (rawYear < 100) {
      if (rawYear >= 55) {
        // 2-digit Thai Buddhist Era year (e.g., 68 = 2568 = 2025, 69 = 2569 = 2026)
        return (2500 + rawYear) - 543;
      }
      return 2000 + rawYear;
    }
    return rawYear;
  }

  static String? _extractMerchant(
    String ocrText,
    List<MerchantRuleModel> rules,
  ) {
    final lines = ocrText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    // 1. Check explicit label lines ("To:", "Merchant:", "Biller:", "ไปยัง")
    final labelRegex = RegExp(
      r'^(?:To|Recipient|Merchant|Biller|Pay\s*to|ไปยัง|ผู้รับเงิน)\s*[:\-]?\s*(.*)$',
      caseSensitive: false,
    );
    for (int i = 0; i < lines.length; i++) {
      final match = labelRegex.firstMatch(lines[i]);
      if (match != null) {
        final inline = match.group(1)?.trim() ?? '';
        if (inline.length >= 2 && !_isMaskedAccount(inline)) {
          return inline;
        }
        if (i + 1 < lines.length && !_isMaskedAccount(lines[i + 1])) {
          return lines[i + 1];
        }
      }
    }

    // 2. Match known merchant rule keywords cleanly
    final lowerOcr = ocrText.toLowerCase();
    for (final rule in rules) {
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isNotEmpty && lowerOcr.contains(kw)) {
        for (final line in lines) {
          if (line.toLowerCase().contains(kw) && line.length <= 45) {
            return line;
          }
        }
        return rule.keyword;
      }
    }

    return null;
  }

  static bool _isMaskedAccount(String text) {
    final lower = text.toLowerCase();
    return lower.contains('xxx') ||
        RegExp(r'^[0-9\-\s\*xX]+$').hasMatch(text.trim());
  }

  static String _suggestCategory({
    required String searchText,
    required TransactionType type,
    required List<MerchantRuleModel> rules,
  }) {
    if (type == TransactionType.income) {
      return 'cat_refund';
    }
    final lower = searchText.toLowerCase();
    for (final rule in rules) {
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isNotEmpty && lower.contains(kw)) {
        return rule.categoryId;
      }
    }
    return 'cat_other_exp';
  }

  static String _matchAccount({
    required String? bankCode,
    required List<AccountModel> accounts,
  }) {
    if (accounts.isEmpty) return 'acc_kbank';
    if (bankCode != null && bankCode.isNotEmpty) {
      for (final acc in accounts) {
        if (acc.bankCode == bankCode) return acc.id;
      }
    }
    return accounts.first.id;
  }
}
