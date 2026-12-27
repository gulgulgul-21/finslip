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
/// 2. Multi-bank OCR heuristics tuned for BOTH Thai-language and English slips
///    (handles Latin ML Kit output on Thai slips via structural fingerprints:
///    masked account numbers, 0.00 fee pairs, ref IDs, time + currency formats)
/// 3. Smart auto-categorization & wallet matching
class ThaiSlipParser {
  /// Parses a Bank of Thailand MiniQR slip verification payload or PromptPay QR.
  static MiniQrResult? parseQrPayload(String? payload) {
    if (payload == null) return null;
    final clean = payload.replaceAll(RegExp(r'[\r\n\t]'), '').trim();
    if (clean.length < 16) return null;

    final topTlv = _parseTlv(clean);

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

    // Resilient fallback regex for Bank of Thailand MiniQR in case of minor padding
    final botMatch = RegExp(r'00060000010103(\d{3})02(\d{2})([A-Za-z0-9\-]+)')
        .firstMatch(clean);
    if (botMatch != null) {
      final bankCode = botMatch.group(1)!;
      final refLen = int.tryParse(botMatch.group(2)!) ?? 0;
      final rest = botMatch.group(3)!;
      final refId = (refLen > 0 && refLen <= rest.length)
          ? rest.substring(0, refLen)
          : rest;
      return MiniQrResult(
        isThaiBankSlipQr: true,
        bankCode: bankCode,
        transRef: refId,
        rawPayload: clean,
      );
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

  /// Main parsing pipeline combining QR payload, OCR text, image dimensions,
  /// album name, and file date.
  static ParsedSlipData parse({
    required String ocrText,
    List<String> qrPayloads = const [],
    String? albumName,
    DateTime? fallbackDate,
    int? imageWidth,
    int? imageHeight,
    List<MerchantRuleModel> merchantRules = const [],
    List<AccountModel> accounts = const [],
  }) {
    final normalizedOcr = _normalizeOcrText(ocrText);
    final lowerOcr = normalizedOcr.toLowerCase();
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

    // 2. Extract Reference ID early (also helps identify bank if OCR missed logo)
    final refId = miniQr?.transRef ?? _extractRefId(normalizedOcr);

    // 3. Identify Bank (Priority: MiniQR -> OCR keywords -> Album -> Ref pattern)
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
    bankInfo ??= _inferBankFromRefId(refId);

    // 4. Extract Transaction Amount (resilient to Thai OCR noise)
    final amount = _extractAmount(normalizedOcr) ?? miniQr?.qrAmount ?? 0.0;

    // 5. Extract Date & Time (with Buddhist Era -> Gregorian support)
    final txDate =
        _extractDateTime(normalizedOcr) ?? fallbackDate ?? DateTime.now();

    // 6. Extract Merchant / Recipient
    final merchant = _extractMerchant(normalizedOcr, merchantRules);

    // 7. Structural Thai Bank Slip Fingerprints (critical for Thai-language slips
    //    where ML Kit Latin OCR reads digits, masked accounts, times, and 0.00 fee
    //    even without Thai script!)
    final hasMaskedAccount = _hasMaskedAccountPattern(normalizedOcr);
    final hasZeroFee = _hasZeroFeePattern(normalizedOcr);
    final hasTime = _hasTimePattern(normalizedOcr);
    final hasSlipKeywords = _hasSlipKeywords(lowerOcr);
    final isKnownBankAlbum = _isKnownBankAlbum(lowerAlbum);
    final isPortraitSlipShape = imageWidth != null &&
        imageHeight != null &&
        imageWidth > 0 &&
        imageHeight > 0 &&
        (imageHeight / imageWidth) >= 1.1 &&
        (imageHeight / imageWidth) <= 3.2;

    double confidence = 0.0;
    if (miniQr != null && miniQr.isThaiBankSlipQr) confidence += 0.60;
    if (bankInfo != null) confidence += 0.22;
    if (amount > 0) confidence += 0.20;
    if (hasMaskedAccount) confidence += 0.28;
    if (hasZeroFee && amount > 0) confidence += 0.18;
    if (refId != null && refId.isNotEmpty) confidence += 0.15;
    if (hasSlipKeywords) confidence += 0.18;
    if (isKnownBankAlbum) confidence += 0.25;
    if (hasTime && amount > 0) confidence += 0.08;
    if (isPortraitSlipShape && amount > 0) confidence += 0.05;
    confidence = confidence.clamp(0.0, 1.0);

    // Accept if MiniQR is valid OR if strong structural Thai slip fingerprint matches
    final bool hasThaiSlipStructure = amount > 0 &&
        (hasMaskedAccount ||
            (hasZeroFee && (hasTime || refId != null)) ||
            (bankInfo != null && (hasTime || refId != null || hasSlipKeywords)));

    final isLikelySlip = (miniQr?.isThaiBankSlipQr == true) ||
        isKnownBankAlbum && (amount > 0 || refId != null || hasMaskedAccount) ||
        hasThaiSlipStructure ||
        (amount > 0 && confidence >= 0.42);

    // 8. Detect Expense vs Income
    final isIncome = lowerOcr.contains('received') ||
        lowerOcr.contains('deposit') ||
        lowerOcr.contains('เงินเข้า') ||
        lowerOcr.contains('รับโอน');
    final suggestedType =
        isIncome ? TransactionType.income : TransactionType.expense;

    // 9. Smart Auto-Categorization via Merchant Rules
    final suggestedCategoryId = _suggestCategory(
      searchText: '$normalizedOcr ${merchant ?? ''}',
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
      bankName: bankInfo?.nameTh ??
          (miniQr?.bankCode != null ? 'Bank ${miniQr!.bankCode}' : null),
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

  /// Cleans common ML Kit Latin OCR misreads on numeric currency strings.
  static String _normalizeOcrText(String input) {
    // Fix spaces around decimal point in currency like "1,250 .00" or "500. 00"
    var text = input.replaceAllMapped(
      RegExp(r'(\d)\s*\.\s*(\d{2})\b'),
      (m) => '${m.group(1)}.${m.group(2)}',
    );
    // Fix letter O/o misread as 0 in decimals like "500.0O" or "1,250.OO"
    text = text.replaceAllMapped(
      RegExp(r'(\d)\.([0Oo]{2})\b'),
      (m) => '${m.group(1)}.00',
    );
    return text;
  }

  static ThaiBankInfo? _inferBankFromRefId(String? refId) {
    if (refId == null || refId.isEmpty) return null;
    final upper = refId.toUpperCase();
    if (upper.contains('SCB') || upper.startsWith('202') && upper.contains('SCB')) {
      return SeedData.bankByCode('014');
    }
    if (upper.contains('KTB')) return SeedData.bankByCode('006');
    if (upper.contains('BBL')) return SeedData.bankByCode('002');
    if (upper.contains('BAY') || upper.contains('KMA')) {
      return SeedData.bankByCode('025');
    }
    if (upper.contains('TTB')) return SeedData.bankByCode('011');
    if (upper.contains('GSB') || upper.contains('MYMO')) {
      return SeedData.bankByCode('030');
    }
    // K PLUS e-Slip transaction IDs typically start with 014/015/016 + 16+ digits
    if (RegExp(r'^01[4-9]\d{15,20}$').hasMatch(upper)) {
      return SeedData.bankByCode('004');
    }
    return null;
  }

  static bool _hasMaskedAccountPattern(String text) {
    // Matches Thai bank masked accounts like:
    // xxx-x-x1234-x, xxx-xxx123-4, x-1234, 08x-xxx-1234, XXXX1234, ***-***-1234
    return RegExp(
      r'(?:[xX\*]{2,4}[\-\s]?[xX\*0-9]{1,4}[\-\s]?[xX\*0-9]{2,5}|[xX\*]\-\d{4}|0\d[xX\*]\-[xX\*]{3}\-\d{4})',
    ).hasMatch(text);
  }

  static bool _hasZeroFeePattern(String text) {
    return RegExp(r'(?:^|\s)0\.00(?:\s|$|[^\d])', multiLine: true)
        .hasMatch(text);
  }

  static bool _hasTimePattern(String text) {
    return RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b').hasMatch(text);
  }

  static bool _isKnownBankAlbum(String lowerAlbum) {
    if (lowerAlbum.isEmpty) return false;
    for (final bank in SeedData.thaiBanks) {
      if (bank.folderHints.any((h) => lowerAlbum.contains(h))) return true;
    }
    return lowerAlbum.contains('slip') ||
        lowerAlbum.contains('e-slip') ||
        lowerAlbum.contains('eslip') ||
        lowerAlbum.contains('receipt');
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
      'k+',
      'k plus',
      'scb',
      'krungthai',
      'bangkok bank',
      'krungsri',
      'ttb',
      'mymo',
      'truemoney',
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

    // Matches standard 2-decimal currency amounts like 1,250.00 or 45.50
    // Not preceded/followed by another digit or dash (avoids ref IDs & dates)
    final amountRegex = RegExp(
      r'(?<![0-9\-/])([0-9]{1,3}(?:,[0-9]{3})+\.[0-9]{2}|[0-9]{1,7}\.[0-9]{2})(?![0-9])',
    );

    double? bestAmount;
    int bestScore = -100;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      final prevLower = i > 0 ? lines[i - 1].toLowerCase() : '';

      // Skip obvious fee lines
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

        int score = 12;
        if (isFeeLine) score -= 50;
        if (isBalanceLine) score -= 35;

        // Strong positive indicators (including Thai currency markers)
        if (lower.contains('thb') ||
            lower.contains('baht') ||
            lower.contains('฿') ||
            lower.contains('บาท')) {
          score += 32;
        }
        if (lower.contains('amount') ||
            lower.contains('total') ||
            lower.contains('จำนวน') ||
            prevLower.contains('amount') ||
            prevLower.contains('total') ||
            prevLower.contains('จำนวน')) {
          score += 25;
        }

        // Thai slips read with Latin OCR often render "1,250.00 บาท" as
        // a short line like "1,250.00 un" or "1,250.00"
        if (line.length <= 24) score += 14;

        // Comma-formatted currency (e.g. 1,250.00) is almost always a real money amount
        if (rawNum.contains(',')) score += 10;

        // Penalize lines that look like coordinates/versions or long ref strings
        if (line.length > 42) score -= 12;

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
      // KBank / SCB / KTB long numeric or alphanumeric transaction IDs
      RegExp(r'\b([0-9]{14,25})\b'),
      RegExp(r'\b([0-9]{6,14}[A-Z]{2,8}[0-9A-Z]{4,14})\b'),
      RegExp(r'\b([A-Z]{1,4}[0-9]{10,22})\b'),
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
