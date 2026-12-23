package com.example.myyatra

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val preferences = getSharedPreferences("appearance", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "myyatra/appearance")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "read" -> result.success(preferences.getBoolean("dark", false))
                    "write" -> {
                        preferences.edit().putBoolean("dark", call.arguments == true).apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
