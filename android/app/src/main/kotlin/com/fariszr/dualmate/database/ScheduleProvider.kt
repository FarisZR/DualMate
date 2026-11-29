package com.fariszr.dualmate.database

import android.content.Context
import android.database.Cursor
import com.fariszr.dualmate.model.ScheduleEntry
import com.fariszr.dualmate.widget.zonedDateTimeAt
import com.fariszr.dualmate.widget.startOfDayMillis
import org.threeten.bp.LocalDate

class ScheduleProvider(context: Context) {
    private val database = WidgetDatabase(context)

    fun queryScheduleEntriesForDay(date: LocalDate): List<ScheduleEntry> =
        queryScheduleEntriesBetweenWithStatus(
            date,
            date.plusDays(1)
        ).entries

    fun queryScheduleEntriesBetweenWithStatus(
        start: LocalDate,
        end: LocalDate
    ): WidgetQueryResult<ScheduleEntry> = database.query(
        SCHEDULE_ENTRIES_BETWEEN_SQL,
        start.startOfDayMillis(),
        end.startOfDayMillis(),
        ::readScheduleEntry
    )

    private fun readScheduleEntry(row: Cursor): ScheduleEntry = ScheduleEntry(
        row.getInt(row.getColumnIndexOrThrow("id")),
        row.getString(row.getColumnIndexOrThrow("title")),
        row.getString(row.getColumnIndexOrThrow("details")),
        row.getString(row.getColumnIndexOrThrow("professor")),
        row.getString(row.getColumnIndexOrThrow("room")),
        row.getInt(row.getColumnIndexOrThrow("type")),
        zonedDateTimeAt(row.getLong(row.getColumnIndexOrThrow("start"))),
        zonedDateTimeAt(row.getLong(row.getColumnIndexOrThrow("end")))
    )

    companion object {
        private const val SCHEDULE_ENTRIES_BETWEEN_SQL =
                "SELECT  \n" +
                "ScheduleEntries.id,\n" +
                "ScheduleEntries.start,\n" +
                "ScheduleEntries.end,\n" +
                "ScheduleEntries.title,\n" +
                "ScheduleEntries.details,\n" +
                "ScheduleEntries.professor,\n" +
                "ScheduleEntries.room,\n" +
                "ScheduleEntries.type\n" +
                "FROM \n" +
                "    ScheduleEntries\n" +
                "    LEFT JOIN ScheduleEntryFilters\n" +
                "        ON ScheduleEntries.title = ScheduleEntryFilters.title AND ScheduleEntries.sourceIdentity = ''\n" +
                "    LEFT JOIN TimetableSources ON TimetableSources.id = ScheduleEntries.sourceIdentity\n" +
                "    LEFT JOIN TimetableModuleSelections ON TimetableModuleSelections.sourceIdentity = ScheduleEntries.sourceIdentity AND TimetableModuleSelections.title = ScheduleEntries.title\n" +
                "    WHERE end >= ? AND start <= ?\n" +
                "        AND ScheduleEntryFilters.title IS NULL\n" +
                "        AND (ScheduleEntries.sourceIdentity = '' OR (TimetableSources.id IS NOT NULL AND COALESCE(TimetableModuleSelections.selected, TimetableSources.includeAll) = 1))\n" +
                "ORDER BY ScheduleEntries.start ASC;\n"
    }
}
