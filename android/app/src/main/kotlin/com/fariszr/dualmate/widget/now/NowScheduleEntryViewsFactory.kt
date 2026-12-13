package com.fariszr.dualmate.widget.now

import android.content.Context
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import com.fariszr.dualmate.R
import com.fariszr.dualmate.database.ScheduleProvider
import com.fariszr.dualmate.model.ScheduleEntry
import com.fariszr.dualmate.widget.MultiDayViewsFactory
import com.fariszr.dualmate.widget.MultiDayWidgetHelper
import com.fariszr.dualmate.widget.WidgetItemState
import com.fariszr.dualmate.widget.WidgetNavigationExtras
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

class NowScheduleEntryViewsFactory(
    context: Context
) : MultiDayViewsFactory<ScheduleWidgetItem>(
    context = context,
    datePattern = "d",
    dayStartExtraKey = WidgetNavigationExtras.scheduleDayStart,
    emptyStateStringRes = R.string.widget_schedule_empty_state,
    unavailableStateStringRes = R.string.widget_schedule_unavailable_state
) {

    private val timeFormatter = DateTimeFormatter.ofPattern("HH:mm", Locale.getDefault())

    override fun buildItemView(item: ScheduleWidgetItem, now: Instant): RemoteViews {
        val isMarker = ScheduleWidgetMarkerHelper.isMarkerEntry(item.entry)
        val state = MultiDayWidgetHelper.resolveItemState(
            item.entry.startTime.toInstant(),
            item.entry.endTime.toInstant(),
            now
        )
        val layoutId = if (isMarker) markerLayoutId(item) else R.layout.widget_schedule_day_item
        val views = RemoteViews(context.packageName, layoutId)
        val textColor = resolveTextColor(state)
        val accent = if (isMarker) markerAccentDrawable(item.entry) else resolveAccent(state)

        views.setTextViewText(R.id.text_view_item_title, item.entry.title)
        views.setTextColor(R.id.text_view_item_title, textColor)
        views.setInt(R.id.layout_schedule_item, "setBackgroundResource", resolveBackground(state))
        views.setInt(R.id.view_item_accent, "setBackgroundResource", accent)

        if (!isMarker) {
            val timeRange =
                "${item.entry.start.format(timeFormatter)} - ${item.entry.end.format(timeFormatter)}"
            val subtitle =
                if (item.entry.room.isBlank()) timeRange else "$timeRange • ${item.entry.room}"
            views.setTextViewText(R.id.text_view_item_subtitle, subtitle)
            views.setTextColor(R.id.text_view_item_subtitle, textColor)
        }

        return views
    }

    private fun resolveTextColor(state: WidgetItemState): Int = when (state) {
        WidgetItemState.PAST -> ContextCompat.getColor(context, R.color.widget_schedule_item_text_past)
        WidgetItemState.CURRENT -> ContextCompat.getColor(context, R.color.widget_schedule_item_text_current)
        WidgetItemState.FUTURE -> ContextCompat.getColor(context, R.color.widget_schedule_entry_text_color)
    }

    private fun resolveAccent(state: WidgetItemState): Int = when (state) {
        WidgetItemState.PAST -> R.drawable.widget_schedule_item_accent_past
        WidgetItemState.CURRENT -> R.drawable.widget_schedule_item_accent_current
        WidgetItemState.FUTURE -> R.drawable.widget_schedule_item_accent_future
    }

    private fun resolveBackground(state: WidgetItemState): Int = when (state) {
        WidgetItemState.CURRENT -> R.drawable.widget_schedule_item_current_background
        else -> R.drawable.widget_schedule_item_past_background
    }

    override fun loadItemsForWeek(
        startDate: LocalDate,
        endDate: LocalDate
    ): MultiDayWidgetHelper.LoadResult<ScheduleWidgetItem> {
        val queryResult = ScheduleProvider(context).queryScheduleEntriesBetweenWithStatus(
            startDate,
            endDate.plusDays(1)
        )

        return MultiDayWidgetHelper.LoadResult(
            queryResult.entries
                .groupBy { entry -> entry.start.toLocalDate() }
                .mapValues { (_, entries) -> prepareDayItems(entries) },
            queryResult.successful
        )
    }

    companion object {
        internal fun prepareDayItems(entries: List<ScheduleEntry>): List<ScheduleWidgetItem> {
            val orderedEntries = ScheduleWidgetMarkerHelper.orderEntriesForDisplay(entries)
            val usesFullHeightMarkerLayout =
                orderedEntries.size == 1 && ScheduleWidgetMarkerHelper.isMarkerOnlyDay(orderedEntries)

            return orderedEntries.map { entry ->
                ScheduleWidgetItem(entry, usesFullHeightMarkerLayout)
            }
        }

        internal fun markerLayoutId(item: ScheduleWidgetItem): Int =
            if (item.usesFullHeightMarkerLayout) {
                R.layout.widget_schedule_day_marker_full_item
            } else {
                R.layout.widget_schedule_day_marker_item
            }

        internal fun markerAccentDrawable(entry: ScheduleEntry): Int = when (entry.type) {
            ScheduleEntry.PUBLIC_HOLIDAY_TYPE -> R.drawable.widget_schedule_item_accent_marker_holiday
            ScheduleEntry.EXAM_TYPE -> R.drawable.widget_schedule_item_accent_marker_exam
            ScheduleEntry.SPECIAL_EVENT_TYPE -> R.drawable.widget_schedule_item_accent_marker_special_event
            else -> R.drawable.widget_schedule_item_accent_marker_unknown
        }
    }
}
