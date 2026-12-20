package com.kendy.ken_messenger

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "shareImage") {
                    val path = call.argument<String>("path")
                    val text = call.argument<String>("text") ?: ""
                    result.success(shareImageToWhatsApp(path, text))
                } else {
                    result.notImplemented()
                }
            }
        // Vrè non/modèl telefòn lan pou lis aparèy/sesyon yo.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "deviceInfo") {
                    val deviceName = try {
                        Settings.Global.getString(contentResolver, "device_name")
                    } catch (e: Exception) {
                        null
                    }
                    result.success(
                        mapOf(
                            "deviceName" to (deviceName ?: ""),
                            "manufacturer" to (Build.MANUFACTURER ?: ""),
                            "model" to (Build.MODEL ?: "")
                        )
                    )
                } else {
                    result.notImplemented()
                }
            }
    }

    /// Pataje imaj envitasyon an + mesaj la sou WhatsApp.
    /// Retounen false si WhatsApp pa la: app la tonbe sou lyen wa.me a.
    private fun shareImageToWhatsApp(path: String?, text: String): Boolean {
        if (path.isNullOrEmpty()) return false
        val file = File(path)
        if (!file.exists()) return false
        val uri = FileProvider.getUriForFile(
            this, "$packageName.fileprovider", file
        )
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "image/jpeg"
            putExtra(Intent.EXTRA_STREAM, uri)
            putExtra(Intent.EXTRA_TEXT, text)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            setPackage("com.whatsapp")
        }
        return try {
            startActivity(intent)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
