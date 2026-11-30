package com.fariszr.dualmate

import android.app.Application
import com.jakewharton.threetenabp.AndroidThreeTen
import io.flutter.FlutterInjector

class ExtApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        AndroidThreeTen.init(this)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
    }
}
