package com.fariszr.dualmate.widget.now

import com.fariszr.dualmate.model.ScheduleEntry
import org.junit.Assert.assertEquals
import org.junit.Test
import org.threeten.bp.Instant
import org.threeten.bp.LocalDateTime
import org.threeten.bp.ZoneOffset

class ScheduleNowWidgetTest {
    @Test
    fun nextUpdateUsesTheSecondOccurrenceOfTheRepeatedHour() {
        val start = LocalDateTime.of(2026, 10, 25, 2, 20)
        val earlier = start.atZone(ZoneOffset.ofHours(2))
        val later = start.atZone(ZoneOffset.ofHours(1))
        val entries = listOf(earlier, later).mapIndexed { id, time ->
            ScheduleEntry(id, "Class", "", "", "", ScheduleEntry.CLASS_TYPE, time, time.plusMinutes(20))
        }
        val now = Instant.parse("2026-10-25T01:10:00Z")
        val midnight = Instant.parse("2026-10-25T23:00:00Z").toEpochMilli()

        val alarm = ScheduleNowWidget.nextWidgetUpdateAt(entries, now, midnight)

        assertEquals(Instant.parse("2026-10-25T01:20:00Z").toEpochMilli(), alarm)
    }
}
