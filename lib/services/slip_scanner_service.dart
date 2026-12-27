import 'dart:io';
import 'dart:ui' as ui;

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
  final int albumsFound;
  final int imagesChecked;
  final int slipsFound;
  final int qrDecodedCount;
  final int skippedAlreadyScanned;
  final bool permissionDenied;
  final String? lastError;
  final List<PendingSlipModel> detectedSlips;

  const DeviceScanSummary({
    this.albumsFound = 0,
    required this.imagesChecked,
    required this.slipsFound,
    this.qrDecodedCount = 0,
    required this.skippedAlreadyScanned,
    required this.permissionDenied,
    this.lastError,
    required this.detectedSlips,
  });
}

/// 100% Offline On-Device Slip Scanner Service.
/// Improvements in v1.1:
/// - Removes brittle MediaStore SizeConstraint & DATE_TAKEN filters that missed Thai bank slips
/// - Uses originFile fallback for Android 10-15 Scoped Storage reliability
/// - Adds fast native Skia (`dart:ui`) bottom-half & bottom-right QR crop booster
///   to decode small/colored Thai bank MiniQRs that full-image ML Kit misses
/// - Surfaces clear scan diagnostics & supports forceRescan
class SlipScannerService {
  final DatabaseHelper _db;
  final Uuid _uuid = const Uuid();

  SlipScannerService(this._db);

  Future<DeviceScanSummary> scanDeviceForNewSlips({
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    List<String> ownerNameKeywords = const [],
    int lookbackDays = 14,
    int maxImagesPerScan = 80,
    bool forceRescan = false,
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

    if (forceRescan) {
      await _db.clearScannedAssetsHistory();
    }

    // Do NOT apply SizeConstraint or createTimeCond in MediaStore query because
    // many Thai bank apps save slip images without EXIF DATE_TAKEN or with width=0.
    final filterOption = FilterOptionGroup(
      orders: [
        const OrderOption(type: OrderOptionType.updateDate, asc: false),
        const OrderOption(type: OrderOptionType.createDate, asc: false),
      ],
    );

    final albums = await PhotoManager.getAssetPathList(
      type: RequestType.image,
      filterOption: filterOption,
    );

    final prioritizedAlbums = _prioritizeAlbums(albums);
    final cutoff = DateTime.now().subtract(Duration(days: lookbackDays));
    final candidateAssets = <({AssetEntity asset, String albumName})>[];
    final seenIds = <String>{};

    for (final album in prioritizedAlbums) {
      if (candidateAssets.length >= maxImagesPerScan) break;
      final remaining = maxImagesPerScan - candidateAssets.length;
      final count = await album.assetCountAsync;
      if (count <= 0) continue;

      final pageSize = remaining < count ? remaining : count;
      final assets = await album.getAssetListPaged(page: 0, size: pageSize);
      for (final asset in assets) {
        if (!seenIds.add(asset.id)) continue;

        // Safe date filtering in Dart: prefer modifiedDateTime or createDateTime
        final bestDate = _bestAssetDate(asset);
        if (bestDate != null &&
            bestDate.year > 2000 &&
            bestDate.isBefore(cutoff)) {
          continue;
        }
        candidateAssets.add((asset: asset, albumName: album.name));
      }
    }

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.all]);

    int checked = 0;
    int skipped = 0;
    int qrDecoded = 0;
    String? lastError;
    final foundSlips = <PendingSlipModel>[];

    try {
      for (final item in candidateAssets) {
        if (!forceRescan) {
          final alreadyScanned = await _db.isAssetScanned(item.asset.id);
          if (alreadyScanned) {
            skipped++;
            continue;
          }
        }

        checked++;
        onProgress?.call(checked, candidateAssets.length);

        File? file;
        try {
          file = await item.asset.originFile ?? await item.asset.file;
        } catch (e) {
          lastError = e.toString();
        }

        if (file == null || !await file.exists()) {
          continue;
        }

        final analysis = await _analyzeImageFile(
          file: file,
          textRecognizer: textRecognizer,
          barcodeScanner: barcodeScanner,
          albumName: item.albumName,
          fallbackDate: _bestAssetDate(item.asset) ?? DateTime.now(),
          imageWidth: item.asset.width > 0 ? item.asset.width : null,
          imageHeight: item.asset.height > 0 ? item.asset.height : null,
          merchantRules: merchantRules,
          accounts: accounts,
          ownerNameKeywords: ownerNameKeywords,
        );

        if (analysis.error != null) {
          lastError = analysis.error;
        }
        if (analysis.qrFound) {
          qrDecoded++;
        }

        final parsed = analysis.parsed;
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
            suggestedToAccountId: parsed.suggestedToAccountId,
            classificationReason: parsed.classificationReason,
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
        } else if (analysis.error == null) {
          // Only cache as non-slip if ML Kit succeeded without runtime errors
          await _db.markAssetScanned(item.asset.id, wasSlip: false);
        }
      }
    } finally {
      await textRecognizer.close();
      await barcodeScanner.close();
    }

    return DeviceScanSummary(
      albumsFound: albums.length,
      imagesChecked: checked,
      slipsFound: foundSlips.length,
      qrDecodedCount: qrDecoded,
      skippedAlreadyScanned: skipped,
      permissionDenied: false,
      lastError: lastError,
      detectedSlips: foundSlips,
    );
  }

  /// Scans a single image file (from gallery picker, camera, or Share Intent).
  Future<PendingSlipModel?> scanSingleFile({
    required String filePath,
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    List<String> ownerNameKeywords = const [],
    bool forceAccept = true,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) return null;

    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.all]);

    try {
      final analysis = await _analyzeImageFile(
        file: file,
        textRecognizer: textRecognizer,
        barcodeScanner: barcodeScanner,
        albumName: p.basename(p.dirname(filePath)),
        fallbackDate: await file.lastModified(),
        merchantRules: merchantRules,
        accounts: accounts,
        ownerNameKeywords: ownerNameKeywords,
      );

      final parsed = analysis.parsed;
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
        suggestedToAccountId: parsed.suggestedToAccountId,
        classificationReason: parsed.classificationReason,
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

  DateTime? _bestAssetDate(AssetEntity asset) {
    final mod = asset.modifiedDateTime;
    final cre = asset.createDateTime;
    if (mod.year > 2000 && cre.year > 2000) {
      return mod.isAfter(cre) ? mod : cre;
    }
    if (mod.year > 2000) return mod;
    if (cre.year > 2000) return cre;
    return null;
  }

  Future<({ParsedSlipData? parsed, bool qrFound, String? error})>
      _analyzeImageFile({
    required File file,
    required TextRecognizer textRecognizer,
    required BarcodeScanner barcodeScanner,
    required String? albumName,
    required DateTime fallbackDate,
    int? imageWidth,
    int? imageHeight,
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    List<String> ownerNameKeywords = const [],
  }) async {
    try {
      final inputImage = InputImage.fromFilePath(file.path);

      // Step 1: Run full-image Barcode QR & OCR in parallel
      final results = await Future.wait([
        barcodeScanner.processImage(inputImage),
        textRecognizer.processImage(inputImage),
      ]);

      final barcodes = results[0] as List<Barcode>;
      final recognizedText = results[1] as RecognizedText;

      final qrPayloads = <String>{
        for (final b in barcodes)
          if ((b.rawValue ?? b.displayValue ?? '').isNotEmpty)
            (b.rawValue ?? b.displayValue)!,
      };

      // Step 2: QR Crop Booster!
      if (qrPayloads.isEmpty && recognizedText.text.trim().length >= 8) {
        final croppedQrs = await _scanCroppedMiniQrRegions(
          file: file,
          barcodeScanner: barcodeScanner,
        );
        qrPayloads.addAll(croppedQrs);
      }

      final parsed = ThaiSlipParser.parse(
        ocrText: recognizedText.text,
        qrPayloads: qrPayloads.toList(),
        albumName: albumName,
        fallbackDate: fallbackDate,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        merchantRules: merchantRules,
        accounts: accounts,
        ownerNameKeywords: ownerNameKeywords,
      );

      return (parsed: parsed, qrFound: qrPayloads.isNotEmpty, error: null);
    } catch (e) {
      return (parsed: null, qrFound: false, error: e.toString());
    }
  }

  /// Uses Flutter's native Skia image codec (`dart:ui`) to crop the bottom-right
  /// quadrant and bottom half of tall bank slips so ML Kit reads small MiniQRs.
  Future<List<String>> _scanCroppedMiniQrRegions({
    required File file,
    required BarcodeScanner barcodeScanner,
  }) async {
    final found = <String>[];
    ui.Image? decoded;
    try {
      // Skip giant multi-megabyte DSLR photos to keep gallery scan snappy
      final fileSize = await file.length();
      if (fileSize > 6 * 1024 * 1024) return found;

      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      decoded = frame.image;

      final w = decoded.width.toDouble();
      final h = decoded.height.toDouble();
      if (w < 200 || h < 200) return found;

      final tempDir = await getTemporaryDirectory();

      // Region 1: Bottom-right quadrant (K PLUS, SCB, KMA, BBL)
      // Region 2: Full bottom half (Krungthai NEXT, ttb, MyMo, PromptPay)
      final crops = <ui.Rect>[
        ui.Rect.fromLTWH(w * 0.42, h * 0.52, w * 0.58, h * 0.48),
        ui.Rect.fromLTWH(0, h * 0.50, w, h * 0.50),
      ];

      for (final rect in crops) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        const scale = 1.5;
        final dstW = (rect.width * scale).clamp(320.0, 1400.0);
        final dstH = (rect.height * scale).clamp(320.0, 1400.0);

        canvas.drawImageRect(
          decoded,
          rect,
          ui.Rect.fromLTWH(0, 0, dstW, dstH),
          ui.Paint()..filterQuality = ui.FilterQuality.high,
        );

        final picture = recorder.endRecording();
        final croppedImg = await picture.toImage(dstW.round(), dstH.round());
        final pngBytes =
            await croppedImg.toByteData(format: ui.ImageByteFormat.png);
        croppedImg.dispose();
        picture.dispose();

        if (pngBytes == null) continue;

        final tmpFile = File(
          p.join(tempDir.path, 'qr_crop_${_uuid.v4()}.png'),
        );
        try {
          await tmpFile.writeAsBytes(pngBytes.buffer.asUint8List());
          final barcodes = await barcodeScanner.processImage(
            InputImage.fromFilePath(tmpFile.path),
          );
          for (final b in barcodes) {
            final val = b.rawValue ?? b.displayValue;
            if (val != null && val.isNotEmpty) {
              found.add(val);
            }
          }
          if (found.isNotEmpty) break;
        } finally {
          if (await tmpFile.exists()) {
            await tmpFile.delete();
          }
        }
      }
    } catch (_) {
      // Non-fatal booster; fall back cleanly to OCR
    } finally {
      decoded?.dispose();
    }
    return found;
  }

  List<AssetPathEntity> _prioritizeAlbums(List<AssetPathEntity> albums) {
    int priorityOf(AssetPathEntity album) {
      final name = album.name.toLowerCase();
      for (final bank in SeedData.thaiBanks) {
        if (bank.folderHints.any((h) => name.contains(h))) {
          return 0; // Dedicated Thai bank slip folder
        }
      }
      if (name.contains('slip') ||
          name.contains('e-slip') ||
          name.contains('eslip')) {
        return 1;
      }
      if (name.contains('pictures') ||
          name.contains('screenshot') ||
          name.contains('download') ||
          name.contains('line')) {
        return 2;
      }
      if (album.isAll) return 3;
      return 4;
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
