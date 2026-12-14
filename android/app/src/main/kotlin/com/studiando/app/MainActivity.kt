package com.studiando.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** Riceve i file aperti da altre app (per esempio da WhatsApp). */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var received: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Non si ripete l'import dopo una ricreazione o riaprendo dalle app recenti.
        if (savedInstanceState == null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        ) {
            keep(intent)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ripasso/screen")
            .setMethodCallHandler { call, result ->
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ripasso/open")
        channel?.setMethodCallHandler { call, result ->
            if (call.method != "take") return@setMethodCallHandler result.notImplemented()
            val uri = received
            received = null
            if (uri == null) return@setMethodCallHandler result.success(null)
            Thread {
                val text = runCatching { read(uri) }.getOrNull()
                runOnUiThread {
                    if (text == null) result.error("read", "File non leggibile", null)
                    else result.success(text)
                }
            }.start()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (keep(intent)) channel?.invokeMethod("opened", null)
    }

    private fun keep(intent: Intent): Boolean {
        @Suppress("DEPRECATION")
        val uri = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> intent.getParcelableExtra(Intent.EXTRA_STREAM)
            else -> null
        }
        // Solo content://, così un'altra app non può far leggere file privati di questa.
        if (uri?.scheme != "content") return false
        received = uri
        return true
    }

    private fun read(uri: Uri): String {
        contentResolver.openInputStream(uri)!!.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                output.write(buffer, 0, count)
                check(output.size() <= 20 * 1024 * 1024) { "troppo grande" }
            }
            return output.toString("UTF-8")
        }
    }
}
