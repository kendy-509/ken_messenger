package com.kendy.ken_messenger

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Build
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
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
                    val phone = call.argument<String>("phone") ?: ""
                    result.success(shareImageToWhatsApp(path, text, phone))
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
        // Kontak telefòn yo: lekti non + nimewo sèlman, apre
        // pèmisyon READ_CONTACTS moun lan bay la. Obsèvatè a
        // avèti Dart lè kontak yo chanje pou re-senkronize.
        val contactsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ken_messenger/contacts"
        )
        contactsChannel.setMethodCallHandler { call, result ->
            if (call.method == "readContacts") {
                Thread {
                    val contacts = readPhoneContacts()
                    Handler(Looper.getMainLooper()).post {
                        result.success(contacts)
                    }
                }.start()
            } else {
                result.notImplemented()
            }
        }
        try {
            contentResolver.registerContentObserver(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                true,
                object : ContentObserver(Handler(Looper.getMainLooper())) {
                    override fun onChange(selfChange: Boolean) {
                        contactsChannel.invokeMethod("contactsChanged", null)
                    }
                }
            )
        } catch (e: Exception) {
            // Obsèvatè a pa janm bloke demaraj app la.
        }
    }

    /// Li kontak telefòn yo (non + nimewo). San pèmisyon,
    /// retounen lis vid: app la kontinye mache nòmalman.
    private fun readPhoneContacts(): List<Map<String, String>> {
        val contacts = mutableListOf<Map<String, String>>()
        try {
            val cursor = contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                ),
                null, null,
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
            )
            cursor?.use {
                val nameIndex = it.getColumnIndex(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                )
                val numberIndex = it.getColumnIndex(
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                )
                while (it.moveToNext()) {
                    val number = if (numberIndex >= 0) {
                        it.getString(numberIndex) ?: ""
                    } else ""
                    if (number.isBlank()) continue
                    val name = if (nameIndex >= 0) {
                        it.getString(nameIndex) ?: ""
                    } else ""
                    contacts.add(mapOf("name" to name, "number" to number))
                    if (contacts.size >= 5000) break
                }
            }
        } catch (e: Exception) {
            // Pèmisyon refize oswa erè lekti: lis vid.
        }
        return contacts
    }

    /// Pataje foto piblisite a + mesaj la sou WhatsApp, ak
    /// nimewo a kòm destinataire (jid): diskisyon moun sa a
    /// louvri dirèk si li deja egziste, san lis pou chwazi.
    /// Si nimewo a pa sou WhatsApp, WhatsApp menm ap di l.
    /// Retounen false si WhatsApp pa la: app la tonbe sou lyen wa.me a.
    private fun shareImageToWhatsApp(
        path: String?,
        text: String,
        phone: String
    ): Boolean {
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
            val digits = phone.filter { it.isDigit() }
            if (digits.isNotEmpty()) {
                putExtra("jid", digits + "@s.whatsapp.net")
            }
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
