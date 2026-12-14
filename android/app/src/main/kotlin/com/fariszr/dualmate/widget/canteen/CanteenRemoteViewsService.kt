package com.fariszr.dualmate.widget.canteen

import android.content.Intent
import android.widget.RemoteViewsService

class CanteenRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory =
        CanteenEntryViewsFactory(applicationContext)
}
