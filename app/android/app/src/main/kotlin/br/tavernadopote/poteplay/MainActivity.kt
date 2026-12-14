package br.tavernadopote.poteplay

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/auth")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "openUrl") {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)))
                    result.success(null)
                } catch (e: Exception) {
                    result.error("no_browser", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
        // App aberto pelo retorno do login (processo novo).
        intent?.data?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }
}
