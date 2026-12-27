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
  String get transfer => t('โอนระหว่างบัญชี', 'Transfer');
  String get totalBalance => t('ยอดเงินคงเหลือรวม', 'Total Net Worth');
  String get netCashflow => t('คงเหลือสุทธิเดือนนี้', 'Monthly Net');
  String get save => t('บันทึก', 'Save');
  String get cancel => t('ยกเลิก', 'Cancel');
  String get delete => t('ลบ', 'Delete');
  String get edit => t('แก้ไข', 'Edit');
  String get undo => t('เลิกทำ', 'Undo');
  String get add => t('เพิ่ม', 'Add');
  String get all => t('ทั้งหมด', 'All');
  String get wallets => t('กระเป๋าเงิน & บัญชี', 'Wallets & Accounts');
  String get recentTransactions => t('รายการล่าสุด', 'Recent Activity');
  String get seeAll => t('ดูทั้งหมด', 'See all');
  String get noTransactionsYet =>
      t('ยังไม่มีรายการในเดือนนี้', 'No transactions yet');
  String get scanSlip => t('สแกนสลิป', 'Scan Slip');
  String get autoSlipInbox => t('กล่องสลิปอัตโนมัติ', 'Auto Slip Inbox');
  String get scanDeviceSlips =>
      t('สแกนหาสลิปใหม่ในเครื่อง', 'Scan Device for Slips');
  String get scanningSlips =>
      t('กำลังสแกนสลิปบนเครื่องแบบ Offline...', 'Scanning slips offline...');
}
