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
import 'thai_ocr_service.dart';
import 'thai_slip_parser.dart';

class DeviceAlbumInfo {
  final String id;
  final String name;
  final int assetCount;
  final bool isBankOrSlipAlbum;

  const DeviceAlbumInfo({
    required this.id,
    required this.name,
    required this.assetCount,
    required this.isBankOrSlipAlbum,
  });
}

class DeviceScanSummary {
  final int albumsFound;
  final List<String> albumNames;
  final int imagesChecked;
  final int slipsFound;
  final int autoLoggedCount;
  final int qrDecodedCount;
  final int ocrNonEmptyCount;
  final int thaiOcrCount;
  final int skippedAlreadyScanned;
  final bool permissionDenied;
  final bool permissionLimited;
  final String permissionStateLabel;
  final String? lastError;
  final List<PendingSlipModel> detectedSlips;

  const DeviceScanSummary({
    this.albumsFound = 0,
    this.albumNames = const [],
    required this.imagesChecked,
    required this.slipsFound,
    this.autoLoggedCount = 0,
    this.qrDecodedCount = 0,
    this.ocrNonEmptyCount = 0,
    this.thaiOcrCount = 0,
    required this.skippedAlreadyScanned,
    required this.permissionDenied,
    this.permissionLimited = false,
    this.permissionStateLabel = '',
    this.lastError,
    required this.detectedSlips,
  });

  DeviceScanSummary copyWith({int? autoLoggedCount}) {
    return DeviceScanSummary(
      albumsFound: albumsFound,
      albumNames: albumNames,
      imagesChecked: imagesChecked,
      slipsFound: slipsFound,
      autoLoggedCount: autoLoggedCount ?? this.autoLoggedCount,
      qrDecodedCount: qrDecodedCount,
      ocrNonEmptyCount: ocrNonEmptyCount,
      thaiOcrCount: thaiOcrCount,
      skippedAlreadyScanned: skippedAlreadyScanned,
      permissionDenied: permissionDenied,
      permissionLimited: permissionLimited,
      permissionStateLabel: permissionStateLabel,
      lastError: lastError,
      detectedSlips: detectedSlips,
    );
  }
}

/// 100% Offline On-Device Slip Scanner Service.
/// v1.2.1 critical fixes for Android 13 / 14 / 15 (including Xiaomi HyperOS / Samsung OneUI):
/// - Requests ONLY `RequestType.image` (fixes PhotoManager defaulting to `RequestType.common`
///   which failed when READ_MEDIA_VIDEO was not declared in AndroidManifest.xml!)
/// - Full try/catch with rich diagnostic reporting (permission state, albums, OCR/QR counts)
/// - Album list discovery so users can pick a specific slip album (e.g. K PLUS, SCB, Pictures)
/// - Fair per-album quota so Screenshots/Camera never starve Thai bank slip albums
/// - Supports scanning up to 250 images + All-Time lookback (lookbackDays == 0)
class SlipScannerService {
  static const PermissionRequestOption imagePermissionOption =
      PermissionRequestOption(
    iosAccessLevel: IosAccessLevel.readWrite,
    androidPermission: AndroidPermission(
      type: RequestType.image,
      mediaLocation: false,
    ),
  );

  final DatabaseHelper _db;
  final Uuid _uuid = const Uuid();

  SlipScannerService(this._db);

  /// Requests image-only permission cleanly on Android 13/14/15 and iOS.
  Future<PermissionState> requestImagePermission() {
    return PhotoManager.requestPermissionExtend(
      requestOption: imagePermissionOption,
    );
  }

  /// Lists available image albums on the device prioritized with Thai bank folders first.
  Future<List<DeviceAlbumInfo>> listDeviceAlbums() async {
    try {
      final permission = await requestImagePermission();
      if (!permission.isAuth && !permission.hasAccess) {
        return const [];
      }

      final albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        filterOption: FilterOptionGroup(
          orders: [
            const OrderOption(type: OrderOptionType.updateDate, asc: false),
            const OrderOption(type: OrderOptionType.createDate, asc: false),
          ],
        ),
      );

      final sorted = _prioritizeAlbums(albums);
      final result = <DeviceAlbumInfo>[];
      for (final album in sorted) {
        final count = await album.assetCountAsync;
        if (count <= 0) continue;
        result.add(
          DeviceAlbumInfo(
            id: album.id,
            name: album.isAll ? 'ทั้งหมด (Recent / All)' : album.name,
            assetCount: count,
            isBankOrSlipAlbum: _isBankOrSlipFolder(album.name),
          ),
        );
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<DeviceScanSummary> scanDeviceForNewSlips({
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    List<String> ownerNameKeywords = const [],
    List<String> ownAccountLast4 = const [],
    int lookbackDays = 30, // 0 means All Time
    int maxImagesPerScan = 250,
    String? targetAlbumId,
    bool forceRescan = false,
    void Function(int checked, int total)? onProgress,
  }) async {
    try {
      final permission = await requestImagePermission();
      final isLimited = permission == PermissionState.limited;

      if (!permission.isAuth && !permission.hasAccess) {
        return DeviceScanSummary(
          imagesChecked: 0,
          slipsFound: 0,
          skippedAlreadyScanned: 0,
          permissionDenied: true,
          permissionLimited: false,
          permissionStateLabel: permission.name,
          detectedSlips: const [],
        );
      }

      if (forceRescan) {
        await _db.clearScannedAssetsHistory();
      }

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
      final albumNames = prioritizedAlbums
          .take(8)
          .map((a) => a.isAll ? 'All' : a.name)
          .toList();

      final cutoff = lookbackDays > 0
          ? DateTime.now().subtract(Duration(days: lookbackDays))
          : null;

      final candidateAssets = <({AssetEntity asset, String albumName})>[];
      final seenIds = <String>{};

      final albumsToScan = targetAlbumId != null
          ? prioritizedAlbums.where((a) => a.id == targetAlbumId).toList()
          : prioritizedAlbums;

      for (final album in albumsToScan) {
        if (candidateAssets.length >= maxImagesPerScan) break;
        final count = await album.assetCountAsync;
        if (count <= 0) continue;

        final remaining = maxImagesPerScan - candidateAssets.length;
        // Fair per-album cap when scanning all albums so a huge Screenshots or Camera
        // folder doesn't starve dedicated Thai bank slip folders!
        final int albumCap;
        if (targetAlbumId != null) {
          albumCap = remaining;
        } else if (_isBankOrSlipFolder(album.name)) {
          albumCap = remaining < 180 ? remaining : 180;
        } else if (album.isAll) {
          albumCap = remaining;
        } else {
          albumCap = remaining < 60 ? remaining : 60;
        }

        final pageSize = albumCap < count ? albumCap : count;
        final assets = await album.getAssetListPaged(page: 0, size: pageSize);
        for (final asset in assets) {
          if (!seenIds.add(asset.id)) continue;

          if (cutoff != null) {
            final bestDate = _bestAssetDate(asset);
            if (bestDate != null &&
                bestDate.year > 2000 &&
                bestDate.isBefore(cutoff)) {
              continue;
            }
          }
          candidateAssets.add((asset: asset, albumName: album.name));
        }
      }

      final textRecognizer =
          TextRecognizer(script: TextRecognitionScript.latin);
      final barcodeScanner = BarcodeScanner(formats: [BarcodeFormat.all]);

      int checked = 0;
      int skipped = 0;
      int qrDecoded = 0;
      int ocrNonEmpty = 0;
      int thaiOcrUsed = 0;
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
            file = await item.asset.file ?? await item.asset.originFile;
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
            ownAccountLast4: ownAccountLast4,
          );

          if (analysis.error != null) {
            lastError = analysis.error;
          }
          if (analysis.qrFound) qrDecoded++;
          if (analysis.ocrNonEmpty) ocrNonEmpty++;
          if (analysis.thaiOcrUsed) thaiOcrUsed++;

          final parsed = analysis.parsed;
          if (parsed != null && parsed.isLikelySlip) {
            final persistedPath = await _persistSlipCopy(file);
            final isDup = parsed.slipRefId != null &&
                await _db.hasTransactionWithSlipRef(parsed.slipRefId!);

            final cleanReason = parsed.memo != null && parsed.memo!.isNotEmpty
                ? '${parsed.memo!} • ${parsed.classificationReason}'
                : parsed.classificationReason;

            final slip = PendingSlipModel(
              id: _uuid.v4(),
              mediaAssetId: item.asset.id,
              imagePath: persistedPath,
              amount: parsed.amount,
              suggestedType: parsed.suggestedType,
              suggestedCategoryId: parsed.suggestedCategoryId,
              suggestedAccountId: parsed.suggestedAccountId,
              suggestedToAccountId: parsed.suggestedToAccountId,
              classificationReason: cleanReason,
              transactionDate: parsed.transactionDate,
              bankCode: parsed.bankCode,
              bankName: parsed.bankName,
              slipRefId: parsed.slipRefId,
              merchantOrRecipient: parsed.merchantOrRecipient ?? parsed.memo,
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
            await _db.markAssetScanned(item.asset.id, wasSlip: false);
          }
        }
      } finally {
        await textRecognizer.close();
        await barcodeScanner.close();
      }

      return DeviceScanSummary(
        albumsFound: albums.length,
        albumNames: albumNames,
        imagesChecked: checked,
        slipsFound: foundSlips.length,
        qrDecodedCount: qrDecoded,
        ocrNonEmptyCount: ocrNonEmpty,
        thaiOcrCount: thaiOcrUsed,
        skippedAlreadyScanned: skipped,
        permissionDenied: false,
        permissionLimited: isLimited,
        permissionStateLabel: permission.name,
        lastError: lastError,
        detectedSlips: foundSlips,
      );
    } catch (e) {
      return DeviceScanSummary(
        imagesChecked: 0,
        slipsFound: 0,
        skippedAlreadyScanned: 0,
        permissionDenied: false,
        permissionStateLabel: 'error',
        lastError: e.toString(),
        detectedSlips: const [],
      );
    }
  }

  /// Scans a single image file (from gallery picker, camera, or Share Intent).
  Future<PendingSlipModel?> scanSingleFile({
    required String filePath,
    required List<MerchantRuleModel> merchantRules,
    required List<AccountModel> accounts,
    List<String> ownerNameKeywords = const [],
    List<String> ownAccountLast4 = const [],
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
        ownAccountLast4: ownAccountLast4,
        forceThaiOcr: forceAccept,
      );

      final parsed = analysis.parsed;
      if (parsed == null) return null;
      if (!forceAccept && !parsed.isLikelySlip) return null;

      final persistedPath = await _persistSlipCopy(file);
      final isDup = parsed.slipRefId != null &&
          await _db.hasTransactionWithSlipRef(parsed.slipRefId!);

      final cleanReason = parsed.memo != null && parsed.memo!.isNotEmpty
          ? '${parsed.memo!} • ${parsed.classificationReason}'
          : parsed.classificationReason;

      return PendingSlipModel(
        id: _uuid.v4(),
        imagePath: persistedPath,
        amount: parsed.amount,
        suggestedType: parsed.suggestedType,
        suggestedCategoryId: parsed.suggestedCategoryId,
        suggestedAccountId: parsed.suggestedAccountId,
        suggestedToAccountId: parsed.suggestedToAccountId,
        classificationReason: cleanReason,
        transactionDate: parsed.transactionDate,
        bankCode: parsed.bankCode,
        bankName: parsed.bankName,
        slipRefId: parsed.slipRefId,
        merchantOrRecipient: parsed.merchantOrRecipient ?? parsed.memo,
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

  Future<
      ({
        ParsedSlipData? parsed,
        bool qrFound,
        bool ocrNonEmpty,
        bool thaiOcrUsed,
        String? error,
      })> _analyzeImageFile({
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
    List<String> ownAccountLast4 = const [],
    bool forceThaiOcr = false,
  }) async {
    try {
      final inputImage = InputImage.fromFilePath(file.path);

      // Stage 1: Fast full-image Barcode QR & ML Kit Latin OCR in parallel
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

      // Stage 1b: QR Crop Booster for small MiniQRs in bottom-right corner
      if (qrPayloads.isEmpty && recognizedText.text.trim().length >= 4) {
        final croppedQrs = await _scanCroppedMiniQrRegions(
          file: file,
          barcodeScanner: barcodeScanner,
        );
        qrPayloads.addAll(croppedQrs);
      }

      var parsed = ThaiSlipParser.parse(
        ocrText: recognizedText.text,
        qrPayloads: qrPayloads.toList(),
        albumName: albumName,
        fallbackDate: fallbackDate,
        imageWidth: imageWidth,
        imageHeight: imageHeight,
        merchantRules: merchantRules,
        accounts: accounts,
        ownerNameKeywords: ownerNameKeywords,
        ownAccountLast4: ownAccountLast4,
      );

      // Stage 2: Offline Thai OCR (Tesseract 5.5 tha+eng) ONLY on detected bank slips!
      // Reads real Thai sender/receiver/merchant names & Thai memos without slowing down
      // scanning of non-slip personal photos.
      bool thaiOcrUsed = false;
      if (parsed.isLikelySlip || forceThaiOcr) {
        final thaiText = await ThaiOcrService.recognizeText(file.path);
        if (thaiText != null && thaiText.trim().isNotEmpty) {
          thaiOcrUsed = true;
          parsed = ThaiSlipParser.parse(
            ocrText: recognizedText.text,
            thaiOcrText: thaiText,
            qrPayloads: qrPayloads.toList(),
            albumName: albumName,
            fallbackDate: fallbackDate,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            merchantRules: merchantRules,
            accounts: accounts,
            ownerNameKeywords: ownerNameKeywords,
            ownAccountLast4: ownAccountLast4,
          );
        }
      }

      return (
        parsed: parsed,
        qrFound: qrPayloads.isNotEmpty,
        ocrNonEmpty: recognizedText.text.trim().isNotEmpty || thaiOcrUsed,
        thaiOcrUsed: thaiOcrUsed,
        error: null,
      );
    } catch (e) {
      return (
        parsed: null,
        qrFound: false,
        ocrNonEmpty: false,
        thaiOcrUsed: false,
        error: e.toString(),
      );
    }
  }

  Future<List<String>> _scanCroppedMiniQrRegions({
    required File file,
    required BarcodeScanner barcodeScanner,
  }) async {
    final found = <String>[];
    ui.Image? decoded;
    try {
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
      // Non-fatal booster
    } finally {
      decoded?.dispose();
    }
    return found;
  }

  bool _isBankOrSlipFolder(String albumName) {
    final name = albumName.toLowerCase();
    for (final bank in SeedData.thaiBanks) {
      if (bank.folderHints.any((h) => name.contains(h))) return true;
    }
    return name.contains('slip') ||
        name.contains('e-slip') ||
        name.contains('eslip') ||
        name.contains('เป๋าตัง') ||
        name.contains('กสิกร') ||
        name.contains('กรุงไทย') ||
        name.contains('ไทยพาณิชย์');
  }

  List<AssetPathEntity> _prioritizeAlbums(List<AssetPathEntity> albums) {
    int priorityOf(AssetPathEntity album) {
      final name = album.name.toLowerCase();
      if (_isBankOrSlipFolder(name)) return 0;
      if (name.contains('pictures') ||
          name.contains('download') ||
          name.contains('line') ||
          name.contains('screenshot')) {
        return 1;
      }
      if (album.isAll) return 2;
      return 3;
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
