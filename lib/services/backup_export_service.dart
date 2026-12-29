import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/database_helper.dart';
import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';

class BackupExportService {
  final DatabaseHelper _db;

  BackupExportService(this._db);

  /// Exports all transactions to a UTF-8 with BOM CSV file (Excel-safe for Thai)
  /// and opens the Android share sheet.
  Future<File> exportTransactionsCsv({
    required List<TransactionModel> transactions,
    required Map<String, CategoryModel> categoryMap,
    required Map<String, AccountModel> accountMap,
    bool shareFile = true,
  }) async {
    final buffer = StringBuffer();
    // UTF-8 BOM so Microsoft Excel renders Thai characters properly
    buffer.write('\uFEFF');
    buffer.writeln(
      'Date,Time,Type,Amount,ForeignCurrency,ForeignAmount,ExchangeRate,AssetSymbol,Category,Account,ToAccount,Merchant,Note,Bank,SlipRef,AutoDetected',
    );

    final dateFmt = DateFormat('yyyy-MM-dd');
    final timeFmt = DateFormat('HH:mm');

    for (final tx in transactions) {
      final cat = categoryMap[tx.categoryId];
      final acc = accountMap[tx.accountId];
      final toAcc = tx.toAccountId != null ? accountMap[tx.toAccountId!] : null;

      final row = [
        dateFmt.format(tx.dateTime),
        timeFmt.format(tx.dateTime),
        tx.type.name,
        tx.amount.toStringAsFixed(2),
        tx.foreignCurrency ?? '',
        tx.foreignAmount != null ? tx.foreignAmount!.toStringAsFixed(2) : '',
        tx.exchangeRate != null ? tx.exchangeRate!.toStringAsFixed(4) : '',
        tx.assetSymbol ?? '',
        cat?.nameTh ?? tx.categoryId,
        acc?.name ?? tx.accountId,
        toAcc?.name ?? '',
        tx.merchantName ?? '',
        tx.note,
        tx.bankName ?? '',
        tx.slipRefId ?? '',
        tx.isAutoDetected ? 'YES' : 'NO',
      ].map(_csvEscape).join(',');

      buffer.writeln(row);
    }

    final dir = await getApplicationDocumentsDirectory();
    final ts = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File(p.join(dir.path, 'MoneyTrack_Transactions_$ts.csv'));
    await file.writeAsString(buffer.toString(), encoding: utf8);

    if (shareFile) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Money Track Transactions CSV Export',
        ),
      );
    }
    return file;
  }

  /// Exports the entire SQLite database as a portable JSON backup file.
  Future<File> exportJsonBackup({bool shareFile = true}) async {
    final data = await _db.exportAllData();
    final jsonString = const JsonEncoder.withIndent('  ').convert(data);

    final dir = await getApplicationDocumentsDirectory();
    final ts = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final file = File(p.join(dir.path, 'MoneyTrack_Backup_$ts.json'));
    await file.writeAsString(jsonString, encoding: utf8);

    if (shareFile) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Money Track Full Backup JSON',
        ),
      );
    }
    return file;
  }

  /// Lets the user pick a Money Track (or legacy FinSlip) JSON backup file and restores all data locally.
  Future<bool> importJsonBackup() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (files.isEmpty || files.first.path == null) return false;

    final file = File(files.first.path!);
    final raw = await file.readAsString(encoding: utf8);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> ||
        (decoded['app'] != 'Money Track' && decoded['app'] != 'FinSlip')) {
      throw const FormatException('Invalid Money Track backup file');
    }

    await _db.importAllData(decoded);
    return true;
  }

  String _csvEscape(String value) {
    final escaped = value.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('\n') ||
        escaped.contains('"')) {
      return '"$escaped"';
    }
    return escaped;
  }
}
