package com.fariszr.dualmate.widget.now

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import com.fariszr.dualmate.AlarmManagerUtils
import com.fariszr.dualmate.MainActivity
import com.fariszr.dualmate.R
import com.fariszr.dualmate.database.ScheduleProvider
import com.fariszr.dualmate.model.ScheduleEntry
import com.fariszr.dualmate.widget.WidgetHelper
import org.threeten.bp.LocalDate
import org.threeten.bp.Instant
import com.fariszr.dualmate.widget.startOfDayMillis
import java.util.concurrent.Executor
import java.util.concurrent.Executors

class ScheduleNowWidget : AppWidgetProvider() {
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.schedule_entries_list_view)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }

        val appContext = context.applicationContext
        val pendingResult = goAsync()
        runAsyncUpdate(
            executor = backgroundExecutor,
            work = {
                val entriesForDay = ScheduleProvider(appContext).queryScheduleEntriesForDay(LocalDate.now())
                scheduleWidgetUpdate(appContext, entriesForDay)
            },
            onFinished = { pendingResult?.finish() }
        )
    }

    override fun onDisabled(context: Context) {
        cancelWidgetUpdate(context)
    }

    private fun updateAppWidget(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int) {
        Log.d("ScheduleNowWidget", "Updating widget with id $appWidgetId")

        val views = RemoteViews(context.packageName, R.layout.widget_schedule_now)


        if (WidgetHelper(context).isWidgetEnabled()) {
            views.setViewVisibility(R.id.layout_purchase, View.INVISIBLE)
            views.setViewVisibility(R.id.schedule_entries_list_view, View.VISIBLE)
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).apply {
                    action = "com.fariszr.dualmate.OPEN_SCHEDULE"
                },
                pendingIntentFlags()
            )
            updateScheduleEntryList(context, views, appWidgetManager, appWidgetId, pendingIntent)
            views.setViewVisibility(R.id.layout_empty_state, View.INVISIBLE)
        } else {
            views.setViewVisibility(R.id.layout_empty_state, View.INVISIBLE)
            views.setViewVisibility(R.id.schedule_entries_list_view, View.INVISIBLE)
            views.setViewVisibility(R.id.layout_purchase, View.VISIBLE)
        }

        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    private fun updateScheduleEntryList(
        context: Context,
        views: RemoteViews,
        appWidgetManager: AppWidgetManager,
        id: Int,
        pendingIntent: PendingIntent
    ) {
        val intent = Intent(context, NowScheduleEntryRemoteViewsService::class.java).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }
        views.setRemoteAdapter(R.id.schedule_entries_list_view, intent)
        views.setPendingIntentTemplate(R.id.schedule_entries_list_view, pendingIntent)

        appWidgetManager.notifyAppWidgetViewDataChanged(id, R.id.schedule_entries_list_view)
    }


    companion object {
        private val backgroundExecutor: Executor = Executors.newSingleThreadExecutor { runnable ->
            Thread(runnable, "dualmate-schedule-widget").apply { isDaemon = true }
        }

        internal fun runAsyncUpdate(
            executor: Executor,
            work: () -> Unit,
            onFinished: () -> Unit,
            onError: (Exception) -> Unit = { error ->
                Log.w("ScheduleNowWidget", "Async widget alarm scheduling failed", error)
            }
        ) {
            try {
                executor.execute {
                    try {
                        work()
                    } catch (error: Exception) {
                        onError(error)
                    } finally {
                        onFinished()
                    }
                }
            } catch (error: RuntimeException) {
                onFinished()
                throw error
            }
        }

        private fun pendingIntentFlags(): Int {
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                flags = flags or PendingIntent.FLAG_MUTABLE
            }
            return flags
        }
        private fun getWidgetUpdateIntent(context: Context): Intent {
            val intent = Intent(context, ScheduleNowWidget::class.java)

            intent.action = AppWidgetManager.ACTION_APPWIDGET_UPDATE

            val ids: IntArray = AppWidgetManager
                    .getInstance(context.applicationContext)
                    .getAppWidgetIds(ComponentName(context, ScheduleNowWidget::class.java))

            intent.putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)

            return intent
        }

        private fun scheduleWidgetUpdate(context: Context, entries: List<ScheduleEntry>) {
            val now = Instant.now()
            val midnight = LocalDate.now().plusDays(1).startOfDayMillis()
            val updateAt = nextWidgetUpdateAt(entries, now, midnight)
            Log.d("ScheduleNowWidget", "Scheduling widget update at ${Instant.ofEpochMilli(updateAt)}")

            val intent = getWidgetUpdateIntent(context)
            AlarmManagerUtils.scheduleIntentAtExactTime(context, intent, updateAt)
        }

        internal fun nextWidgetUpdateAt(
            entries: List<ScheduleEntry>,
            now: Instant,
            midnight: Long
        ): Long = entries.asSequence()
            .flatMap { sequenceOf(it.startTime.toInstant(), it.endTime.toInstant()) }
            .filter { it.isAfter(now) }
            .map { it.toEpochMilli() }
            .minOrNull()
            ?.coerceAtMost(midnight) ?: midnight

        private fun cancelWidgetUpdate(context: Context) {
            val intent = getWidgetUpdateIntent(context)
            AlarmManagerUtils.cancelIntent(context, intent)
        }
    }
}
