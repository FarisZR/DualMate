package com.fariszr.dualmate

import android.app.Application
import io.flutter.FlutterInjector

class ExtApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
    }
}
