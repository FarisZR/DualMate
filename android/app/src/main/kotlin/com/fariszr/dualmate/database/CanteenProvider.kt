package com.fariszr.dualmate.database

import android.content.Context
import android.database.Cursor
import com.fariszr.dualmate.model.CanteenEntry
import com.fariszr.dualmate.widget.zonedDateTimeAt
import com.fariszr.dualmate.widget.startOfDayMillis
import org.threeten.bp.LocalDate

class CanteenProvider(context: Context) {
    private val database = WidgetDatabase(context)

    fun queryMealsForWeek(
        startDate: LocalDate,
        endDate: LocalDate
    ): WidgetQueryResult<CanteenEntry> = database.query(
        CANTEEN_ENTRIES_BETWEEN_SQL,
        startDate.startOfDayMillis(),
        endDate.plusDays(1).startOfDayMillis(),
        ::readMeal
    )

    private fun readMeal(result: Cursor): CanteenEntry {
        val dateMillis = result.getLong(result.getColumnIndexOrThrow("date"))
        val date = zonedDateTimeAt(dateMillis).toLocalDate()
        val types = result.getString(result.getColumnIndexOrThrow("meal_types"))
        val mealTypes = types
            ?.split(",")
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() }
            ?: emptyList()

        return CanteenEntry(
            result.getInt(result.getColumnIndexOrThrow("id")),
            date,
            result.getString(result.getColumnIndexOrThrow("name")),
            result.getString(result.getColumnIndexOrThrow("category")),
            result.getDouble(result.getColumnIndexOrThrow("price")),
            mealTypes
        )
    }

    companion object {
        private const val CANTEEN_ENTRIES_BETWEEN_SQL =
            "SELECT  \n" +
                "canteen_meals.id,\n" +
                "canteen_meals.date,\n" +
                "canteen_meals.name,\n" +
                "canteen_meals.category,\n" +
                "canteen_meals.price,\n" +
                "canteen_meals.meal_types\n" +
                "FROM \n" +
                "    canteen_meals\n" +
                "WHERE date >= ? AND date < ?\n" +
                "ORDER BY date ASC, category ASC, name ASC;\n"
    }
}
