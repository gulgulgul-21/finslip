import 'package:finslip/data/seed_data.dart';
import 'package:finslip/models/transaction_model.dart';
import 'package:finslip/services/thai_slip_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final defaultRules = SeedData.defaultMerchantRules();
  final defaultAccounts = SeedData.defaultAccounts();

  group('ThaiSlipParser - MiniQR EMVCo decoding', () {
    test('decodes Bank of Thailand MiniQR for Kasikornbank (004)', () {
      // Tag 00 len 42 -> 00 06 000001 | 01 03 004 | 02 19 0142512271218334455
      const qr =
          '004200060000010103004021901425122712183344555102TH9104ABCD';
      final result = ThaiSlipParser.parseQrPayload(qr);

      expect(result, isNotNull);
      expect(result!.isThaiBankSlipQr, isTrue);
      expect(result.bankCode, '004');
      expect(result.transRef, '0142512271218334455');
    });

    test('decodes SCB MiniQR (014) and matches SCB wallet automatically', () {
      const qr =
          '004000060000010103014021720261227SCB9988775102TH9104BEEF';
      const ocr = '''
SCB EASY
Transfer Successful
27 Dec 2026 - 14:25
Amount: 1,450.50 THB
Fee: 0.00 THB
To: Starbucks Coffee Siam
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        qrPayloads: const [qr],
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.bankCode, '014');
      expect(parsed.slipRefId, '20261227SCB998877');
      expect(parsed.amount, closeTo(1450.50, 0.001));
      expect(parsed.suggestedAccountId, 'acc_scb');
      expect(parsed.suggestedCategoryId, 'cat_coffee');
      expect(parsed.transactionDate.year, 2026);
      expect(parsed.transactionDate.month, 12);
      expect(parsed.transactionDate.day, 27);
      expect(parsed.transactionDate.hour, 14);
      expect(parsed.transactionDate.minute, 25);
      expect(parsed.confidence, greaterThanOrEqualTo(0.85));
    });
  });

  group('ThaiSlipParser - OCR Heuristics & Buddhist Era dates', () {
    test('parses K PLUS slip with Buddhist Era 2-digit year and ignores 0.00 fee',
        () {
      const ocr = '''
K PLUS
โอนเงินสำเร็จ
27 ธ.ค. 69 09:15 น.
จำนวนเงิน
325.00 บาท
ค่าธรรมเนียม
0.00 บาท
ไปยัง: PTT Station Vibhavadi
เลขที่รายการ: 0142512270915998811
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        albumName: 'K PLUS',
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(325.00, 0.001));
      expect(parsed.bankCode, '004');
      expect(parsed.suggestedAccountId, 'acc_kbank');
      expect(parsed.suggestedCategoryId, 'cat_transport');
      expect(parsed.transactionDate.year, 2026); // 2569 BE -> 2026 CE
      expect(parsed.transactionDate.month, 12);
      expect(parsed.transactionDate.day, 27);
      expect(parsed.slipRefId, '0142512270915998811');
    });

    test('parses Krungthai NEXT slip with 4-digit BE date', () {
      const ocr = '''
Krungthai NEXT
Payment Completed
15/11/2569 18:40
Total 1,680.00 THB
Biller: MEA Electricity
Ref: KTB20261115001122
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(1680.00, 0.001));
      expect(parsed.bankCode, '006');
      expect(parsed.suggestedAccountId, 'acc_ktb');
      expect(parsed.suggestedCategoryId, 'cat_bills');
      expect(parsed.suggestedType, TransactionType.expense);
      expect(parsed.transactionDate.year, 2026);
      expect(parsed.transactionDate.month, 11);
      expect(parsed.transactionDate.day, 15);
    });

    test('detects Thai-language K PLUS slip even when Latin OCR drops all Thai words and QR is missing',
        () {
      // Simulates actual ML Kit Latin OCR output on a Thai-language K PLUS slip
      const latinOnlyOcr = '''
27 69 14:32
xxx-x-x1234-x
xxx-x-x9876-x
0142512271432887766
1,250 .00 un
0.00 un
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: latinOnlyOcr,
        albumName: 'Recent',
        imageWidth: 1080,
        imageHeight: 1920,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(1250.00, 0.001));
      expect(parsed.bankCode, '004');
      expect(parsed.suggestedAccountId, 'acc_kbank');
      expect(parsed.slipRefId, '0142512271432887766');
    });

    test('rejects ordinary non-slip photos with no amount or slip indicators',
        () {
      const ocr = 'Happy Birthday! Welcome to Chiang Mai Cafe';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        albumName: 'Camera',
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isFalse);
      expect(parsed.amount, 0.0);
    });
  });

  group('ThaiSlipParser - Transfer vs Real Spending Classifier', () {
    final accountsWithLast4 = defaultAccounts.map((a) {
      if (a.id == 'acc_kbank') return a.copyWith(accountLast4: '1234');
      if (a.id == 'acc_scb') return a.copyWith(accountLast4: '5678');
      return a;
    }).toList();

    test('classifies own-account slip as Transfer when both sender & receiver match last 4 digits',
        () {
      const ocr = '''
K PLUS
27 69 15:10
xxx-x-x1234-x
xxx-x-x5678-x
0142512271510889900
5,000.00
0.00
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: accountsWithLast4,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.suggestedType, TransactionType.transfer);
      expect(parsed.suggestedAccountId, 'acc_kbank');
      expect(parsed.suggestedToAccountId, 'acc_scb');
      expect(parsed.classificationReason, contains('โอนระหว่างบัญชีตัวเอง'));
    });

    test('classifies slip as Transfer when sender & receiver match automatically or via owner name',
        () {
      const ocr = '''
SCB EASY
Transfer Successful
From: Somchai Jaidee
To: Somchai Jaidee
Amount 3,500.00 THB
Fee 0.00 THB
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
        ownerNameKeywords: const ['Somchai'],
      );

      expect(parsed.suggestedType, TransactionType.transfer);
      expect(parsed.classificationReason, contains('โอนบัญชีตัวเอง'));
    });

    test('zero-config auto-detects Thai self-transfer when sender and receiver Thai names match',
        () {
      const latinOcr = '''
K+
25 69 19:37
xxx-x-x1111-x
xxx-x-x2222-x
1,000.00
0.00
016359193706BOR03725
''';
      const thaiOcr = '''
โอนเงินสำเร็จ
25 ธ.ค. 69 19:37 น.
นาย กิตติศักดิ์ วงศ์ดี
ธ.กสิกรไทย
xxx-x-x1111-x
นาย กิตติศักดิ์ ว.
ธ.กรุงเทพ
xxx-x-x2222-x
จำนวนเงิน 1,000.00 บาท
ค่าธรรมเนียม 0.00 บาท
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: latinOcr,
        thaiOcrText: thaiOcr,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
        // Notice: ZERO ownerNameKeywords and ZERO ownAccountLast4 configured!
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(1000.00, 0.001));
      expect(parsed.suggestedType, TransactionType.transfer);
      expect(parsed.classificationReason, contains('ชื่อผู้โอน-ผู้รับตรงกัน'));
    });

    test('uses Thai OCR merchant & memo to auto-categorize and strips Latin gibberish',
        () {
      const latinOcr = '''
Bangkok Bank
To: SUNAisnşvnw
130.00 THB
0.00 THB
xxx-x-x1234-x
xxx-x-x9999-x
''';
      const thaiOcr = '''
ธนาคารกรุงเทพ
โอนเงินสำเร็จ
นาย กิตติศักดิ์ วงศ์ดี
xxx-x-x1234-x
ร้านก๋วยเตี๋ยวเรือป้าแดง
xxx-x-x9999-x
จำนวนเงิน 130.00 บาท
ค่าธรรมเนียม 0.00 บาท
บันทึกช่วยจำ: ค่าข้าวเที่ยง
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: latinOcr,
        thaiOcrText: thaiOcr,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.suggestedType, TransactionType.expense);
      expect(parsed.suggestedCategoryId, 'cat_food');
      expect(parsed.merchantOrRecipient, 'ร้านก๋วยเตี๋ยวเรือป้าแดง');
      expect(parsed.memo, 'ค่าข้าวเที่ยง');
    });

    test('rejects garbled Latin-on-Thai OCR artifacts when Thai OCR is unavailable',
        () {
      const latinOnlyGibberish = '''
Bangkok Bank
To: SUNAisnşvnw
13,000.00 THB
0.00 THB
xxx-x-x1234-x
xxx-x-x9999-x
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: latinOnlyGibberish,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.merchantOrRecipient, isNull);
    });

    test('classifies TrueMoney Wallet Top-Up as Transfer to TrueMoney wallet', () {
      const ocr = '''
K PLUS
Top Up e-Wallet
TrueMoney Wallet
Amount 1,000.00 THB
Fee 0.00 THB
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: defaultAccounts,
      );

      expect(parsed.suggestedType, TransactionType.transfer);
      expect(parsed.suggestedToAccountId, 'acc_truemoney');
    });

    test('classifies merchant / bill payment slip as Real Spending (expense)', () {
      const ocr = '''
SCB EASY
Payment Completed
Biller: 7-Eleven CP ALL Co., Ltd.
Amount 245.00 THB
Fee 0.00 THB
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: accountsWithLast4,
        ownerNameKeywords: const ['Somchai'],
      );

      expect(parsed.suggestedType, TransactionType.expense);
      expect(parsed.suggestedToAccountId, isNull);
      expect(parsed.classificationReason, contains('ใช้เงินจริง'));
    });

    test('amountOnly mode extracts amount, date, bank & ref while keeping details empty', () {
      const ocr = '''
K PLUS
28 Dec 2026 11:57
xxx-x-x1234-x
xxx-x-x5678-x
Amount 450.00 THB
Fee 0.00 THB
To: Starbucks Siam Paragon
Ref: 016359193706BOR03725
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: ocr,
        merchantRules: defaultRules,
        accounts: accountsWithLast4,
        amountOnly: true,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(450.00, 0.001));
      expect(parsed.bankCode, '004');
      expect(parsed.bankName, 'KBANK');
      expect(parsed.slipRefId, '016359193706BOR03725');
      expect(parsed.merchantOrRecipient, isNull);
      expect(parsed.senderName, isNull);
      expect(parsed.memo, isNull);
      expect(parsed.suggestedType, TransactionType.expense);
      expect(parsed.suggestedCategoryId, 'cat_other_exp');
      expect(parsed.rawOcrText, isEmpty);
    });

    test('auto-detects Dime! FX THB->USD Offshore Investment slip even in amountOnly mode', () {
      const dimeOcr = '''
Status (As of 30 Dec 2026 - 12:31 AM)
Transferring
Your order is being processed.
Exchange from
12,999.82 THB
Payment Account : Dime! Save
To
381.45 USD
Receiving Account : Dime! USD
Exchange Rate
1 USD = 34.08 THB
Current Exchange Rate
Submission Date
30 Dec 2026 - 12:31 AM
Order ID
FX202612291731417686044
Purpose : Offshore Investment
*The exchange rate is powered by Kiatnakin Phatra Bank. KKP Dime
''';
      final parsed = ThaiSlipParser.parse(
        ocrText: dimeOcr,
        imageWidth: 400,
        imageHeight: 1320,
        merchantRules: defaultRules,
        accounts: accountsWithLast4,
        amountOnly: true,
      );

      expect(parsed.isLikelySlip, isTrue);
      expect(parsed.amount, closeTo(12999.82, 0.001));
      expect(parsed.foreignCurrency, 'USD');
      expect(parsed.foreignAmount, closeTo(381.45, 0.001));
      expect(parsed.exchangeRate, closeTo(34.08, 0.001));
      expect(parsed.suggestedType, TransactionType.invest);
      expect(parsed.suggestedCategoryId, 'cat_inv_us_stock');
      expect(parsed.bankCode, '069');
      expect(parsed.bankName, 'Dime!');
      expect(parsed.merchantOrRecipient, 'Dime!');
      expect(parsed.slipRefId, 'FX202612291731417686044');
      expect(parsed.transactionDate.year, 2026);
      expect(parsed.transactionDate.month, 12);
      expect(parsed.transactionDate.day, 30);
      expect(parsed.transactionDate.hour, 0);
      expect(parsed.transactionDate.minute, 31);
      expect(parsed.confidence, greaterThanOrEqualTo(0.85));
    });
  });
}
