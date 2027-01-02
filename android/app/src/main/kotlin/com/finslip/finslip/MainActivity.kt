package com.finslip.finslip

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterFragmentActivity() {
    private val shareChannelName = "com.finslip/share_intent"
    private val widgetChannelName = "com.finslip/widget"
    private var methodChannel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null
    private var pendingSharedImagePath: String? = null
    private var pendingQuickAction: String? = null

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
        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, shareChannelName)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedImage" -> {
                    val path = pendingSharedImagePath
                    pendingSharedImagePath = null
                    result.success(path)
                }
                else -> result.notImplemented()
            }
        }

        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannelName)
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialQuickAction" -> {
                    val action = pendingQuickAction
                    pendingQuickAction = null
                    result.success(action)
                }
                "updateWidget" -> {
                    val prefs = getSharedPreferences(
                        MoneyTrackWidgetProvider.PREFS_NAME,
                        Context.MODE_PRIVATE
                    )
                    prefs.edit().apply {
                        putString("title", call.argument<String>("title") ?: "สรุปรายรับ-รายจ่าย")
                        putString("monthLabel", call.argument<String>("monthLabel") ?: "")
                        putString("txCountLabel", call.argument<String>("txCountLabel") ?: "")
                        putString("netLabel", call.argument<String>("netLabel") ?: "คงเหลือสุทธิ")
                        putString("netAmount", call.argument<String>("netAmount") ?: "฿0")
                        putBoolean("isNetPositive", call.argument<Boolean>("isNetPositive") ?: true)
                        putString("incomeText", call.argument<String>("incomeText") ?: "")
                        putString("expenseText", call.argument<String>("expenseText") ?: "")
                        putString("recentTitle", call.argument<String>("recentTitle") ?: "รายการล่าสุด")
                        putString("recent1Title", call.argument<String>("recent1Title") ?: "")
                        putString("recent1Amount", call.argument<String>("recent1Amount") ?: "")
                        putString("recent2Title", call.argument<String>("recent2Title") ?: "")
                        putString("recent2Amount", call.argument<String>("recent2Amount") ?: "")
                        putString("recent3Title", call.argument<String>("recent3Title") ?: "")
                        putString("recent3Amount", call.argument<String>("recent3Amount") ?: "")
                        putString("recent4Title", call.argument<String>("recent4Title") ?: "")
                        putString("recent4Amount", call.argument<String>("recent4Amount") ?: "")
                        putString("recent5Title", call.argument<String>("recent5Title") ?: "")
                        putString("recent5Amount", call.argument<String>("recent5Amount") ?: "")
                        putString("budgetLeftLabel", call.argument<String>("budgetLeftLabel") ?: "")
                        putString("budgetRightLabel", call.argument<String>("budgetRightLabel") ?: "")
                        putInt("budgetPercent", call.argument<Int>("budgetPercent") ?: 0)
                        putBoolean("isOverBudget", call.argument<Boolean>("isOverBudget") ?: false)
                        putString("investLabel", call.argument<String>("investLabel") ?: "พอร์ตลงทุน")
                        putString("investAmount", call.argument<String>("investAmount") ?: "฿0")
                        putString("investFxLabel", call.argument<String>("investFxLabel") ?: "")
                        putString("todoLabel", call.argument<String>("todoLabel") ?: "To-Do")
                        putString("todoStatus", call.argument<String>("todoStatus") ?: "0/0")
                        putString("todoRemaining", call.argument<String>("todoRemaining") ?: "คงเหลือ ฿0")
                        apply()
                    }
                    MoneyTrackWidgetProvider.refreshAll(this)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun handleIntent(intent: Intent?) {
        val quickAction = intent?.getStringExtra(MoneyTrackWidgetProvider.EXTRA_QUICK_ACTION)
        if (!quickAction.isNullOrEmpty()) {
            intent.removeExtra(MoneyTrackWidgetProvider.EXTRA_QUICK_ACTION)
            if (widgetChannel != null) {
                widgetChannel?.invokeMethod("onQuickAction", quickAction)
            } else {
                pendingQuickAction = quickAction
            }
        }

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
                    if (methodChannel != null) {
                        methodChannel?.invokeMethod("onSharedImage", copiedPath)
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
