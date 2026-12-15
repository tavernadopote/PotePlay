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
        // Ponte pra TV aberta: o Android não deixa app de terceiro usar
        // o sintonizador embutido, então abrimos o app de TV do sistema.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "poteplay/tv")
            .setMethodCallHandler { call, result ->
                if (call.method == "openTvApp") {
                    result.success(openSystemTvApp())
                } else {
                    result.notImplemented()
                }
            }
        // App aberto pelo retorno do login (processo novo).
        intent?.data?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }

    private fun openSystemTvApp(): Boolean {
        // Pacotes conhecidos de TV ao vivo (Google TV, TCL, Sony, Philips...).
        val packages = listOf(
            "com.google.android.tv",
            "com.tcl.tv",
            "com.tcl.ui_mediaCenter",
            "com.sony.dtv.tvx",
            "org.droidtv.playtv",
            "com.mediatek.wwtv.tvcenter",
            "com.android.tv",
        )
        for (pkg in packages) {
            val intent = packageManager.getLaunchIntentForPackage(pkg)
            if (intent != null) {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return true
            }
        }
        // Último recurso: intent de assistir TV do framework.
        return try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("tv://"))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.data?.let { channel?.invokeMethod("onCallback", it.toString()) }
    }
}
