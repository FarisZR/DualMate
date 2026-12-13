package com.fariszr.dualmate

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

object AlarmManagerUtils {
    private const val BROADCAST_FLAGS =
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    fun scheduleIntentAtExactTime(context: Context, intent: Intent, updateAtMillis: Long) {
        val pendingIntent = broadcastPendingIntent(context, intent)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        alarmManager.cancel(pendingIntent)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            !alarmManager.canScheduleExactAlarms()
        ) {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                updateAtMillis,
                pendingIntent
            )
        } else {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                updateAtMillis,
                pendingIntent
            )
        }
    }

    fun cancelIntent(context: Context, intent: Intent) {
        val pendingIntent = broadcastPendingIntent(context, intent)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(pendingIntent)
    }

    private fun broadcastPendingIntent(context: Context, intent: Intent): PendingIntent =
        PendingIntent.getBroadcast(context, 0, intent, BROADCAST_FLAGS)
}
