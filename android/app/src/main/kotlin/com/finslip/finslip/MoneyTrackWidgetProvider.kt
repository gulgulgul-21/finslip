package com.finslip.finslip

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

class MoneyTrackWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        const val PREFS_NAME = "money_track_widget_prefs"

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, MoneyTrackWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            for (id in ids) {
                updateAppWidget(context, manager, id)
            }
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.money_track_widget)

            views.setTextViewText(R.id.widget_title, prefs.getString("title", "สรุปรายรับ-รายจ่าย"))
            views.setTextViewText(R.id.widget_month_pill, prefs.getString("monthLabel", "Money Track"))
            views.setTextViewText(R.id.widget_tx_count, prefs.getString("txCountLabel", "0 รายการ"))
            views.setTextViewText(R.id.widget_net_label, prefs.getString("netLabel", "คงเหลือสุทธิ"))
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
            views.setTextViewText(R.id.widget_recent_title, prefs.getString("recentTitle", "รายการล่าสุด"))

            bindRecentRow(
                views,
                R.id.widget_row_1,
                R.id.widget_recent_1_title,
                R.id.widget_recent_1_amount,
                prefs.getString("recent1Title", "") ?: "",
                prefs.getString("recent1Amount", "") ?: "",
                fallbackEmpty = true
            )
            bindRecentRow(
                views,
                R.id.widget_row_2,
                R.id.widget_recent_2_title,
                R.id.widget_recent_2_amount,
                prefs.getString("recent2Title", "") ?: "",
                prefs.getString("recent2Amount", "") ?: "",
                fallbackEmpty = false
            )
            bindRecentRow(
                views,
                R.id.widget_row_3,
                R.id.widget_recent_3_title,
                R.id.widget_recent_3_amount,
                prefs.getString("recent3Title", "") ?: "",
                prefs.getString("recent3Amount", "") ?: "",
                fallbackEmpty = false
            )

            views.setTextViewText(R.id.widget_budget_left, prefs.getString("budgetLeftLabel", "งบ 0%"))
            views.setTextViewText(R.id.widget_budget_right, prefs.getString("budgetRightLabel", "฿0"))
            views.setProgressBar(
                R.id.widget_budget_progress,
                100,
                prefs.getInt("budgetPercent", 0).coerceIn(0, 100),
                false
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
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
