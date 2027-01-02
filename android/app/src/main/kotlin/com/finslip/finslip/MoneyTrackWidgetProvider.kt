package com.finslip.finslip

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews

/**
 * Primary (Medium 4x2 default) responsive Bento Pastel Home Screen Widget.
 * Automatically adapts layout across 4 size tiers (4x1 Compact, 2x2 Small, 4x2 Medium, 4x3+ Large)
 * both via Android 12+ responsive RemoteViews mapping and onAppWidgetOptionsChanged fallback.
 */
open class MoneyTrackWidgetProvider : AppWidgetProvider() {

    protected open val defaultSizeTier: WidgetSizeTier
        get() = WidgetSizeTier.MEDIUM

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId, defaultSizeTier)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId, defaultSizeTier, newOptions)
    }

    enum class WidgetSizeTier {
        COMPACT, // 4x1 horizontal strip
        SMALL,   // 2x2 square Hero Mint card
        MEDIUM,  // 4x2 classic 2-column Bento
        LARGE,   // 4x3 full Bento dashboard (Mint + Lavender + Peach + Recent 2)
        XLARGE   // 4x4+ full Bento dashboard (Mint + Lavender + Peach + Recent 5)
    }

    companion object {
        const val PREFS_NAME = "money_track_widget_prefs"
        const val EXTRA_QUICK_ACTION = "quick_action"
        const val ACTION_ADD_TRANSACTION = "add_transaction"

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            refreshProvider(context, manager, MoneyTrackWidgetProvider::class.java, WidgetSizeTier.MEDIUM)
            refreshProvider(context, manager, MoneyTrackSmallWidgetProvider::class.java, WidgetSizeTier.SMALL)
            refreshProvider(context, manager, MoneyTrackLargeWidgetProvider::class.java, WidgetSizeTier.LARGE)
        }

        private fun refreshProvider(
            context: Context,
            manager: AppWidgetManager,
            cls: Class<out MoneyTrackWidgetProvider>,
            defaultTier: WidgetSizeTier
        ) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            for (id in ids) {
                updateAppWidget(context, manager, id, defaultTier)
            }
        }

        fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            defaultTier: WidgetSizeTier,
            explicitOptions: Bundle? = null
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

            // Android 12+ (API 31+): supply all 5 responsive size layouts simultaneously so
            // launchers snap smoothly across 2x2, 4x1, 4x2, 4x3, and 4x4 without clipping!
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val viewMapping = mapOf(
                    SizeF(110f, 110f) to buildViews(context, prefs, WidgetSizeTier.SMALL),
                    SizeF(220f, 50f) to buildViews(context, prefs, WidgetSizeTier.COMPACT),
                    SizeF(220f, 120f) to buildViews(context, prefs, WidgetSizeTier.MEDIUM),
                    SizeF(220f, 210f) to buildViews(context, prefs, WidgetSizeTier.LARGE),
                    SizeF(220f, 295f) to buildViews(context, prefs, WidgetSizeTier.XLARGE),
                )
                appWidgetManager.updateAppWidget(appWidgetId, RemoteViews(viewMapping))
                return
            }

            // Pre-Android 12 fallback: pick exact layout from widget dimensions
            val options = explicitOptions ?: appWidgetManager.getAppWidgetOptions(appWidgetId)
            val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
            val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            val tier = resolveTier(minWidth, minHeight, defaultTier)
            val views = buildViews(context, prefs, tier)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun resolveTier(
            minWidthDp: Int,
            minHeightDp: Int,
            fallback: WidgetSizeTier
        ): WidgetSizeTier {
            if (minWidthDp <= 0 || minHeightDp <= 0) return fallback
            if (minWidthDp < 210) return WidgetSizeTier.SMALL
            if (minHeightDp < 105) return WidgetSizeTier.COMPACT
            if (minHeightDp >= 295) return WidgetSizeTier.XLARGE
            if (minHeightDp >= 210) return WidgetSizeTier.LARGE
            return WidgetSizeTier.MEDIUM
        }

        private fun buildViews(
            context: Context,
            prefs: SharedPreferences,
            tier: WidgetSizeTier
        ): RemoteViews {
            val layoutRes = when (tier) {
                WidgetSizeTier.COMPACT -> R.layout.money_track_widget_compact
                WidgetSizeTier.SMALL -> R.layout.money_track_widget_small
                WidgetSizeTier.MEDIUM -> R.layout.money_track_widget
                WidgetSizeTier.LARGE, WidgetSizeTier.XLARGE -> R.layout.money_track_widget_large
            }

            val views = RemoteViews(context.packageName, layoutRes)

            // Common Balance & Income/Expense fields (present in all sizes)
            views.setTextViewText(R.id.widget_net_label, prefs.getString("netLabel", "คงเหลือรอบนี้"))
            views.setTextViewText(R.id.widget_net_amount, prefs.getString("netAmount", "฿0"))
            val isPositive = prefs.getBoolean("isNetPositive", true)
            views.setTextColor(
                R.id.widget_net_amount,
                context.getColor(
                    if (isPositive) R.color.widget_mint_ink else R.color.widget_expense_text
                )
            )
            views.setTextViewText(R.id.widget_income_pill, prefs.getString("incomeText", "รับ +฿0"))
            views.setTextViewText(R.id.widget_expense_pill, prefs.getString("expenseText", "จ่าย -฿0"))

            val progressPct = prefs.getInt("budgetPercent", 0).coerceIn(0, 100)
            val isOverBudget = prefs.getBoolean("isOverBudget", false)
            views.setProgressBar(R.id.widget_budget_progress, 100, progressPct, false)
            views.setProgressBar(R.id.widget_budget_progress_over, 100, 100, false)
            views.setViewVisibility(
                R.id.widget_budget_progress,
                if (isOverBudget) View.GONE else View.VISIBLE
            )
            views.setViewVisibility(
                R.id.widget_budget_progress_over,
                if (isOverBudget) View.VISIBLE else View.GONE
            )

            // Month pill & budget status text (Small, Medium, Large, XLarge)
            if (tier != WidgetSizeTier.COMPACT) {
                views.setTextViewText(R.id.widget_month_pill, prefs.getString("monthLabel", "Money Track"))
                views.setTextViewText(R.id.widget_budget_left, prefs.getString("budgetLeftLabel", "งบ 0%"))
                val normalBudgetColor = if (tier == WidgetSizeTier.SMALL) {
                    R.color.widget_mint_sub
                } else {
                    R.color.widget_text_secondary
                }
                views.setTextColor(
                    R.id.widget_budget_left,
                    context.getColor(if (isOverBudget) R.color.widget_expense_text else normalBudgetColor)
                )
            }

            // Header & Recent rows (Medium, Large, XLarge)
            val isLargeFamily = tier == WidgetSizeTier.LARGE || tier == WidgetSizeTier.XLARGE
            if (tier == WidgetSizeTier.MEDIUM || isLargeFamily) {
                views.setTextViewText(R.id.widget_title, prefs.getString("title", "สรุปรายรับ-รายจ่าย"))
                views.setTextViewText(R.id.widget_tx_count, prefs.getString("txCountLabel", "0 รายการ"))
                views.setTextViewText(R.id.widget_recent_title, prefs.getString("recentTitle", "รายการล่าสุด"))
                views.setTextViewText(R.id.widget_budget_right, prefs.getString("budgetRightLabel", "฿0"))

                bindRecentRow(
                    views, R.id.widget_row_1, R.id.widget_recent_1_title, R.id.widget_recent_1_amount,
                    prefs.getString("recent1Title", "") ?: "",
                    prefs.getString("recent1Amount", "") ?: "",
                    fallbackEmpty = true
                )
                bindRecentRow(
                    views, R.id.widget_row_2, R.id.widget_recent_2_title, R.id.widget_recent_2_amount,
                    prefs.getString("recent2Title", "") ?: "",
                    prefs.getString("recent2Amount", "") ?: "",
                    fallbackEmpty = false
                )

                // Row 3: shown in Medium (4x2) and XLarge (4x4), hidden in compact 4x3 Large to prevent clipping
                if (tier == WidgetSizeTier.MEDIUM || tier == WidgetSizeTier.XLARGE) {
                    bindRecentRow(
                        views, R.id.widget_row_3, R.id.widget_recent_3_title, R.id.widget_recent_3_amount,
                        prefs.getString("recent3Title", "") ?: "",
                        prefs.getString("recent3Amount", "") ?: "",
                        fallbackEmpty = false
                    )
                } else {
                    views.setViewVisibility(R.id.widget_row_3, View.GONE)
                }
            }

            // Large & XLarge Dashboard extras: Lavender Investment/FX, Peach Bill To-Do & Rows 4-5
            if (isLargeFamily) {
                views.setTextViewText(R.id.widget_invest_label, prefs.getString("investLabel", "พอร์ตลงทุน"))
                views.setTextViewText(R.id.widget_invest_amount, prefs.getString("investAmount", "฿0"))
                val fxLabel = prefs.getString("investFxLabel", "") ?: ""
                if (fxLabel.isNotEmpty()) {
                    views.setViewVisibility(R.id.widget_invest_fx, View.VISIBLE)
                    views.setTextViewText(R.id.widget_invest_fx, fxLabel)
                } else {
                    views.setViewVisibility(R.id.widget_invest_fx, View.GONE)
                }

                views.setTextViewText(R.id.widget_todo_label, prefs.getString("todoLabel", "To-Do"))
                views.setTextViewText(R.id.widget_todo_status, prefs.getString("todoStatus", "0/0"))
                views.setTextViewText(R.id.widget_todo_remaining, prefs.getString("todoRemaining", "คงเหลือ ฿0"))

                if (tier == WidgetSizeTier.XLARGE) {
                    bindRecentRow(
                        views, R.id.widget_row_4, R.id.widget_recent_4_title, R.id.widget_recent_4_amount,
                        prefs.getString("recent4Title", "") ?: "",
                        prefs.getString("recent4Amount", "") ?: "",
                        fallbackEmpty = false
                    )
                    bindRecentRow(
                        views, R.id.widget_row_5, R.id.widget_recent_5_title, R.id.widget_recent_5_amount,
                        prefs.getString("recent5Title", "") ?: "",
                        prefs.getString("recent5Amount", "") ?: "",
                        fallbackEmpty = false
                    )
                } else {
                    views.setViewVisibility(R.id.widget_row_4, View.GONE)
                    views.setViewVisibility(R.id.widget_row_5, View.GONE)
                }
            }

            // Root tap -> Open Money Track
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val openPendingIntent = PendingIntent.getActivity(
                context,
                100,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPendingIntent)

            // Quick '+' button tap -> Open Add Transaction directly
            val addIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_QUICK_ACTION, ACTION_ADD_TRANSACTION)
            }
            val addPendingIntent = PendingIntent.getActivity(
                context,
                101,
                addIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_add_btn, addPendingIntent)

            return views
        }

        private fun bindRecentRow(
            views: RemoteViews,
            rowId: Int,
            titleId: Int,
            amountId: Int,
            title: String,
            amount: String,
            fallbackEmpty: Boolean
        ) {
            if (title.isEmpty() && amount.isEmpty()) {
                if (fallbackEmpty) {
                    views.setViewVisibility(rowId, View.VISIBLE)
                    views.setTextViewText(titleId, "—")
                    views.setTextViewText(amountId, "")
                } else {
                    views.setViewVisibility(rowId, View.GONE)
                }
            } else {
                views.setViewVisibility(rowId, View.VISIBLE)
                views.setTextViewText(titleId, title)
                views.setTextViewText(amountId, amount)
            }
        }
    }
}

/** Dedicated 2x2 Small Widget Picker entry (also freely resizable). */
class MoneyTrackSmallWidgetProvider : MoneyTrackWidgetProvider() {
    override val defaultSizeTier: WidgetSizeTier
        get() = WidgetSizeTier.SMALL
}

/** Dedicated 4x3 Large Dashboard Widget Picker entry (also freely resizable). */
class MoneyTrackLargeWidgetProvider : MoneyTrackWidgetProvider() {
    override val defaultSizeTier: WidgetSizeTier
        get() = WidgetSizeTier.LARGE
}
