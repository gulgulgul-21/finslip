import 'package:intl/intl.dart';

class AppStrings {
  final bool isThai;
  const AppStrings(this.isThai);

  String t(String th, String en) => isThai ? th : en;

  static final NumberFormat _currencyFmt = NumberFormat('#,##0.00');
  static final NumberFormat _compactFmt = NumberFormat('#,##0');

  static String formatBaht(
    double amount, {
    bool hide = false,
    bool showSign = false,
    bool compact = false,
  }) {
    if (hide) return '฿ •••••';
    final prefix = showSign
        ? (amount > 0 ? '+฿' : (amount < 0 ? '-฿' : '฿'))
        : (amount < 0 ? '-฿' : '฿');
    final absVal = amount.abs();
    final formatted = compact && absVal == absVal.roundToDouble()
        ? _compactFmt.format(absVal)
        : _currencyFmt.format(absVal);
    return '$prefix$formatted';
  }

  static String currencySymbol(String code) {
    switch (code.toUpperCase()) {
      case 'USD':
        return '\$';
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'JPY':
      case 'CNY':
        return '¥';
      case 'KRW':
        return '₩';
      case 'SGD':
        return 'S\$';
      case 'HKD':
        return 'HK\$';
      case 'AUD':
        return 'A\$';
      case 'THB':
        return '฿';
      default:
        return '${code.toUpperCase()} ';
    }
  }

  static String formatForeignAmount(
    String currency,
    double amount, {
    bool hide = false,
    bool compact = false,
  }) {
    final upper = currency.toUpperCase();
    final sym = currencySymbol(upper);
    if (hide) return '$sym••••';
    final isZeroDecimal = upper == 'JPY' || upper == 'KRW';
    final absVal = amount.abs();
    final formatted = (isZeroDecimal || (compact && absVal == absVal.roundToDouble()))
        ? _compactFmt.format(absVal)
        : _currencyFmt.format(absVal);
    return '$sym$formatted';
  }

  String formatDate(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return t('วันนี้', 'Today');
    if (diff == 1) return t('เมื่อวาน', 'Yesterday');
    if (isThai) {
      const thMonths = [
        'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
        'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
      ];
      return '${dt.day} ${thMonths[dt.month - 1]} ${dt.year + 543}';
    }
    return DateFormat('d MMM yyyy').format(dt);
  }

  String formatMonthYear(DateTime dt) {
    if (isThai) {
      const thFullMonths = [
        'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
        'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
      ];
      return '${thFullMonths[dt.month - 1]} ${dt.year + 543}';
    }
    return DateFormat('MMMM yyyy').format(dt);
  }

  String formatShortMonth(DateTime dt) {
    if (isThai) {
      const thShort = [
        'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
        'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.',
      ];
      return thShort[dt.month - 1];
    }
    return DateFormat('MMM').format(dt);
  }

  String formatTime(DateTime dt) => DateFormat('HH:mm').format(dt);

  // Navigation
  String get navHome => t('หน้าหลัก', 'Home');
  String get navTransactions => t('รายการ', 'Activity');
  String get navAnalytics => t('วิเคราะห์', 'Analytics');
  String get navPlanning => t('แผนการเงิน', 'Planning');
  String get navSettings => t('ตั้งค่า', 'Settings');

  // Common
  String get appName => 'Money Track';
  String get income => t('รายรับ', 'Income');
  String get expense => t('รายจ่าย', 'Expense');
  String get invest => t('ลงทุน/ออม', 'Invest');
  String get transfer => t('โอนตัวเอง', 'Transfer');
  String get totalBalance => t('ยอดคงเหลือ', 'Balance');
  String get netCashflow => t('สุทธิ', 'Net');
  String get save => t('บันทึก', 'Save');
  String get cancel => t('ยกเลิก', 'Cancel');
  String get delete => t('ลบ', 'Delete');
  String get edit => t('แก้ไข', 'Edit');
  String get undo => t('เลิกทำ', 'Undo');
  String get add => t('เพิ่ม', 'Add');
  String get all => t('ทั้งหมด', 'All');
  String get wallets => t('บัญชี', 'Accounts');
  String get recentTransactions => t('รายการล่าสุด', 'Recent');
  String get seeAll => t('ดูทั้งหมด', 'See all');
  String get noTransactionsYet => t('ยังไม่มีรายการ', 'No entries');
  String get scanSlip => t('สแกนสลิป', 'Scan Slip');
  String get autoSlipInbox => t('ซิงค์สลิป', 'Slip Sync');
  String get scanDeviceSlips => t('สแกนสลิป', 'Scan Slips');
  String get scanningSlips => t('กำลังสแกน...', 'Scanning...');
}
