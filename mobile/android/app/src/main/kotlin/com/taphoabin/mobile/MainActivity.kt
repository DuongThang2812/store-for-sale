package com.taphoabin.mobile

import io.flutter.embedding.android.FlutterActivity

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bin/recovery")
            .setMethodCallHandler { call, result ->
                if (call.method != "openRecovery") {
                    result.notImplemented()
                } else {
                    val link = Uri.parse("https://tap-hoa-bin.pages.dev/login?mode=forgot")
                    val opened = runCatching { startActivity(Intent(Intent.ACTION_VIEW, link)) }
                    result.success(opened.isSuccess)
                }
            }
    }
}
