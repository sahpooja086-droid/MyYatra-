package com.example.myyatra

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "myyatra/entry-source")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uri = Uri.parse(call.arguments as? String ?: "")
                val host = uri.host.orEmpty()
                val official = listOf("gov.np", "ntnc.org.np").any {
                    host == it || host.endsWith(".$it")
                }
                if (uri.scheme != "https" || !official || uri.authority != host) {
                    result.error("invalid", "Invalid entry source", null)
                    return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                    result.success(null)
                } catch (_: ActivityNotFoundException) {
                    result.error("unavailable", "Browser unavailable", null)
                }
            }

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
