package com.fariszr.dualmate.widget.now

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.Log
import com.fariszr.dualmate.AlarmManagerUtils
import com.fariszr.dualmate.R
import com.fariszr.dualmate.database.ScheduleProvider
import com.fariszr.dualmate.model.ScheduleEntry
import com.fariszr.dualmate.widget.MultiDayAppWidgetProvider
import com.fariszr.dualmate.widget.startOfDayMillis
import java.time.Instant
import java.time.LocalDate
import java.util.concurrent.Executor
import java.util.concurrent.Executors

class ScheduleNowWidget : MultiDayAppWidgetProvider() {
    override val layoutResId = R.layout.widget_schedule_now
    override val listViewId = R.id.schedule_entries_list_view
    override val openAction = "com.fariszr.dualmate.OPEN_SCHEDULE"
    override val serviceClass = NowScheduleEntryRemoteViewsService::class.java

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)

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

        private fun getWidgetUpdateIntent(context: Context): Intent {
            val ids = AppWidgetManager
                .getInstance(context.applicationContext)
                .getAppWidgetIds(ComponentName(context, ScheduleNowWidget::class.java))
            return Intent(context, ScheduleNowWidget::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
        }

        private fun scheduleWidgetUpdate(context: Context, entries: List<ScheduleEntry>) {
            val now = Instant.now()
            val midnight = LocalDate.now().plusDays(1).startOfDayMillis()
            val updateAt = nextWidgetUpdateAt(entries, now, midnight)
            Log.d("ScheduleNowWidget", "Scheduling widget update at ${Instant.ofEpochMilli(updateAt)}")

            AlarmManagerUtils.scheduleIntentAtExactTime(context, getWidgetUpdateIntent(context), updateAt)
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
            AlarmManagerUtils.cancelIntent(context, getWidgetUpdateIntent(context))
        }
    }
}
