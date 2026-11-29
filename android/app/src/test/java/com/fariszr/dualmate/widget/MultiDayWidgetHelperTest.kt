package com.fariszr.dualmate.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.threeten.bp.LocalDate
import org.threeten.bp.LocalDateTime
import org.threeten.bp.ZoneOffset

class MultiDayWidgetHelperTest {
    private val metrics = MultiDayWidgetHelper.RowMetrics(
        headerHeightDp = 48,
        rowVerticalPaddingDp = 12,
        dateColumnMinHeightDp = 36,
        itemHeightDp = 20,
        maxItemsPerRow = 4
    )

    @Test
    fun weekDates_returnsFourteenDayWindow() {
        val today = LocalDate.of(2026, 1, 21)

        val dates = MultiDayWidgetHelper.weekDates(today)

        assertEquals(14, dates.size)
        assertEquals(today.plusDays(13), dates.last())
    }

    @Test
    fun filterWeekRows_keepsTodayAndNonEmpty() {
        val today = LocalDate.of(2026, 1, 21)
        val rows = listOf(
            MultiDayWidgetHelper.DayRow(today, emptyList<String>(), true),
            MultiDayWidgetHelper.DayRow(today.plusDays(1), emptyList<String>(), false),
            MultiDayWidgetHelper.DayRow(today.plusDays(2), listOf("item"), false)
        )

        val filtered = MultiDayWidgetHelper.filterWeekRows(rows)

        assertEquals(2, filtered.size)
        assertTrue(filtered.first().isToday)
        assertEquals(today.plusDays(2), filtered.last().date)
    }

    @Test
    fun rowAt_returnsNullForInvalidPositions() {
        val today = LocalDate.of(2026, 1, 21)
        val rows = listOf(
            MultiDayWidgetHelper.DayRow(today, emptyList<String>(), true),
            MultiDayWidgetHelper.DayRow(today.plusDays(1), listOf("item"), false)
        )

        assertEquals(null, MultiDayWidgetHelper.rowAt(rows, -1))
        assertEquals(null, MultiDayWidgetHelper.rowAt(rows, rows.size))
    }

    @Test
    fun stableItemIdAt_returnsDateBasedIdForValidPosition() {
        val today = LocalDate.of(2026, 1, 21)
        val rows = listOf(
            MultiDayWidgetHelper.DayRow(today, emptyList<String>(), true)
        )

        assertEquals(today.toEpochDay(), MultiDayWidgetHelper.stableItemIdAt(rows, 0))
    }

    @Test
    fun stableItemIdAt_returnsNullForStalePositionAfterRowsShrink() {
        val today = LocalDate.of(2026, 1, 21)
        val originalRows = listOf(
            MultiDayWidgetHelper.DayRow(today, emptyList<String>(), true),
            MultiDayWidgetHelper.DayRow(today.plusDays(1), listOf("one"), false),
            MultiDayWidgetHelper.DayRow(today.plusDays(2), listOf("two"), false)
        )
        val refreshedRows = originalRows.take(2)

        assertEquals(null, MultiDayWidgetHelper.stableItemIdAt(refreshedRows, 2))
    }

    @Test
    fun calculateVisibleDayCount_minHeightShowsOne() {
        val today = LocalDate.of(2026, 1, 21)
        val rows = listOf(
            MultiDayWidgetHelper.DayRow(today, listOf("item"), true)
        )

        val count = MultiDayWidgetHelper.calculateVisibleDayCount(40, rows, metrics)

        assertEquals(1, count)
    }

    @Test
    fun calculateRowHeight_increasesWithItems() {
        val singleHeight = MultiDayWidgetHelper.calculateRowHeightDp(1, metrics)
        val multiHeight = MultiDayWidgetHelper.calculateRowHeightDp(3, metrics)

        assertTrue(multiHeight > singleHeight)
    }

    @Test
    fun limitItems_addsOverflow() {
        val items = listOf("one", "two", "three", "four", "five", "six")
        val visible = MultiDayWidgetHelper.limitItems(items, 4)

        assertEquals(3, visible.items.size)
        assertEquals(3, visible.overflowCount)
    }

    @Test
    fun calculateVisibleDayCount_scalesWithHeight() {
        val today = LocalDate.of(2026, 1, 21)
        val rows = listOf(
            MultiDayWidgetHelper.DayRow(today, listOf("item"), true),
            MultiDayWidgetHelper.DayRow(today.plusDays(1), listOf("item"), false)
        )

        val minCount = MultiDayWidgetHelper.calculateVisibleDayCount(40, rows, metrics)
        val maxCount = MultiDayWidgetHelper.calculateVisibleDayCount(400, rows, metrics)

        assertTrue(maxCount >= minCount)
        assertTrue(maxCount >= 2)
    }

    @Test
    fun resolveItemState_respectsPastCurrentFuture() {
        val start = LocalDateTime.of(2026, 1, 21, 9, 0).toInstant(ZoneOffset.UTC)
        val end = LocalDateTime.of(2026, 1, 21, 10, 0).toInstant(ZoneOffset.UTC)

        assertEquals(
            WidgetItemState.FUTURE,
            MultiDayWidgetHelper.resolveItemState(start, end, LocalDateTime.of(2026, 1, 21, 8, 0).toInstant(ZoneOffset.UTC))
        )
        assertEquals(
            WidgetItemState.CURRENT,
            MultiDayWidgetHelper.resolveItemState(start, end, LocalDateTime.of(2026, 1, 21, 9, 30).toInstant(ZoneOffset.UTC))
        )
        assertEquals(
            WidgetItemState.PAST,
            MultiDayWidgetHelper.resolveItemState(start, end, LocalDateTime.of(2026, 1, 21, 10, 30).toInstant(ZoneOffset.UTC))
        )
    }
}
