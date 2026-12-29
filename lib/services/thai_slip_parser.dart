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
  final String? senderName;
  final String? merchantOrRecipient;
  final String? memo;
  final TransactionType suggestedType;
  final String suggestedCategoryId;
  final String suggestedAccountId;
  final String? suggestedToAccountId;
  final String? foreignCurrency;
  final double? foreignAmount;
  final double? exchangeRate;
  final String classificationReason;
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
    this.senderName,
    this.merchantOrRecipient,
    this.memo,
    required this.suggestedType,
    required this.suggestedCategoryId,
    required this.suggestedAccountId,
    this.suggestedToAccountId,
    this.foreignCurrency,
    this.foreignAmount,
    this.exchangeRate,
    required this.classificationReason,
    required this.rawOcrText,
    this.rawQrPayload,
    required this.confidence,
  });
}

/// Pure-Dart offline parser for Thai bank slips & FX exchange receipts (e.g. Dime! THB->USD):
/// 1. Bank of Thailand MiniQR EMVCo TLV decoding (100% deterministic bank + Ref ID)
/// 2. ML Kit Latin OCR for crisp numbers, FX exchange rates, dates (including AM/PM & BE years), and refs
/// 3. Automatic FX Exchange & Offshore Investment slip recognition (Dime!, KKP, FCD, InnovestX)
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

    // Resilient fallback regex for Bank of Thailand MiniQR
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

  /// Main parsing pipeline combining QR payload, ML Kit OCR, FX exchange receipt parsing,
  /// dimensions, album name, owner keywords, accounts (with last4), and merchant rules.
  static ParsedSlipData parse({
    required String ocrText,
    String? thaiOcrText,
    List<String> qrPayloads = const [],
    String? albumName,
    DateTime? fallbackDate,
    int? imageWidth,
    int? imageHeight,
    List<MerchantRuleModel> merchantRules = const [],
    List<AccountModel> accounts = const [],
    List<String> ownerNameKeywords = const [],
    List<String> ownAccountLast4 = const [],
    bool amountOnly = false,
  }) {
    final normalizedLatin = _normalizeOcrText(ocrText);
    final normalizedThai =
        (!amountOnly && thaiOcrText != null && thaiOcrText.trim().isNotEmpty)
            ? _normalizeOcrText(thaiOcrText)
            : '';

    // Primary text for Thai names/memos prefers Tesseract Thai OCR when available
    final primaryText =
        normalizedThai.isNotEmpty ? normalizedThai : normalizedLatin;
    final combinedOcr = normalizedThai.isNotEmpty
        ? '$normalizedThai\n$normalizedLatin'
        : normalizedLatin;
    final lowerCombined = combinedOcr.toLowerCase();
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

    // 2. Extract Reference ID (ML Kit Latin is super sharp on alphanumeric refs & Dime! Order IDs)
    final refId = miniQr?.transRef ??
        _extractRefId(normalizedLatin) ??
        _extractRefId(normalizedThai);

    // 3. Identify Bank (MiniQR -> OCR keywords -> Album -> Ref pattern)
    ThaiBankInfo? bankInfo;
    if (miniQr?.bankCode != null) {
      bankInfo = SeedData.bankByCode(miniQr!.bankCode);
    }
    if (bankInfo == null) {
      for (final bank in SeedData.thaiBanks) {
        if (bank.ocrKeywords.any((kw) => lowerCombined.contains(kw))) {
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

    // 3b. Detect FX Currency Exchange / Offshore Investment Slip (e.g. Dime! THB -> USD)
    final fxSlip = _extractFxExchange(combinedOcr, lowerCombined);

    // 4. Extract Transaction Amount (FX THB amount takes priority on FX slips so rate is never picked)
    final amount = fxSlip?.thbAmount ??
        _extractAmount(normalizedLatin) ??
        _extractAmount(normalizedThai) ??
        miniQr?.qrAmount ??
        0.0;

    // 5. Extract Date & Time (handles 12-hour AM/PM and Buddhist Era years)
    final txDate = _extractDateTime(primaryText) ??
        _extractDateTime(normalizedLatin) ??
        fallbackDate ??
        DateTime.now();

    // 6. Structural Thai Bank Slip & FX Receipt Fingerprints
    final maskedLast4List = _extractMaskedAccountLast4(
      normalizedLatin.isNotEmpty ? normalizedLatin : primaryText,
    );
    final hasMaskedAccount = maskedLast4List.isNotEmpty ||
        _hasMaskedAccountPattern(combinedOcr);
    final hasZeroFee = _hasZeroFeePattern(combinedOcr);
    final hasTime = _hasTimePattern(combinedOcr);
    final hasSlipKeywords = _hasSlipKeywords(lowerCombined);
    final isKnownBankAlbum = _isKnownBankAlbum(lowerAlbum);
    final isPortraitSlipShape = imageWidth != null &&
        imageHeight != null &&
        imageWidth > 0 &&
        imageHeight > 0 &&
        (imageHeight / imageWidth) >= 1.1 &&
        (imageHeight / imageWidth) <= 4.5;

    double confidence = 0.0;
    if (miniQr != null && miniQr.isThaiBankSlipQr) confidence += 0.60;
    if (fxSlip != null) confidence += 0.72;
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

    final bool hasThaiSlipStructure = amount > 0 &&
        (fxSlip != null ||
            hasMaskedAccount ||
            (hasZeroFee && (hasTime || refId != null)) ||
            (bankInfo != null && (hasTime || refId != null || hasSlipKeywords)));

    final isLikelySlip = (miniQr?.isThaiBankSlipQr == true) ||
        (fxSlip != null && amount > 0) ||
        isKnownBankAlbum && (amount > 0 || refId != null || hasMaskedAccount) ||
        hasThaiSlipStructure ||
        (amount > 0 && confidence >= 0.42);

    // 7. Default source account
    final sourceAccountId = _matchAccount(
      bankCode: bankInfo?.code ?? miniQr?.bankCode,
      accounts: accounts,
    );

    // FX Exchange Slip (e.g. Dime! THB -> USD Offshore Investment):
    // Auto-log straight into Investment Mode with exact THB, USD, and Exchange Rate!
    if (fxSlip != null && amount > 0) {
      return ParsedSlipData(
        isLikelySlip: isLikelySlip,
        amount: amount,
        transactionDate: txDate,
        bankCode: bankInfo?.code ?? miniQr?.bankCode ?? (fxSlip.platformName == 'Dime!' ? '069' : null),
        bankName: fxSlip.platformName ??
            bankInfo?.shortName ??
            (miniQr?.bankCode != null ? 'Bank ${miniQr!.bankCode}' : null),
        slipRefId: refId,
        senderName: null,
        merchantOrRecipient: fxSlip.platformName,
        memo: null,
        suggestedType: TransactionType.invest,
        suggestedCategoryId:
            fxSlip.isOffshoreInvestment ? 'cat_inv_us_stock' : 'cat_inv_fx',
        suggestedAccountId: sourceAccountId,
        suggestedToAccountId: null,
        foreignCurrency: fxSlip.foreignCurrency,
        foreignAmount: fxSlip.foreignAmount,
        exchangeRate: fxSlip.exchangeRate,
        classificationReason: fxSlip.isOffshoreInvestment
            ? 'แลกเงินลงทุนต่างประเทศ (${fxSlip.foreignCurrency})'
            : 'แลกเปลี่ยนเงินตราต่างประเทศ (${fxSlip.foreignCurrency})',
        rawOcrText: amountOnly ? '' : combinedOcr,
        rawQrPayload: miniQr?.rawPayload,
        confidence: confidence,
      );
    }

    // Amount-only mode: read only amount + date + bank + ref; let user classify/describe cleanly!
    if (amountOnly) {
      return ParsedSlipData(
        isLikelySlip: isLikelySlip,
        amount: amount,
        transactionDate: txDate,
        bankCode: bankInfo?.code ?? miniQr?.bankCode,
        bankName: bankInfo?.shortName ??
            (miniQr?.bankCode != null ? 'Bank ${miniQr!.bankCode}' : null),
        slipRefId: refId,
        senderName: null,
        merchantOrRecipient: null,
        memo: null,
        suggestedType: TransactionType.expense,
        suggestedCategoryId: 'cat_other_exp',
        suggestedAccountId: sourceAccountId,
        suggestedToAccountId: null,
        classificationReason: '',
        rawOcrText: '',
        rawQrPayload: miniQr?.rawPayload,
        confidence: confidence,
      );
    }

    // 8. Extract Memo / Note (บันทึกช่วยจำ / Memo)
    final memo = _extractMemo(primaryText) ?? _extractMemo(normalizedLatin);

    // 9. Extract Sender & Recipient/Merchant
    final parties = _extractSenderAndReceiver(
      primaryText: primaryText,
      latinText: normalizedLatin,
      rules: merchantRules,
    );
    final senderName = parties.sender;
    final merchant = parties.receiver;

    // 10. Classify: Own-Account Transfer vs Real Spending (Expense) vs Income
    final classification = _classifyTransaction(
      normalizedOcr: combinedOcr,
      lowerOcr: lowerCombined,
      senderName: senderName,
      merchant: merchant,
      memo: memo,
      maskedLast4List: maskedLast4List,
      defaultSourceAccountId: sourceAccountId,
      accounts: accounts,
      merchantRules: merchantRules,
      ownerNameKeywords: ownerNameKeywords,
      ownAccountLast4: ownAccountLast4,
    );

    // 11. Smart Auto-Categorization
    final suggestedCategoryId = _suggestCategory(
      searchText: '${memo ?? ''} ${merchant ?? ''} $combinedOcr',
      type: classification.type,
      rules: merchantRules,
    );

    return ParsedSlipData(
      isLikelySlip: isLikelySlip,
      amount: amount,
      transactionDate: txDate,
      bankCode: bankInfo?.code ?? miniQr?.bankCode,
      bankName: bankInfo?.shortName ??
          (miniQr?.bankCode != null ? 'Bank ${miniQr!.bankCode}' : null),
      slipRefId: refId,
      senderName: senderName,
      merchantOrRecipient: merchant,
      memo: memo,
      suggestedType: classification.type,
      suggestedCategoryId: suggestedCategoryId,
      suggestedAccountId: classification.fromAccountId,
      suggestedToAccountId: classification.toAccountId,
      classificationReason: classification.reason,
      rawOcrText: combinedOcr,
      rawQrPayload: miniQr?.rawPayload,
      confidence: confidence,
    );
  }

  /// Classifies a bank slip into:
  /// - `TransactionType.transfer` (moving money between own accounts / wallets)
  /// - `TransactionType.expense` (real spending: merchants, bills, other people)
  /// - `TransactionType.income` (incoming deposit / refund)
  static ({
    TransactionType type,
    String fromAccountId,
    String? toAccountId,
    String reason,
  }) _classifyTransaction({
    required String normalizedOcr,
    required String lowerOcr,
    required String? senderName,
    required String? merchant,
    required String? memo,
    required List<String> maskedLast4List,
    required String defaultSourceAccountId,
    required List<AccountModel> accounts,
    required List<MerchantRuleModel> merchantRules,
    required List<String> ownerNameKeywords,
    List<String> ownAccountLast4 = const [],
  }) {
    String fromAccountId = defaultSourceAccountId;

    // A0. Match standalone own-account last-4 list
    final cleanOwnLast4 = ownAccountLast4
        .map((e) => e.replaceAll(RegExp(r'[^0-9]'), ''))
        .where((e) => e.length >= 3)
        .toList();

    if (cleanOwnLast4.isNotEmpty && maskedLast4List.isNotEmpty) {
      bool isOwn(String digits) => cleanOwnLast4
          .any((o) => o == digits || o.endsWith(digits) || digits.endsWith(o));

      if (maskedLast4List.length >= 2 && isOwn(maskedLast4List[1])) {
        return (
          type: TransactionType.transfer,
          fromAccountId: fromAccountId,
          toAccountId: null,
          reason: 'โอนเข้าบัญชีตัวเอง (เลขท้าย ${maskedLast4List[1]})',
        );
      }
      final ownHits = maskedLast4List.where(isOwn).toSet();
      if (ownHits.length >= 2) {
        return (
          type: TransactionType.transfer,
          fromAccountId: fromAccountId,
          toAccountId: null,
          reason: 'โอนระหว่างบัญชีตัวเอง (${ownHits.join(" → ")})',
        );
      }
    }

    // A. Match extracted masked account last-4 digits against user's own accounts
    final matchedAccounts = <AccountModel>[];
    for (final digits in maskedLast4List) {
      final hit = _findAccountByLast4(accounts, digits);
      if (hit != null && !matchedAccounts.any((a) => a.id == hit.id)) {
        matchedAccounts.add(hit);
      }
    }

    if (matchedAccounts.length >= 2) {
      final src = matchedAccounts[0];
      final dst = matchedAccounts[1];
      return (
        type: TransactionType.transfer,
        fromAccountId: src.id,
        toAccountId: dst.id,
        reason: 'โอนระหว่างบัญชีตัวเอง (${src.name} → ${dst.name})',
      );
    }

    if (maskedLast4List.length >= 2) {
      final senderMatch = _findAccountByLast4(accounts, maskedLast4List[0]);
      final receiverMatch = _findAccountByLast4(accounts, maskedLast4List[1]);
      if (senderMatch != null) {
        fromAccountId = senderMatch.id;
      }
      if (receiverMatch != null && receiverMatch.id != fromAccountId) {
        return (
          type: TransactionType.transfer,
          fromAccountId: fromAccountId,
          toAccountId: receiverMatch.id,
          reason: 'โอนเข้าบัญชีตัวเอง (${receiverMatch.name})',
        );
      }
    } else if (matchedAccounts.length == 1 &&
        matchedAccounts.first.id != defaultSourceAccountId &&
        maskedLast4List.length == 1) {
      return (
        type: TransactionType.transfer,
        fromAccountId: defaultSourceAccountId,
        toAccountId: matchedAccounts.first.id,
        reason: 'โอนเข้าบัญชีตัวเอง (${matchedAccounts.first.name})',
      );
    }

    final bool isBillOrMerchant = _hasBillOrMerchantSignals(lowerOcr);

    // B. ZERO-CONFIG AUTOMATIC SELF-TRANSFER DETECTION!
    // Compare Thai/English Sender Name vs Receiver Name directly on the slip.
    if (!isBillOrMerchant &&
        senderName != null &&
        merchant != null &&
        _isSamePersonName(senderName, merchant)) {
      final fallbackTo = _pickAlternativeAccount(accounts, fromAccountId);
      return (
        type: TransactionType.transfer,
        fromAccountId: fromAccountId,
        toAccountId: fallbackTo?.id,
        reason: 'โอนบัญชีตัวเอง (ชื่อผู้โอน-ผู้รับตรงกัน)',
      );
    }

    // Check strong merchant/memo rules
    final bool matchedKnownMerchant = _matchesMerchantRule(
      '${memo ?? ''} ${merchant ?? ''} $normalizedOcr',
      merchantRules,
    );

    // Rule 3: Income indicators (incoming money)
    final bool isIncome = lowerOcr.contains('received') ||
        lowerOcr.contains('deposit') ||
        lowerOcr.contains('เงินเข้า') ||
        lowerOcr.contains('รับโอน');
    if (isIncome && !isBillOrMerchant) {
      return (
        type: TransactionType.income,
        fromAccountId: fromAccountId,
        toAccountId: null,
        reason: 'รายรับ • เงินเข้าบัญชี',
      );
    }

    // Rule 4: User's configured Owner Name appears as recipient or twice
    if (!isBillOrMerchant && ownerNameKeywords.isNotEmpty) {
      final lowerMerchant = (merchant ?? '').toLowerCase();
      for (final rawOwner in ownerNameKeywords) {
        final owner = rawOwner.trim().toLowerCase();
        if (owner.length < 2) continue;

        final inMerchant = lowerMerchant.contains(owner);
        final occurrences =
            RegExp(RegExp.escape(owner)).allMatches(lowerOcr).length;

        if (inMerchant || occurrences >= 2) {
          final fallbackTo = _pickAlternativeAccount(accounts, fromAccountId);
          return (
            type: TransactionType.transfer,
            fromAccountId: fromAccountId,
            toAccountId: fallbackTo?.id,
            reason: 'โอนเข้าบัญชีชื่อเดียวกัน (เจ้าของบัญชี)',
          );
        }
      }
    }

    // Rule 5: Explicit Self-Transfer / E-Wallet Top-Up / Savings Pocket signals
    final bool isSelfTopUp = _hasSelfTransferOrTopUpSignals(
      '$lowerOcr ${(memo ?? '').toLowerCase()}',
    );
    if (isSelfTopUp && !isBillOrMerchant) {
      final walletDest = _pickWalletDestination(
        lowerOcr: lowerOcr,
        accounts: accounts,
        excludeId: fromAccountId,
      );
      return (
        type: TransactionType.transfer,
        fromAccountId: fromAccountId,
        toAccountId: walletDest?.id,
        reason: 'เติมเงินวอลเล็ต / โอนออมเงิน',
      );
    }

    // Rule 6: Real Spending — Bill Payment / Merchant QR
    if (isBillOrMerchant) {
      return (
        type: TransactionType.expense,
        fromAccountId: fromAccountId,
        toAccountId: null,
        reason: 'ใช้เงินจริง • ชำระร้านค้า / จ่ายบิล',
      );
    }

    // Rule 7: Real Spending — Matched known merchant rule
    if (matchedKnownMerchant) {
      return (
        type: TransactionType.expense,
        fromAccountId: fromAccountId,
        toAccountId: null,
        reason:
            'ใช้เงินจริง • ร้านค้า${merchant != null ? ' ($merchant)' : ''}',
      );
    }

    return (
      type: TransactionType.expense,
      fromAccountId: fromAccountId,
      toAccountId: null,
      reason: 'ใช้เงินจริง • โอนจ่ายบุคคล / ร้านค้า',
    );
  }

  /// Compares two person names (Thai or English), ignoring titles & truncation.
  /// Handles e.g. `นาย สมชาย ใจดี` vs `นาย สมชาย ใ.` or `MR. SOMCHAI J.` vs `SOMCHAI JAIDEE`.
  static bool _isSamePersonName(String rawA, String rawB) {
    final a = _normalizePersonName(rawA);
    final b = _normalizePersonName(rawB);
    if (a.length < 3 || b.length < 3) return false;
    if (a == b) return true;

    // Token-based comparison (first name match + optional surname prefix)
    final tokensA = a.split(' ').where((t) => t.isNotEmpty).toList();
    final tokensB = b.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokensA.isEmpty || tokensB.isEmpty) return false;

    final firstA = tokensA.first;
    final firstB = tokensB.first;

    final bool firstMatches = firstA == firstB ||
        (firstA.length >= 4 &&
            firstB.length >= 4 &&
            _stringSimilarity(firstA, firstB) >= 0.80);
    if (!firstMatches) return false;

    // If both have surnames/last-name initials, verify they don't contradict
    if (tokensA.length >= 2 && tokensB.length >= 2) {
      final lastA = tokensA[1];
      final lastB = tokensB[1];
      if (lastA.startsWith(lastB) || lastB.startsWith(lastA)) return true;
      return _stringSimilarity(lastA, lastB) >= 0.72;
    }

    // Single-token exact/near match of length >= 5 (e.g. concatenated Thai name)
    return firstA.length >= 5 && firstB.length >= 5;
  }

  static String _normalizePersonName(String raw) {
    var s = raw.toLowerCase().trim();
    // Strip common Thai & English personal titles
    s = s.replaceAll(
      RegExp(
        r'^(?:นาย|นางสาว|นาง|น\.ส\.|ด\.ช\.|ด\.ญ\.|คุณ|mr\.?|mrs\.?|ms\.?|miss|khun)\s*',
        caseSensitive: false,
      ),
      '',
    );
    // Strip punctuation except spaces
    s = s.replaceAll(RegExp(r'[^\u0E00-\u0E7Fa-z0-9\s]'), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

  static double _stringSimilarity(String a, String b) {
    if (a == b) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;
    final maxLen = a.length > b.length ? a.length : b.length;
    final dist = _levenshtein(a, b);
    return (maxLen - dist) / maxLen;
  }

  static int _levenshtein(String s, String t) {
    final m = s.length;
    final n = t.length;
    var prev = List<int>.generate(n + 1, (j) => j);
    var curr = List<int>.filled(n + 1, 0);
    for (int i = 1; i <= m; i++) {
      curr[0] = i;
      for (int j = 1; j <= n; j++) {
        final cost = s.codeUnitAt(i - 1) == t.codeUnitAt(j - 1) ? 0 : 1;
        final del = prev[j] + 1;
        final ins = curr[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        curr[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[n];
  }

  /// Extracts Memo / Note (`บันทึกช่วยจำ`, `หมายเหตุ`, `Memo`, `Note`) from a slip.
  static String? _extractMemo(String text) {
    if (text.trim().isEmpty) return null;
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final memoLabel = RegExp(
      r'^(?:บันทึกช่วยจำ|บันทึก|หมายเหตุ|memo|note)\s*[:\-]?\s*(.*)$',
      caseSensitive: false,
    );

    for (int i = 0; i < lines.length; i++) {
      final m = memoLabel.firstMatch(lines[i]);
      if (m != null) {
        final inline = _cleanCandidateLine(m.group(1) ?? '');
        if (inline.length >= 2 && !_isNoiseLine(inline)) {
          return inline;
        }
        if (i + 1 < lines.length) {
          final next = _cleanCandidateLine(lines[i + 1]);
          if (next.length >= 2 && !_isNoiseLine(next)) {
            return next;
          }
        }
      }
    }
    return null;
  }

  /// Extracts clean Sender Name and Receiver/Merchant Name from Thai & English slips.
  static ({String? sender, String? receiver}) _extractSenderAndReceiver({
    required String primaryText,
    required String latinText,
    required List<MerchantRuleModel> rules,
  }) {
    String? sender;
    String? receiver;

    final lines = primaryText
        .split(RegExp(r'\r?\n'))
        .map(_cleanCandidateLine)
        .where((l) => l.isNotEmpty)
        .toList();

    // 1. Check explicit From / To labels (both Thai and English)
    final fromLabel = RegExp(
      r'^(?:From|Sender|จาก|ผู้โอน)\s*[:\-]?\s*(.*)$',
      caseSensitive: false,
    );
    final toLabel = RegExp(
      r'^(?:To|Recipient|Merchant|Biller|Pay\s*to|ไปยัง|ถึง|ผู้รับเงิน|ร้านค้า)\s*[:\-]?\s*(.*)$',
      caseSensitive: false,
    );

    for (int i = 0; i < lines.length; i++) {
      if (sender == null) {
        final fm = fromLabel.firstMatch(lines[i]);
        if (fm != null) {
          final inline = _cleanCandidateLine(fm.group(1) ?? '');
          if (_isValidPartyName(inline)) {
            sender = inline;
          } else if (i + 1 < lines.length && _isValidPartyName(lines[i + 1])) {
            sender = lines[i + 1];
          }
        }
      }
      if (receiver == null) {
        final tm = toLabel.firstMatch(lines[i]);
        if (tm != null) {
          final inline = _cleanCandidateLine(tm.group(1) ?? '');
          if (_isValidPartyName(inline)) {
            receiver = inline;
          } else if (i + 1 < lines.length && _isValidPartyName(lines[i + 1])) {
            receiver = lines[i + 1];
          }
        }
      }
    }

    // 2. Positional Thai Bank Slip Layout:
    // Almost every Thai slip (K PLUS, SCB, BBL, KTB, ttb, KMA, GSB) places:
    //   [Sender Name]  -> followed by [Bank Name (optional)] -> [Masked Account #1]
    //   [Receiver Name] -> followed by [Bank Name (optional)] -> [Masked Account #2 / Biller ID]
    final maskedIndices = <int>[];
    for (int i = 0; i < lines.length; i++) {
      if (_isMaskedAccount(lines[i]) ||
          RegExp(r'^(?:รหัสร้านค้า|biller\s*id|promptpay|พร้อมเพย์)',
                  caseSensitive: false)
              .hasMatch(lines[i])) {
        maskedIndices.add(i);
      }
    }

    String? findNameAbove(int idx) {
      for (int k = idx - 1; k >= 0 && k >= idx - 3; k--) {
        final cand = lines[k];
        if (_isValidPartyName(cand)) return cand;
      }
      return null;
    }

    if (maskedIndices.isNotEmpty && sender == null) {
      sender = findNameAbove(maskedIndices.first);
    }
    if (maskedIndices.length >= 2 && receiver == null) {
      receiver = findNameAbove(maskedIndices[1]);
    }

    // 3. Fallback: Match known merchant rule across clean Thai + Latin OCR lines
    if (receiver == null) {
      final cleanLines = [
        ...lines,
        ...latinText
            .split(RegExp(r'\r?\n'))
            .map(_cleanCandidateLine)
            .where((l) => l.isNotEmpty),
      ].where((l) => !_isGibberishLatin(l)).toList();

      final cleanJoinedLower = cleanLines.join('\n').toLowerCase();
      final sortedRules = _sortRulesByPriority(rules);
      for (final rule in sortedRules) {
        final kw = rule.keyword.trim().toLowerCase();
        if (kw.isNotEmpty && _containsKeyword(cleanJoinedLower, kw)) {
          for (final line in cleanLines) {
            if (_containsKeyword(line.toLowerCase(), kw) && line.length <= 48) {
              receiver = line;
              break;
            }
          }
          receiver ??= rule.keyword;
          break;
        }
      }
    }

    // 4. Final fallback on Latin lines if receiver still null (only clean non-gibberish!)
    if (receiver == null && latinText != primaryText) {
      final latinLines = latinText
          .split(RegExp(r'\r?\n'))
          .map(_cleanCandidateLine)
          .where((l) => l.isNotEmpty)
          .toList();
      for (int i = 0; i < latinLines.length; i++) {
        final tm = toLabel.firstMatch(latinLines[i]);
        if (tm != null) {
          final inline = _cleanCandidateLine(tm.group(1) ?? '');
          if (_isValidPartyName(inline)) {
            receiver = inline;
            break;
          }
          if (i + 1 < latinLines.length && _isValidPartyName(latinLines[i + 1])) {
            receiver = latinLines[i + 1];
            break;
          }
        }
      }
    }

    return (sender: sender, receiver: receiver);
  }

  static String _cleanCandidateLine(String input) {
    return input
        .replaceAll(RegExp(r'^[\s•\-–—|>•:]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static bool _isValidPartyName(String line) {
    if (line.length < 2 || line.length > 60) return false;
    if (_isMaskedAccount(line)) return false;
    if (_isNoiseLine(line)) return false;
    if (_isGibberishLatin(line)) return false;
    return true;
  }

  static bool _isNoiseLine(String line) {
    final lower = line.toLowerCase();
    // Skip pure numbers, dates, amounts, ref numbers
    if (RegExp(r'^[0-9,.\-:/\s]+$').hasMatch(line)) return true;
    if (RegExp(r'\b\d{1,3}(?:,\d{3})*\.\d{2}\b').hasMatch(line)) return true;
    if (RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b').hasMatch(line)) return true;

    const noisePhrases = [
      'โอนเงินสำเร็จ',
      'จ่ายบิลสำเร็จ',
      'ชำระเงินสำเร็จ',
      'ทำรายการสำเร็จ',
      'สแกนตรวจสอบสลิป',
      'ตรวจสอบสลิป',
      'จำนวนเงิน',
      'ค่าธรรมเนียม',
      'เลขที่รายการ',
      'รหัสอ้างอิง',
      'จากบัญชี',
      'ไปยังบัญชี',
      'ธนาคารกสิกรไทย',
      'ธนาคารไทยพาณิชย์',
      'ธนาคารกรุงเทพ',
      'ธนาคารกรุงไทย',
      'ธนาคารกรุงศรี',
      'ธนาคารออมสิน',
      'ธนาคารทีทีบี',
      'ธ.กสิกรไทย',
      'ธ.ไทยพาณิชย์',
      'ธ.กรุงเทพ',
      'ธ.กรุงไทย',
      'ธ.กรุงศรี',
      'ธ.ออมสิน',
      'ธ.ทีทีบี',
      'transfer successful',
      'payment successful',
      'transaction successful',
      'scan to verify',
      'verify slip',
      'amount',
      'fee',
      'kasikornbank',
      'k plus',
      'bangkok bank',
      'krungthai',
      'scb easy',
      'krungsri',
      'ttb touch',
      'promptpay',
      'พร้อมเพย์',
    ];
    for (final p in noisePhrases) {
      if (lower == p || (line.length <= p.length + 4 && lower.contains(p))) {
        return true;
      }
    }
    return false;
  }

  /// Detects Latin-OCR-on-Thai gibberish like `SUNAisnşvnw`, `uay`, `aun`, `ñàé`
  /// so garbled fallback text NEVER pollutes the transaction title!
  static bool _isGibberishLatin(String text) {
    // If it contains Thai characters, it came from real Thai OCR!
    if (RegExp(r'[\u0E00-\u0E7F]').hasMatch(text)) return false;

    // Non-ASCII Latin diacritics (ş, ñ, é, ü, ł, etc.) never appear on Thai slips
    if (RegExp(r'[\u00C0-\u024F]').hasMatch(text)) return true;

    // Weird mixed-case transitions inside a single word like `SUNAisn` or `aBcDe`
    final words = text.split(RegExp(r'\s+'));
    int weirdWords = 0;
    for (final w in words) {
      if (w.length >= 5 &&
          RegExp(r'[A-Z]{2,}[a-z]{2,}|[a-z][A-Z][a-z]').hasMatch(w)) {
        weirdWords++;
      }
    }
    if (weirdWords > 0 && weirdWords * 2 >= words.length) return true;

    // Too many punctuation/symbol chars relative to letters
    final letters = RegExp(r'[A-Za-z0-9]').allMatches(text).length;
    if (text.length >= 4 && letters < text.length * 0.5) return true;

    return false;
  }

  /// Extracts trailing visible 4 digits from masked Thai account numbers in order.
  static List<String> _extractMaskedAccountLast4(String text) {
    final results = <String>[];
    final regex = RegExp(
      r'(?:[xX\*]{1,4}[\-\s]?[xX\*0-9]{0,4}[\-\s]?[xX\*]?([0-9]{3,4})[\-\s]?([0-9xX\*])?)',
    );

    for (final m in regex.allMatches(text)) {
      final full = m.group(0) ?? '';
      if (!RegExp(r'[xX\*]').hasMatch(full)) continue;
      final digitsOnly = full.replaceAll(RegExp(r'[^0-9]'), '');
      if (digitsOnly.length >= 4) {
        final last4 = digitsOnly.substring(digitsOnly.length - 4);
        results.add(last4);
      }
    }
    return results;
  }

  static AccountModel? _findAccountByLast4(
    List<AccountModel> accounts,
    String last4,
  ) {
    final cleanTarget = last4.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanTarget.length < 3) return null;
    for (final acc in accounts) {
      final accDigits =
          (acc.accountLast4 ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      if (accDigits.length >= 3 &&
          (accDigits == cleanTarget ||
              accDigits.endsWith(cleanTarget) ||
              cleanTarget.endsWith(accDigits))) {
        return acc;
      }
    }
    return null;
  }

  static AccountModel? _pickAlternativeAccount(
    List<AccountModel> accounts,
    String excludeId,
  ) {
    for (final acc in accounts) {
      if (acc.id != excludeId) return acc;
    }
    return null;
  }

  static AccountModel? _pickWalletDestination({
    required String lowerOcr,
    required List<AccountModel> accounts,
    required String excludeId,
  }) {
    if (lowerOcr.contains('truemoney') || lowerOcr.contains('true money')) {
      for (final acc in accounts) {
        if (acc.id != excludeId &&
            (acc.bankCode == 'TMN' ||
                acc.name.toLowerCase().contains('truemoney'))) {
          return acc;
        }
      }
    }
    for (final acc in accounts) {
      if (acc.id != excludeId &&
          (acc.type == AccountType.eWallet || acc.type == AccountType.savings)) {
        return acc;
      }
    }
    return _pickAlternativeAccount(accounts, excludeId);
  }

  static bool _hasBillOrMerchantSignals(String lowerOcr) {
    const signals = [
      'biller',
      'bill payment',
      'pay bill',
      'qr payment',
      'merchant',
      'payment completed',
      'payment successful',
      'co., ltd',
      'co.,ltd',
      'ltd.',
      'public company',
      'store',
      'shop',
      'restaurant',
      'cafe',
      'coffee',
      'mart',
      'market',
      'station',
      'pharmacy',
      'clinic',
      'hospital',
      'จ่ายบิล',
      'ชำระเงิน',
      'ชำระค่าสินค้า',
      'รหัสร้านค้า',
      'บจก.',
      'บมจ.',
      'หจก.',
      'จำกัด',
      'บริษัท',
      'ร้าน',
    ];
    return signals.any((s) => lowerOcr.contains(s));
  }

  static bool _hasSelfTransferOrTopUpSignals(String lowerOcr) {
    const signals = [
      'top up',
      'top-up',
      'topup',
      'e-wallet',
      'ewallet',
      'truemoney wallet',
      'wallet top',
      'own account',
      'my account',
      'make by kbank',
      'kept by krungsri',
      'dime! save',
      'เติมเงิน',
      'โอนเข้าบัญชีตัวเอง',
      'โอนบัญชีตัวเอง',
      'โอนออมเงิน',
      'ออมเงิน',
      'ย้ายบัญชี',
    ];
    return signals.any((s) => lowerOcr.contains(s));
  }

  static List<MerchantRuleModel> _sortRulesByPriority(
    List<MerchantRuleModel> rules,
  ) {
    final sorted = List<MerchantRuleModel>.from(rules);
    sorted.sort((a, b) {
      // Custom user-learned rules ALWAYS take priority over built-in rules
      if (a.isBuiltIn != b.isBuiltIn) {
        return a.isBuiltIn ? 1 : -1;
      }
      // Longer, more specific keywords beat shorter generic keywords
      return b.keyword.trim().length.compareTo(a.keyword.trim().length);
    });
    return sorted;
  }

  /// Matches keywords accurately: uses word boundaries for short ASCII/Latin keywords
  /// (e.g. `ais`, `mea`, `ptt`, `kfc`) so they never falsely match substrings inside
  /// unrelated English words or garbled OCR artifacts like `SUNAisnşvnw`.
  static bool _containsKeyword(String lowerText, String lowerKw) {
    if (lowerKw.isEmpty) return false;
    final isShortAscii =
        lowerKw.length <= 4 && RegExp(r'^[a-z0-9]+$').hasMatch(lowerKw);
    if (isShortAscii) {
      return RegExp(
        '(?<![a-z0-9])${RegExp.escape(lowerKw)}(?![a-z0-9])',
      ).hasMatch(lowerText);
    }
    return lowerText.contains(lowerKw);
  }

  static bool _matchesMerchantRule(
    String text,
    List<MerchantRuleModel> rules,
  ) {
    final lower = text.toLowerCase();
    for (final rule in rules) {
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isNotEmpty && _containsKeyword(lower, kw)) return true;
    }
    return false;
  }

  static String _normalizeOcrText(String input) {
    var text = input.replaceAllMapped(
      RegExp(r'(\d)\s*\.\s*(\d{2})\b'),
      (m) => '${m.group(1)}.${m.group(2)}',
    );
    text = text.replaceAllMapped(
      RegExp(r'(\d)\.([0Oo]{2})\b'),
      (m) => '${m.group(1)}.00',
    );
    return text;
  }

  static ThaiBankInfo? _inferBankFromRefId(String? refId) {
    if (refId == null || refId.isEmpty) return null;
    final upper = refId.toUpperCase();
    if (upper.contains('SCB') ||
        (upper.startsWith('202') && upper.contains('SCB'))) {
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
    if (RegExp(r'^01[4-9]\d{15,20}$').hasMatch(upper)) {
      return SeedData.bankByCode('004');
    }
    return null;
  }

  static bool _hasMaskedAccountPattern(String text) {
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

  /// Detects currency exchange / FX offshore investment receipts such as Dime! (KKP),
  /// InnovestX, SCB FCD, KBank FCD, or Wise (`12,999.82 THB` -> `381.45 USD`, `1 USD = 34.08 THB`).
  static ({
    double thbAmount,
    String foreignCurrency,
    double foreignAmount,
    double exchangeRate,
    bool isOffshoreInvestment,
    String? platformName,
  })? _extractFxExchange(String ocrText, String lowerOcr) {
    if (ocrText.trim().isEmpty) return null;

    const fxSignals = [
      'exchange from',
      'exchange rate',
      'currency exchange',
      'offshore investment',
      'dime! usd',
      'dime! save',
      'dime! fast',
      'อัตราแลกเปลี่ยน',
      'แลกเปลี่ยนเงินตรา',
      'แลกเงิน',
    ];

    final rateRegex = RegExp(
      r'1\s*(USD|JPY|EUR|GBP|SGD|HKD|CNY|AUD|KRW)\s*=\s*([0-9]{1,4}(?:\.[0-9]{1,6})?)\s*(?:THB|บาท)',
      caseSensitive: false,
    );
    final reverseRateRegex = RegExp(
      r'1\s*(?:THB|บาท)\s*=\s*([0-9]+(?:\.[0-9]{1,6})?)\s*(USD|JPY|EUR|GBP|SGD|HKD|CNY|AUD|KRW)',
      caseSensitive: false,
    );

    final rateMatch = rateRegex.firstMatch(ocrText);
    final revRateMatch = reverseRateRegex.firstMatch(ocrText);
    final hasFxSignal =
        fxSignals.any((s) => lowerOcr.contains(s)) || rateMatch != null;
    if (!hasFxSignal) return null;

    double? rate;
    String? rateCurrency;
    if (rateMatch != null) {
      rateCurrency = rateMatch.group(1)!.toUpperCase();
      rate = double.tryParse(rateMatch.group(2)!);
    } else if (revRateMatch != null) {
      rateCurrency = revRateMatch.group(2)!.toUpperCase();
      final revVal = double.tryParse(revRateMatch.group(1)!);
      if (revVal != null && revVal > 0) rate = 1.0 / revVal;
    }

    // Scan line-by-line (skipping rate lines like `1 USD = 34.08 THB`)
    final lines = ocrText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final thbRegex = RegExp(
      r'(?:฿\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)|([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(?:THB|บาท)\b)',
      caseSensitive: false,
    );
    final fxRegex = RegExp(
      r'(?:(\$|€|£|¥)\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)|([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(USD|JPY|EUR|GBP|SGD|HKD|CNY|AUD|KRW)\b)',
      caseSensitive: false,
    );

    double? thbAmount;
    String? fxCurrency = rateCurrency;
    double? fxAmount;

    for (final line in lines) {
      final lower = line.toLowerCase();
      if (line.contains('=') ||
          lower.contains('exchange rate') ||
          lower.contains('fee') ||
          lower.contains('ค่าธรรมเนียม')) {
        continue;
      }

      if (thbAmount == null) {
        final tm = thbRegex.firstMatch(line);
        if (tm != null) {
          final raw = (tm.group(1) ?? tm.group(2) ?? '').replaceAll(',', '');
          final v = double.tryParse(raw);
          if (v != null && v > 0 && v < 100000000) {
            thbAmount = v;
          }
        }
      }

      if (fxAmount == null) {
        final fm = fxRegex.firstMatch(line);
        if (fm != null) {
          final rawAmt = (fm.group(2) ?? fm.group(3) ?? '').replaceAll(',', '');
          final v = double.tryParse(rawAmt);
          if (v != null && v > 0 && v < 100000000) {
            fxAmount = v;
            final sym = fm.group(1);
            final code = fm.group(4)?.toUpperCase();
            if (code != null) {
              fxCurrency = code;
            } else if (sym == '\$') {
              fxCurrency ??= 'USD';
            } else if (sym == '€') {
              fxCurrency ??= 'EUR';
            } else if (sym == '£') {
              fxCurrency ??= 'GBP';
            } else if (sym == '¥') {
              fxCurrency ??= 'JPY';
            }
          }
        }
      }
    }

    if (thbAmount == null || fxAmount == null || fxCurrency == null) {
      return null;
    }

    final resolvedRate = (rate != null && rate > 0) ? rate : (thbAmount / fxAmount);
    final isOffshore = lowerOcr.contains('offshore investment') ||
        lowerOcr.contains('dime! usd') ||
        lowerOcr.contains('dime!') ||
        lowerOcr.contains('stock') ||
        lowerOcr.contains('etf') ||
        lowerOcr.contains('innovestx') ||
        lowerOcr.contains('webull') ||
        lowerOcr.contains('investment');

    String? platform;
    if (lowerOcr.contains('dime')) {
      platform = 'Dime!';
    } else if (lowerOcr.contains('innovestx')) {
      platform = 'InnovestX';
    } else if (lowerOcr.contains('webull')) {
      platform = 'Webull';
    } else if (lowerOcr.contains('kiatnakin') || lowerOcr.contains('kkp')) {
      platform = 'KKP';
    } else if (lowerOcr.contains('wise')) {
      platform = 'Wise';
    }

    return (
      thbAmount: thbAmount,
      foreignCurrency: fxCurrency,
      foreignAmount: fxAmount,
      exchangeRate: resolvedRate,
      isOffshoreInvestment: isOffshore,
      platformName: platform,
    );
  }

  static bool _hasSlipKeywords(String lowerOcr) {
    const keywords = [
      'transfer',
      'transferring',
      'payment',
      'successful',
      'completed',
      'promptpay',
      'thb',
      'baht',
      'amount',
      'fee',
      'ref',
      'order id',
      'transaction',
      'biller',
      'scan to verify',
      'verify slip',
      'e-slip',
      'exchange from',
      'exchange rate',
      'offshore investment',
      'dime',
      'kiatnakin',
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
      'ชำระเงินสำเร็จ',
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
    if (ocrText.trim().isEmpty) return null;
    final lines = ocrText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final amountRegex = RegExp(
      r'(?<![0-9\-/])([0-9]{1,3}(?:,[0-9]{3})+\.[0-9]{2}|[0-9]{1,7}\.[0-9]{2})(?![0-9])',
    );

    double? bestAmount;
    int bestScore = -100;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lower = line.toLowerCase();
      final prevLower = i > 0 ? lines[i - 1].toLowerCase() : '';

      final isFeeLine = lower.contains('fee') ||
          lower.contains('ค่าธรรมเนียม') ||
          prevLower.contains('fee') ||
          prevLower.contains('ค่าธรรมเนียม');

      final isBalanceLine = lower.contains('balance') ||
          lower.contains('ยอดคงเหลือ') ||
          prevLower.contains('balance');

      final isRateLine = line.contains('=') ||
          lower.contains('exchange rate') ||
          lower.contains('อัตราแลกเปลี่ยน');

      for (final match in amountRegex.allMatches(line)) {
        final rawNum = match.group(1);
        if (rawNum == null) continue;
        final cleaned = rawNum.replaceAll(',', '');
        final val = double.tryParse(cleaned);
        if (val == null || val <= 0 || val > 50000000) continue;

        int score = 12;
        if (isFeeLine) score -= 50;
        if (isBalanceLine) score -= 35;
        if (isRateLine) score -= 65;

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
            prevLower.contains('exchange from') ||
            prevLower.contains('จำนวน')) {
          score += 25;
        }
        if (line.length <= 24) score += 14;
        if (rawNum.contains(',')) score += 10;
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
    if (ocrText.trim().isEmpty) return null;
    final patterns = [
      RegExp(
        r'(?:Ref(?:erence)?\s*(?:ID|No\.?|Code)?|Transaction\s*ID|Trans\.?\s*ID|Order\s*ID|เลขที่รายการ|รหัสอ้างอิง)\s*[:#\-]?\s*([A-Za-z0-9\-]{8,32})',
        caseSensitive: false,
      ),
      RegExp(r'\b(FX[0-9]{12,26})\b', caseSensitive: false),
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
    if (ocrText.trim().isEmpty) return null;
    const months = {
      'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
      'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
      'ม.ค.': 1, 'ก.พ.': 2, 'มี.ค.': 3, 'เม.ย.': 4, 'พ.ค.': 5, 'มิ.ย.': 6,
      'ก.ค.': 7, 'ส.ค.': 8, 'ก.ย.': 9, 'ต.ค.': 10, 'พ.ย.': 11, 'ธ.ค.': 12,
    };

    int hour = DateTime.now().hour;
    int minute = DateTime.now().minute;
    final timeMatch = RegExp(
      r'\b([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?\s*(AM|PM)?\b',
      caseSensitive: false,
    ).firstMatch(ocrText);
    if (timeMatch != null) {
      hour = int.parse(timeMatch.group(1)!);
      minute = int.parse(timeMatch.group(2)!);
      final meridiem = timeMatch.group(3)?.toUpperCase();
      if (meridiem == 'AM' && hour == 12) {
        hour = 0;
      } else if (meridiem == 'PM' && hour < 12) {
        hour += 12;
      }
    }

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

  static int _normalizeYear(int rawYear) {
    if (rawYear >= 2500) return rawYear - 543;
    if (rawYear < 100) {
      if (rawYear >= 55) return (2500 + rawYear) - 543;
      return 2000 + rawYear;
    }
    return rawYear;
  }

  static bool _isMaskedAccount(String text) {
    final lower = text.toLowerCase();
    return lower.contains('xxx') ||
        RegExp(r'^[xX\*]{1,4}[\-\s][xX\*0-9\-]+$').hasMatch(text.trim()) ||
        RegExp(r'^[0-9\-\s\*xX]+$').hasMatch(text.trim());
  }

  static String _suggestCategory({
    required String searchText,
    required TransactionType type,
    required List<MerchantRuleModel> rules,
  }) {
    if (type == TransactionType.income) return 'cat_refund';
    if (type == TransactionType.transfer) return 'cat_family';
    final lower = searchText.toLowerCase();
    final sorted = _sortRulesByPriority(rules);
    for (final rule in sorted) {
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isNotEmpty && _containsKeyword(lower, kw)) {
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
