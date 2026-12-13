package com.fariszr.dualmate.widget.canteen

import android.content.Context
import android.widget.RemoteViews
import com.fariszr.dualmate.R
import com.fariszr.dualmate.database.CanteenProvider
import com.fariszr.dualmate.model.CanteenEntry
import com.fariszr.dualmate.widget.MultiDayViewsFactory
import com.fariszr.dualmate.widget.MultiDayWidgetHelper
import com.fariszr.dualmate.widget.WidgetNavigationExtras
import java.text.NumberFormat
import java.time.Instant
import java.time.LocalDate
import java.util.Currency
import java.util.Locale

class CanteenEntryViewsFactory(
    context: Context
) : MultiDayViewsFactory<CanteenEntry>(
    context = context,
    datePattern = "d MMM",
    dayStartExtraKey = WidgetNavigationExtras.canteenDayStart,
    emptyStateStringRes = R.string.widget_canteen_empty_state,
    unavailableStateStringRes = R.string.widget_canteen_unavailable_state
) {

    private val priceFormatter = NumberFormat.getCurrencyInstance(Locale.GERMANY).apply {
        currency = Currency.getInstance("EUR")
        maximumFractionDigits = 2
        minimumFractionDigits = 2
    }

    override fun buildItemView(item: CanteenEntry, now: Instant): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_canteen_day_item)
        views.setTextViewText(R.id.text_view_meal_title, item.name)
        views.setTextViewText(R.id.text_view_meal_price, priceFormatter.format(item.price))
        views.setTextViewText(R.id.text_view_meal_emoji, mapEmojis(item.mealTypes))
        return views
    }

    override fun buildOverflowView(date: LocalDate, overflowCount: Int): RemoteViews =
        buildMessageView(
            context.getString(R.string.widget_canteen_overflow, overflowCount),
            dayClickIntent(date)
        )

    override fun loadItemsForWeek(
        startDate: LocalDate,
        endDate: LocalDate
    ): MultiDayWidgetHelper.LoadResult<CanteenEntry> {
        val queryResult = CanteenProvider(context).queryMealsForWeek(startDate, endDate)
        val distinctEntries = deduplicateEntries(queryResult.entries)

        return MultiDayWidgetHelper.LoadResult(
            distinctEntries.groupBy { entry -> entry.date },
            queryResult.successful
        )
    }

    override fun prepareVisibleItems(
        items: List<CanteenEntry>
    ): MultiDayWidgetHelper.VisibleItems<CanteenEntry> = partitionVisibleMeals(items)

    private fun mapEmojis(mealTypes: List<String>): String {
        val emojis = mealTypes.mapNotNull { type ->
            when (type) {
                "vegan" -> "🌱"
                "vegetarian" -> "🥬"
                "pork" -> "🐷"
                "beef" -> "🐄"
                "poultry" -> "🍗"
                "fish" -> "🐟"
                "healthy" -> "💪"
                else -> null
            }
        }

        val emojiText = emojis.distinct().joinToString(" ")
        return if (emojiText.isBlank()) "🍽️" else emojiText
    }

    companion object {
        private val MAIN_MEAL_CATEGORY_REGEX = Regex("wahl?essen\\s*(\\d)")

        internal fun deduplicateEntries(entries: List<CanteenEntry>): List<CanteenEntry> =
            entries.distinctBy { entry ->
                listOf(
                    entry.date,
                    entry.category.trim().lowercase(Locale.getDefault()),
                    entry.name.trim().lowercase(Locale.getDefault()),
                    entry.price
                )
            }

        internal fun partitionVisibleMeals(
            items: List<CanteenEntry>
        ): MultiDayWidgetHelper.VisibleItems<CanteenEntry> {
            val mainMeals = items.filter { entry -> isMainMeal(entry) }
            return MultiDayWidgetHelper.VisibleItems(mainMeals, items.size - mainMeals.size)
        }

        internal fun isMainMeal(entry: CanteenEntry): Boolean {
            val normalized = entry.category.trim().lowercase(Locale.ROOT)
            if (normalized == "main" || normalized == "hauptgericht") {
                return true
            }

            val choice = MAIN_MEAL_CATEGORY_REGEX.find(normalized)?.groupValues?.getOrNull(1)
            return choice == "1" || choice == "2"
        }
    }
}
