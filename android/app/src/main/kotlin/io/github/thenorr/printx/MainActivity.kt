package io.github.thenorr.printx

import android.content.Intent
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Receives "Share -> Print X" from other apps and hands it to Flutter.
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var initial: Map<String, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initial = readShare(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "printx/share").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "getInitialShare") {
                    result.success(initial)
                    initial = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readShare(intent)?.let { channel?.invokeMethod("shared", it) }
    }

    private fun readShare(intent: Intent?): Map<String, String>? {
        if (intent?.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (type.startsWith("text/")) {
            val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
            return mapOf("type" to "text", "text" to text)
        }
        if (type.startsWith("image/")) {
            val uri: Uri = (if (Build.VERSION.SDK_INT >= 33) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }) ?: return null
            val out = File(cacheDir, "shared_${System.currentTimeMillis()}")
            return try {
                contentResolver.openInputStream(uri)?.use { input ->
                    out.outputStream().use { input.copyTo(it) }
                } ?: return null
                mapOf("type" to "image", "path" to out.absolutePath)
            } catch (e: Exception) {
                null
            }
        }
        return null
    }
}
