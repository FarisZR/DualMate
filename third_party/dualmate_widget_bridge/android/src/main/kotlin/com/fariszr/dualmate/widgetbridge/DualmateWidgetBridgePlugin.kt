package com.fariszr.dualmate.widgetbridge

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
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
            else -> {
                result.notImplemented()
            }
        }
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
    }
}
