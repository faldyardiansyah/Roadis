package com.example.roadis

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val storage = SecureSessionStore(applicationContext)
        MethodChannel(
            messenger,
            "roadis/secure_session",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "read" -> result.success(storage.read())
                    "write" -> {
                        storage.write(requireNotNull(call.arguments as? String))
                        result.success(null)
                    }
                    "delete" -> {
                        storage.delete()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("secure_session_unavailable", "Secure session storage operation failed.", null)
            }
        }
    }
}
