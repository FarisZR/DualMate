package com.fariszr.dualmate.widget.now

import android.content.Intent
import android.widget.RemoteViewsService

class NowScheduleEntryRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent?): RemoteViewsFactory =
        NowScheduleEntryViewsFactory(applicationContext)
}
