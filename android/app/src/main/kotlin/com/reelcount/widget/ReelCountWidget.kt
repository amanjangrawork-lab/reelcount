package com.reelcount.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import android.widget.RemoteViews
import com.reelcount.MainActivity
import com.reelcount.R
import com.reelcount.data.CountRepository
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Home screen widget with today's count.
 *
 * The widget shows a number only, so it never needs the accessibility service
 * to be open: it is refreshed after every counted reel, when the launcher asks
 * for it, and when the app starts (which also covers the new day at midnight).
 * Tapping it opens the app.
 */
class ReelCountWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        // Painting needs a database read, which must not block the receiver.
        val pending = goAsync()
        // A short-lived scope per call: no long-lived job is kept alive.
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try {
                val total = CountRepository.get(context).todayTotal()
                paint(context, total)
            } catch (error: Exception) {
                Log.w(TAG, "Could not refresh widget", error)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private const val TAG = "ReelCountWidget"

        /** Reads today's total in the background and repaints every widget. */
        fun refresh(context: Context) {
            val appContext = context.applicationContext
            CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
                try {
                    paint(appContext, CountRepository.get(appContext).todayTotal())
                } catch (error: Exception) {
                    Log.w(TAG, "Could not refresh widget", error)
                }
            }
        }

        /** Repaints with a total that the caller already knows. */
        fun update(
            context: Context,
            total: Int,
        ) {
            paint(context.applicationContext, total)
        }

        private fun paint(
            context: Context,
            total: Int,
        ) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, ReelCountWidget::class.java))
            if (ids.isEmpty()) {
                return
            }

            val views =
                RemoteViews(context.packageName, R.layout.widget_reelcount).apply {
                    setTextViewText(R.id.widget_count, total.toString())
                    setTextViewText(
                        R.id.widget_label,
                        context.getString(R.string.widget_count_label),
                    )
                    setOnClickPendingIntent(R.id.widget_root, openAppIntent(context))
                }
            manager.updateAppWidget(ids, views)
        }

        private fun openAppIntent(context: Context): PendingIntent {
            val intent =
                Intent(context, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            return PendingIntent.getActivity(
                context,
                REQUEST_OPEN,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private const val REQUEST_OPEN = 20
    }
}
