package com.fariszr.dualmate.widget.canteen

import com.fariszr.dualmate.R
import com.fariszr.dualmate.widget.MultiDayAppWidgetProvider

class CanteenTodayWidget : MultiDayAppWidgetProvider() {
    override val layoutResId = R.layout.widget_canteen_today
    override val listViewId = R.id.canteen_entries_list_view
    override val openAction = "com.fariszr.dualmate.OPEN_CANTEEN"
    override val serviceClass = CanteenRemoteViewsService::class.java
}
