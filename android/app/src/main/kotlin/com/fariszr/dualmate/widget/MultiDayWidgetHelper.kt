package com.fariszr.dualmate.widget

import java.time.Instant
import java.time.LocalDate

object MultiDayWidgetHelper {
    data class DayRow<T>(
        val date: LocalDate,
        val items: List<T>,
        val isToday: Boolean
    )

    data class VisibleItems<T>(
        val items: List<T>,
        val overflowCount: Int
    )

    data class LoadResult<T>(
        val itemsByDate: Map<LocalDate, List<T>>,
        val successful: Boolean
    )

    fun weekDates(today: LocalDate): List<LocalDate> =
        (0 until WEEK_WINDOW_DAYS).map { offset -> today.plusDays(offset.toLong()) }

    fun <T> filterWeekRows(rows: List<DayRow<T>>): List<DayRow<T>> =
        rows.filter { row -> row.isToday || row.items.isNotEmpty() }

    fun <T> rowAt(rows: List<DayRow<T>>, position: Int): DayRow<T>? =
        rows.getOrNull(position)

    fun <T> stableItemIdAt(rows: List<DayRow<T>>, position: Int): Long? =
        rowAt(rows, position)?.date?.toEpochDay()

    fun resolveItemState(
        start: Instant,
        end: Instant,
        now: Instant
    ): WidgetItemState = when {
        now.isAfter(end) -> WidgetItemState.PAST
        now.isAfter(start) -> WidgetItemState.CURRENT
        else -> WidgetItemState.FUTURE
    }

    private const val WEEK_WINDOW_DAYS = 14
}
