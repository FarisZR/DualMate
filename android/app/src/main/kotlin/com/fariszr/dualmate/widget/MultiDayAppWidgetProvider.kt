package com.fariszr.dualmate.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.fariszr.dualmate.MainActivity

abstract class MultiDayAppWidgetProvider : AppWidgetProvider() {
    protected abstract val layoutResId: Int
    protected abstract val listViewId: Int
    protected abstract val openAction: String
    protected abstract val serviceClass: Class<out RemoteViewsService>

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, listViewId)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    private fun updateAppWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int
    ) {
        Log.d(javaClass.simpleName, "Updating widget with id $appWidgetId")

        val views = RemoteViews(context.packageName, layoutResId)
        val openIntent = Intent(context, MainActivity::class.java).apply {
            action = openAction
        }
        val pendingIntent = PendingIntent.getActivity(
            context,
            0,
            openIntent,
            templatePendingIntentFlags()
        )
        val serviceIntent = Intent(context, serviceClass).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }

        views.setRemoteAdapter(listViewId, serviceIntent)
        views.setPendingIntentTemplate(listViewId, pendingIntent)

        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, listViewId)
        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    companion object {
        // Collection widgets fill per-item extras into the template, which requires FLAG_MUTABLE on Android 12+.
        internal fun templatePendingIntentFlags(): Int =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
    }
}
