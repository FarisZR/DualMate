package com.fariszr.dualmate.widget

import android.content.Context
import android.content.Intent
import android.widget.AdapterView
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.fariszr.dualmate.R
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

abstract class MultiDayViewsFactory<T>(
    protected val context: Context,
    datePattern: String,
    private val dayStartExtraKey: String,
    private val emptyStateStringRes: Int,
    private val unavailableStateStringRes: Int
) : RemoteViewsService.RemoteViewsFactory {

    private val dayFormatter = DateTimeFormatter.ofPattern("EEE", Locale.getDefault())
    private val dateFormatter = DateTimeFormatter.ofPattern(datePattern, Locale.getDefault())

    private var visibleRows: List<MultiDayWidgetHelper.DayRow<T>> = emptyList()
    private var dataUnavailable = false

    override fun onCreate() {
        reloadRows()
    }

    override fun onDataSetChanged() {
        reloadRows()
    }

    override fun onDestroy() {
    }

    override fun getCount(): Int = visibleRows.size

    override fun getViewAt(position: Int): RemoteViews? {
        val row = MultiDayWidgetHelper.rowAt(visibleRows, position) ?: return null
        val views = RemoteViews(context.packageName, R.layout.widget_day_row)
        bindDayHeader(views, row.date)

        views.removeAllViews(R.id.day_items_container)

        val visibleItems = prepareVisibleItems(row.items)
        if (visibleItems.items.isEmpty() && visibleItems.overflowCount == 0) {
            views.addView(R.id.day_items_container, buildEmptyView())
            return views
        }

        val now = Instant.now()
        visibleItems.items.forEach { item ->
            views.addView(R.id.day_items_container, buildItemView(item, now))
        }

        if (visibleItems.overflowCount > 0) {
            buildOverflowView(row.date, visibleItems.overflowCount)?.let { overflowView ->
                views.addView(R.id.day_items_container, overflowView)
            }
        }

        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long =
        MultiDayWidgetHelper.stableItemIdAt(visibleRows, position) ?: AdapterView.INVALID_ROW_ID

    override fun hasStableIds(): Boolean = true

    protected abstract fun buildItemView(item: T, now: Instant): RemoteViews
    protected abstract fun loadItemsForWeek(
        startDate: LocalDate,
        endDate: LocalDate
    ): MultiDayWidgetHelper.LoadResult<T>

    protected open fun prepareVisibleItems(items: List<T>): MultiDayWidgetHelper.VisibleItems<T> =
        MultiDayWidgetHelper.VisibleItems(items, 0)

    protected open fun buildOverflowView(date: LocalDate, overflowCount: Int): RemoteViews? = null

    protected fun dayClickIntent(date: LocalDate): Intent =
        Intent().putExtra(dayStartExtraKey, date.startOfDayMillis())

    protected fun buildMessageView(text: String, fillInIntent: Intent? = null): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_day_message_item)
        views.setTextViewText(R.id.day_message_text, text)
        if (fillInIntent != null) {
            views.setOnClickFillInIntent(R.id.day_message_text, fillInIntent)
        }
        return views
    }

    private fun bindDayHeader(views: RemoteViews, date: LocalDate) {
        views.setTextViewText(R.id.day_label, dayFormatter.format(date))
        views.setTextViewText(R.id.date_label, dateFormatter.format(date))
        val dayIntent = dayClickIntent(date)
        views.setOnClickFillInIntent(R.id.day_header_container, dayIntent)
        views.setOnClickFillInIntent(R.id.day_items_container, dayIntent)
    }

    private fun buildEmptyView(): RemoteViews {
        val message = if (dataUnavailable) unavailableStateStringRes else emptyStateStringRes
        return buildMessageView(context.getString(message))
    }

    private fun reloadRows() {
        val today = LocalDate.now()
        val weekDates = MultiDayWidgetHelper.weekDates(today)
        val loadResult = loadItemsForWeek(today, weekDates.last())

        if (!loadResult.successful) {
            if (visibleRows.isNotEmpty()) {
                return
            }

            dataUnavailable = true
            visibleRows = listOf(MultiDayWidgetHelper.DayRow(today, emptyList(), true))
            return
        }

        dataUnavailable = false

        val allRows = weekDates.map { date ->
            MultiDayWidgetHelper.DayRow(
                date,
                loadResult.itemsByDate[date].orEmpty(),
                date == today
            )
        }

        visibleRows = MultiDayWidgetHelper.filterWeekRows(allRows).ifEmpty { allRows.take(1) }
    }
}
