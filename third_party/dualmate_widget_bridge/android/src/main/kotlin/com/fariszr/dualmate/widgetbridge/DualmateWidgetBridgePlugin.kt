package com.fariszr.dualmate.widgetbridge

import android.app.AlarmManager
import android.appwidget.AppWidgetManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class DualmateWidgetBridgePlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var context: Context? = null
    private var channel: MethodChannel? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel?.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = context ?: run {
            result.error("NO_CONTEXT", "Widget bridge is not attached to an engine", null)
            return
        }

        when (call.method) {
            "requestWidgetRefresh" -> {
                refreshAllWidgets(ctx)
                result.success(null)
            }
            "disableWidget" -> {
                setWidgetEnabled(ctx, false)
                refreshAllWidgets(ctx)
                result.success(null)
            }
            "enableWidget" -> {
                setWidgetEnabled(ctx, true)
                refreshAllWidgets(ctx)
                result.success(null)
            }
            "areWidgetsSupported" -> {
                result.success(true)
            }
            "canScheduleExactAlarms" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val alarmManager = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    result.success(alarmManager.canScheduleExactAlarms())
                } else {
                    result.success(true)
                }
            }
            "requestExactAlarmPermission" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val intent = Intent(
                        Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                        Uri.parse("package:${ctx.packageName}"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    try {
                        ctx.startActivity(intent)
                    } catch (exception: ActivityNotFoundException) {
                        Log.w(TAG, "Exact alarm permission screen unavailable", exception)
                    }
                }
                result.success(null)
            }
            else -> {
                result.notImplemented()
            }
        }
    }

    private fun setWidgetEnabled(context: Context, isEnabled: Boolean) {
        val preferences =
            context.getSharedPreferences(
                "${context.packageName}.widget_preferences",
                Context.MODE_PRIVATE,
            )
        preferences.edit().putBoolean("isWidgetEnabled", isEnabled).apply()
    }

    private fun refreshAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (className in WIDGET_CLASS_NAMES) {
            val provider = ComponentName(context.packageName, className)
            val widgetIds = manager.getAppWidgetIds(provider)
            if (widgetIds.isEmpty()) continue
            val update = Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                .setComponent(provider)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, widgetIds)
            context.sendBroadcast(update)
        }
    }

    companion object {
        private const val CHANNEL_NAME = "com.fariszr.dualmate/widget"
        private val WIDGET_CLASS_NAMES = listOf(
            "com.fariszr.dualmate.widget.now.ScheduleNowWidget",
            "com.fariszr.dualmate.widget.canteen.CanteenTodayWidget",
        )
        private const val TAG = "DualmateWidgetBridge"
    }
}
