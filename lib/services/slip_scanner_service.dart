import 'dart:io';

import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../data/seed_data.dart';
import '../models/account_model.dart';
import '../models/merchant_rule_model.dart';
import '../models/pending_slip_model.dart';
import 'thai_slip_parser.dart';

class DeviceScanSummary {
  final int imagesChecked;
  final int slipsFound;
  final int skippedAlreadyScanned;
  final bool permissionDenied;
  final List<PendingSlipModel> detectedSlips;

  const DeviceScanSummary({
    required this.imagesChecked,
    required this.slipsFound,
    required this.skippedAlreadyScanned,
    required this.permissionDenied,
    required this.detectedSlips,
  });
}

/// 100% Offline On-Device Slip Scanner Service.
/// Uses Google ML Kit (Barcode QR + Text Recognition) + Android MediaStore
/// via photo_manager to automatically detect and parse Thai bank slips.
class SlipScannerService {
  final DatabaseHelper _db;
  final Uuid _uuid = const Uuid();

  SlipScannerService(this._db);

  /// Requests MediaStore / Photo Library permission and scans recent images
  /// prioritizing Thai bank slip folders (K PLUS, SCB EASY, Krungthai NEXT, etc.).
  Future<DeviceScanSummary> scanDeviceForNewSlips({
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    int lookbackDays = 14,
    int maxImagesPerScan = 60,
    void Function(int checked, int total)? onProgress,
  }) async {
    final permission = await PhotoManager.requestPermissionExtend();
    if (!permission.isAuth && !permission.hasAccess) {
      return const DeviceScanSummary(
        imagesChecked: 0,
        slipsFound: 0,
        skippedAlreadyScanned: 0,
        permissionDenied: true,
        detectedSlips: [],
      );
    }

    final cutoff = DateTime.now().subtract(Duration(days: lookbackDays));
    final filterOption = FilterOptionGroup(
      imageOption: const FilterOption(
        sizeConstraint: SizeConstraint(minWidth: 300, minHeight: 400),
      ),
      createTimeCond: DateTimeCond(
        min: cutoff,
        max: DateTime.now().add(const Duration(days: 1)),
      ),
      orders: [
        const OrderOption(type: OrderOptionType.createDate, asc: false),
      ],
    );

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: filterOption,
    );

    // Prioritize known Thai bank folders first, then Screenshots / Pictures / All
    final prioritizedAlbums = _prioritizeAlbums(albums);
    final candidateAssets = <({AssetEntity asset, String albumName})>[];
    final seenIds = <String>{};

    for (final album in prioritizedAlbums) {
      if (candidateAssets.length >= maxImagesPerScan) break;
      final remaining = maxImagesPerScan - candidateAssets.length;
      final assets = await album.getAssetListRange(
        start: 0,
        end: remaining,
      );
      for (final asset in assets) {
        if (seenIds.add(asset.id)) {
          candidateAssets.add((asset: asset, albumName: album.name));
        }
      }
    }

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);

    int checked = 0;
    int skipped = 0;
    final foundSlips = <PendingSlipModel>[];

    try {
      for (final item in candidateAssets) {
        final alreadyScanned = await _db.isAssetScanned(item.asset.id);
        if (alreadyScanned) {
          skipped++;
          continue;
        }

        checked++;
        onProgress?.call(checked, candidateAssets.length);

        final file = await item.asset.file;
        if (file == null || !await file.exists()) {
          await _db.markAssetScanned(item.asset.id, wasSlip: false);
          continue;
        }

        final parsed = await _analyzeImageFile(
          file: file,
          textRecognizer: textRecognizer,
          barcodeScanner: barcodeScanner,
          albumName: item.albumName,
          fallbackDate: item.asset.createDateTime,
          merchantRules: merchantRules,
          accounts: accounts,
        );

        if (parsed != null && parsed.isLikelySlip) {
          final persistedPath = await _persistSlipCopy(file);
          final isDup = parsed.slipRefId != null &&
              await _db.hasTransactionWithSlipRef(parsed.slipRefId!);

          final slip = PendingSlipModel(
            id: _uuid.v4(),
            mediaAssetId: item.asset.id,
            imagePath: persistedPath,
            amount: parsed.amount,
            suggestedType: parsed.suggestedType,
            suggestedCategoryId: parsed.suggestedCategoryId,
            suggestedAccountId: parsed.suggestedAccountId,
            transactionDate: parsed.transactionDate,
            bankCode: parsed.bankCode,
            bankName: parsed.bankName,
            slipRefId: parsed.slipRefId,
            merchantOrRecipient: parsed.merchantOrRecipient,
            rawOcrText: parsed.rawOcrText,
            rawQrPayload: parsed.rawQrPayload,
            confidence: parsed.confidence,
            isPossibleDuplicate: isDup,
            detectedAt: DateTime.now(),
          );

          await _db.upsertPendingSlip(slip);
          await _db.markAssetScanned(item.asset.id, wasSlip: true);
          foundSlips.add(slip);
        } else {
          await _db.markAssetScanned(item.asset.id, wasSlip: false);
        }
      }
    } finally {
      await textRecognizer.close();
      await barcodeScanner.close();
    }

    return DeviceScanSummary(
      imagesChecked: checked,
      slipsFound: foundSlips.length,
      skippedAlreadyScanned: skipped,
      permissionDenied: false,
      detectedSlips: foundSlips,
    );
  }

  /// Scans a single image file (from gallery picker, camera, or Share Intent).
  Future<PendingSlipModel?> scanSingleFile({
    required String filePath,
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    bool forceAccept = true,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) return null;

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);

    try {
      final parsed = await _analyzeImageFile(
        file: file,
        textRecognizer: textRecognizer,
        barcodeScanner: barcodeScanner,
        albumName: p.basename(p.dirname(filePath)),
        fallbackDate: await file.lastModified(),
        merchantRules: merchantRules,
        accounts: accounts,
      );

      if (parsed == null) return null;
      if (!forceAccept && !parsed.isLikelySlip) return null;

      final persistedPath = await _persistSlipCopy(file);
      final isDup = parsed.slipRefId != null &&
          await _db.hasTransactionWithSlipRef(parsed.slipRefId!);

      return PendingSlipModel(
        id: _uuid.v4(),
        imagePath: persistedPath,
        amount: parsed.amount,
        suggestedType: parsed.suggestedType,
        suggestedCategoryId: parsed.suggestedCategoryId,
        suggestedAccountId: parsed.suggestedAccountId,
        transactionDate: parsed.transactionDate,
        bankCode: parsed.bankCode,
        bankName: parsed.bankName,
        slipRefId: parsed.slipRefId,
        merchantOrRecipient: parsed.merchantOrRecipient,
        rawOcrText: parsed.rawOcrText,
        rawQrPayload: parsed.rawQrPayload,
        confidence: parsed.confidence,
        isPossibleDuplicate: isDup,
        detectedAt: DateTime.now(),
      );
    } finally {
      await textRecognizer.close();
      await barcodeScanner.close();
    }
  }

  Future<ParsedSlipData?> _analyzeImageFile({
    required File file,
    required TextRecognizer textRecognizer,
    required BarcodeScanner barcodeScanner,
    required String? albumName,
    required DateTime fallbackDate,
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
  }) async {
    try {
      final inputImage = InputImage.fromFilePath(file.path);

      // Run QR scanning & OCR in parallel for speed
      final results = await Future.wait([
        barcodeScanner.processImage(inputImage),
        textRecognizer.processImage(inputImage),
      ]);

      final barcodes = results[0] as List<Barcode>;
      final recognizedText = results[1] as RecognizedText;

      final qrPayloads = barcodes
          .map((b) => b.rawValue)
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();

      return ThaiSlipParser.parse(
        ocrText: recognizedText.text,
        qrPayloads: qrPayloads,
        albumName: albumName,
        fallbackDate: fallbackDate,
        merchantRules: merchantRules,
        accounts: accounts,
      );
    } catch (_) {
      return null;
    }
  }

  List<AssetPathEntity> _prioritizeAlbums(List<AssetPathEntity> albums) {
    int priorityOf(AssetPathEntity album) {
      final name = album.name.toLowerCase();
      for (final bank in SeedData.thaiBanks) {
        if (bank.folderHints.any((h) => name.contains(h))) {
          return 0; // Highest priority: dedicated Thai bank slip folder
        }
      }
      if (name.contains('slip') || name.contains('e-slip')) return 1;
      if (name.contains('screenshot') || name.contains('pictures')) return 2;
      if (name.contains('download')) return 3;
      if (album.isAll) return 4;
      return 5;
    }

    final sorted = List<AssetPathEntity>.from(albums);
    sorted.sort((a, b) => priorityOf(a).compareTo(priorityOf(b)));
    return sorted;
  }

  Future<String> _persistSlipCopy(File source) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final slipDir = Directory(p.join(appDir.path, 'slips'));
      if (!await slipDir.exists()) {
        await slipDir.create(recursive: true);
      }
      final ext = p.extension(source.path).isEmpty
          ? '.jpg'
          : p.extension(source.path);
      final targetPath = p.join(slipDir.path, 'slip_${_uuid.v4()}$ext');
      await source.copy(targetPath);
      return targetPath;
    } catch (_) {
      return source.path;
    }
  }
}
