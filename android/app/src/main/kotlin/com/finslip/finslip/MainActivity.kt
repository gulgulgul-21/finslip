package com.finslip.finslip

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val shareChannelName = "com.finslip/share_intent"
    private val thaiOcrChannelName = "com.finslip/thai_ocr"

    private var shareChannel: MethodChannel? = null
    private var thaiOcrChannel: MethodChannel? = null
    private var pendingSharedImagePath: String? = null

    private val ocrExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var tessApi: TessBaseAPI? = null
    private var tessInitialized = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
        shareChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedImage" -> {
                    val path = pendingSharedImagePath
                    pendingSharedImagePath = null
                    result.success(path)
                }
                else -> result.notImplemented()
            }
        }

        thaiOcrChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, thaiOcrChannelName)
        thaiOcrChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "recognizeThaiText" -> {
                    val imagePath = call.argument<String>("imagePath")
                    if (imagePath.isNullOrBlank()) {
                        result.success("")
                        return@setMethodCallHandler
                    }
                    ocrExecutor.execute {
                        val recognized = runThaiOcr(imagePath)
                        mainHandler.post {
                            result.success(recognized ?: "")
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        ocrExecutor.execute {
            try {
                tessApi?.recycle()
            } catch (_: Exception) {
            } finally {
                tessApi = null
                tessInitialized = false
            }
        }
        ocrExecutor.shutdown()
        super.onDestroy()
    }

    private fun ensureTessInitialized(): TessBaseAPI? {
        if (tessInitialized && tessApi != null) return tessApi
        return try {
            val tessRoot = File(filesDir, "tesseract")
            val tessDataDir = File(tessRoot, "tessdata")
            if (!tessDataDir.exists()) tessDataDir.mkdirs()

            copyAssetIfMissing("assets/tessdata/tha.traineddata", File(tessDataDir, "tha.traineddata"))
            copyAssetIfMissing("assets/tessdata/eng.traineddata", File(tessDataDir, "eng.traineddata"))

            val api = TessBaseAPI()
            val ok = api.init(tessRoot.absolutePath, "tha+eng")
            if (!ok) {
                api.recycle()
                return null
            }
            api.pageSegMode = TessBaseAPI.PageSegMode.PSM_AUTO
            tessApi = api
            tessInitialized = true
            api
        } catch (_: Exception) {
            null
        }
    }

    private fun copyAssetIfMissing(flutterAssetPath: String, destFile: File) {
        if (destFile.exists() && destFile.length() > 100_000L) return
        val loader = FlutterInjector.instance().flutterLoader()
        val lookupKey = loader.getLookupKeyForAsset(flutterAssetPath)
        assets.open(lookupKey).use { input ->
            FileOutputStream(destFile).use { output ->
                input.copyTo(output)
            }
        }
    }

    private fun runThaiOcr(imagePath: String): String? {
        val file = File(imagePath)
        if (!file.exists()) return null

        val api = ensureTessInitialized() ?: return null
        var bitmap: Bitmap? = null
        return try {
            bitmap = decodeScaledBitmap(imagePath, maxWidth = 1400) ?: return null
            api.setImage(bitmap)
            val text = api.utF8Text
            api.clear()
            text
        } catch (_: Exception) {
            null
        } finally {
            bitmap?.recycle()
        }
    }

    private fun decodeScaledBitmap(path: String, maxWidth: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        var sampleSize = 1
        while (bounds.outWidth / (sampleSize * 2) >= maxWidth) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeFile(path, decodeOpts)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent?.action == Intent.ACTION_SEND && intent.type?.startsWith("image/") == true) {
            val uri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
            if (uri != null) {
                val copiedPath = copyUriToCache(uri)
                if (copiedPath != null) {
                    if (shareChannel != null) {
                        shareChannel?.invokeMethod("onSharedImage", copiedPath)
                    } else {
                        pendingSharedImagePath = copiedPath
                    }
                }
            }
        }
    }

    private fun copyUriToCache(uri: Uri): String? {
        return try {
            val input = contentResolver.openInputStream(uri) ?: return null
            val outDir = File(cacheDir, "shared_slips")
            if (!outDir.exists()) outDir.mkdirs()
            val outFile = File(outDir, "shared_${System.currentTimeMillis()}.jpg")
            input.use { inputStream ->
                FileOutputStream(outFile).use { outputStream ->
                    inputStream.copyTo(outputStream)
                }
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        }
    }
}
