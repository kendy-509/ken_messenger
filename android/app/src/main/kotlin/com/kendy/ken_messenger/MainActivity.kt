package com.kendy.ken_messenger

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Environment
import android.provider.MediaStore
import android.content.Intent
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import android.os.Build
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.net.Uri
import android.media.Ringtone
import android.media.RingtoneManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    // Pwen 2: kaptire ekran (API 34+). Callback la estoke kòm Any
    // pou ansyen API yo pa janm chaje tip API 34 la.
    private var screenCaptureSink: EventChannel.EventSink? = null
    // Preview son notifikasyon an: dènye Ringtone k ap jwe a,
    // pou nouvo preview a kanpe ansyen an.
    private var previewRingtone: Ringtone? = null
    private var screenCaptureCallback: Any? = null
    // Deep-link QR a: lyen kenmessenger://user/<uuid> ki te
    // louvri app la (oswa ki rive pandan l louvri). Dart li l
    // yon sèl fwa pa initialLink, apre onLink pran relè a.
    private var pendingDeepLink: String? = null
    private var deepLinkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        pendingDeepLink = intent?.dataString
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = intent.dataString ?: return
        pendingDeepLink = link
        // Si Dart deja koute, voye l touswit; sinon li rete
        // pending pou initialLink la pran l.
        deepLinkChannel?.invokeMethod("onLink", link)
    }

    override fun onResume() {
        super.onResume()
        registerScreenCaptureCallback()
    }

    override fun onPause() {
        unregisterScreenCaptureCallback()
        super.onPause()
    }

    private fun registerScreenCaptureCallback() {
        if (Build.VERSION.SDK_INT < 34 || screenCaptureCallback != null) return
        try {
            val callback = android.app.Activity.ScreenCaptureCallback {
                screenCaptureSink?.success(null)
            }
            registerScreenCaptureCallback(mainExecutor, callback)
            screenCaptureCallback = callback
        } catch (e: Exception) {
            // OEM/pèmisyon: deteksyon an rete an silans, app la mache.
            screenCaptureCallback = null
        }
    }

    private fun unregisterScreenCaptureCallback() {
        if (Build.VERSION.SDK_INT < 34) return
        val callback = screenCaptureCallback as?
            android.app.Activity.ScreenCaptureCallback ?: return
        try {
            unregisterScreenCaptureCallback(callback)
        } catch (e: Exception) {
            // Deja retire: anyen pou fè.
        }
        screenCaptureCallback = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Deep-link QR a vè Dart: initialLink retounen lyen ki
        // te louvri app la epi efase l (yon sèl fwa); onLink
        // (Kotlin -> Dart) voye lyen ki rive app la deja louvri.
        deepLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ken_messenger/deep_link"
        )
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "initialLink") {
                val link = pendingDeepLink
                pendingDeepLink = null
                result.success(link)
            } else {
                result.notImplemented()
            }
        }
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
        // Enstalasyon mise à jour anndan APK a: Dart telechaje
        // nouvo APK a, isit la enstalatè Android la louvri sou li.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/install")
            .setMethodCallHandler { call, result ->
                if (call.method == "installApk") {
                    result.success(installApk(call.argument<String>("path")))
                } else if (call.method == "startDownload") {
                    val url = call.argument<String>("url") ?: ""
                    val path = call.argument<String>("path") ?: ""
                    result.success(startUpdateDownload(url, path))
                } else if (call.method == "cancelDownload") {
                    startService(
                        Intent(
                            this,
                            UpdateDownloadService::class.java
                        ).setAction(UpdateDownloadService.ACTION_CANCEL)
                    )
                    result.success(true)
                } else if (call.method == "deviceAbis") {
                    // ABI aparèy la pou mise à jour a telechaje
                    // bon APK a otomatikman (arm64/arm32).
                    result.success(Build.SUPPORTED_ABIS.toList())
                } else if (call.method == "canInstall") {
                    result.success(
                        Build.VERSION.SDK_INT <
                            Build.VERSION_CODES.O ||
                            packageManager.canRequestPackageInstalls()
                    )
                } else {
                    result.notImplemented()
                }
            }
        // Pwogrè telechajman background la vè Dart.
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ken_messenger/update_progress"
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(
                arguments: Any?,
                events: EventChannel.EventSink?
            ) {
                UpdateDownloadService.eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                UpdateDownloadService.eventSink = null
            }
        })
        // Pataj ekran apèl la (#11): sèvis foreground
        // mediaProjection an dwe kouri ANVAN LiveKit lanse
        // capture la (Android 14+). Dart rele start, apre
        // setScreenShareEnabled(true), epi stop lè pataj la fini.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/screen_share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> result.success(startScreenShareService())
                    "stop" -> {
                        // stopService mache menm app la an background
                        // (onDestroy retire notifikasyon an).
                        try {
                            stopService(
                                Intent(this, ScreenShareService::class.java)
                            )
                        } catch (e: Exception) {
                            // Sèvis la pa t ap kouri: anyen pou kanpe.
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        // Vue unique: FLAG_SECURE bloke screenshot, anrejistreman
        // ekran ak aperçu Recents pandan medya a vizib. Dart
        // aktive l anvan viewer a, dezaktive l apre.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/secure")
            .setMethodCallHandler { call, result ->
                if (call.method == "setKeepScreenOn") {
                    // Apèl videyo sèlman: ekran an pa etenn pandan
                    // apèl la. Dart dezaktive l lè apèl la fini.
                    val keep = call.argument<Boolean>("keep") ?: false
                    runOnUiThread {
                        if (keep) {
                            window.addFlags(
                                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                            )
                        } else {
                            window.clearFlags(
                                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                            )
                        }
                    }
                    result.success(true)
                } else if (call.method == "setSecure") {
                    val secure = call.argument<Boolean>("secure") ?: false
                    runOnUiThread {
                        if (secure) {
                            window.addFlags(
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        }
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        // Pwen 2: evènman kaptire ekran yo vè Dart (API 34+,
        // DETECT_SCREEN_CAPTURE). Anba API 34: silans, pa gen fo alèt.
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ken_messenger/screen_capture"
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(
                arguments: Any?,
                events: EventChannel.EventSink?
            ) {
                screenCaptureSink = events
            }

            override fun onCancel(arguments: Any?) {
                screenCaptureSink = null
            }
        })
        // Pwen 3: biyometrik kòf la (BiometricPrompt natif, san
        // nouvo pake). PIN kòf la rete fallback la bò Dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/biometric")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "availability" -> result.success(biometricAvailability())
                    "authenticate" -> authenticateBiometric(
                        call.argument<String>("title") ?: "Ken Messenger",
                        call.argument<String>("subtitle") ?: "",
                        call.argument<String>("negativeButton") ?: "PIN",
                        result
                    )
                    else -> result.notImplemented()
                }
            }
        // Preview son notifikasyon an: Dart voye URI son sistèm
        // lan (pa defò = notification_sound), isit la
        // RingtoneManager jwe vrè son telefòn lan. Nouvo preview
        // kanpe ansyen an, epi li kanpe pou kont li apre 1,5 s
        // maksimòm pou son yo pa dire twòp ni depase limit la.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ken_messenger/notification_sound"
        ).setMethodCallHandler { call, result ->
            if (call.method == "play") {
                val uriText = call.argument<String>("uri") ?: ""
                result.success(playNotificationPreview(uriText))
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

        // Sove foto/videyo nan galeri a (diskisyon + statut):
        // MediaStore API 29+ san pèmisyon laj; ansyen API yo
        // mande WRITE_EXTERNAL_STORAGE (maxSdk 28) sèlman lè
        // moun lan peze bouton an, Dart jere demann lan.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ken_messenger/gallery")
            .setMethodCallHandler { call, result ->
                if (call.method == "save") {
                    val path = call.argument<String>("path") ?: ""
                    val fileName = call.argument<String>("fileName") ?: ""
                    val mimeType = call.argument<String>("mimeType") ?: ""
                    val isVideo = call.argument<Boolean>("isVideo") ?: false
                    Thread {
                        val outcome = saveToGallery(path, fileName, mimeType, isVideo)
                        Handler(Looper.getMainLooper()).post {
                            result.success(outcome)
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

    /// Jwe yon son kòm preview (maks 1,5 segond).
    private fun playNotificationPreview(uriText: String): Boolean {
        return try {
            previewRingtone?.stop()
            val uri = Uri.parse(uriText)
            val ringtone = RingtoneManager.getRingtone(this, uri)
                ?: return false
            previewRingtone = ringtone
            ringtone.play()
            Handler(Looper.getMainLooper()).postDelayed({
                try {
                    if (previewRingtone === ringtone) ringtone.stop()
                } catch (e: Exception) {
                    // Deja kanpe: anyen pou fè.
                }
            }, 1500)
            true
        } catch (e: Exception) {
            false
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

    /// Lanse sèvis foreground telechajman background la.
    private fun startUpdateDownload(url: String, path: String): Boolean {
        if (url.isEmpty() || path.isEmpty()) return false
        val intent = Intent(this, UpdateDownloadService::class.java)
            .setAction(UpdateDownloadService.ACTION_START)
            .putExtra(UpdateDownloadService.EXTRA_URL, url)
            .putExtra(UpdateDownloadService.EXTRA_PATH, path)
        return try {
            if (android.os.Build.VERSION.SDK_INT >=
                android.os.Build.VERSION_CODES.O
            ) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    /// Lanse sèvis foreground mediaProjection pataj ekran an.
    private fun startScreenShareService(): Boolean {
        val intent = Intent(this, ScreenShareService::class.java)
            .setAction(ScreenShareService.ACTION_START)
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    /// Eta biyometrik la: available / none_enrolled /
    /// no_hardware / unavailable (Dart deside mesaj la).
    private fun biometricAvailability(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            return "unavailable"
        }
        return try {
            val code = if (Build.VERSION.SDK_INT >=
                Build.VERSION_CODES.R
            ) {
                val manager = getSystemService(BiometricManager::class.java)
                manager?.canAuthenticate(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
                ) ?: BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE
            } else if (Build.VERSION.SDK_INT >=
                Build.VERSION_CODES.Q
            ) {
                val manager = getSystemService(BiometricManager::class.java)
                @Suppress("DEPRECATION")
                manager?.canAuthenticate()
                    ?: BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE
            } else {
                // API 28: sèlman anprent la verifye (figi a rete PIN).
                @Suppress("DEPRECATION")
                val fingerprint = getSystemService(
                    android.hardware.fingerprint.FingerprintManager::class.java
                )
                when {
                    fingerprint == null ||
                        !fingerprint.isHardwareDetected ->
                        BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE
                    !fingerprint.hasEnrolledFingerprints() ->
                        BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED
                    else -> BiometricManager.BIOMETRIC_SUCCESS
                }
            }
            when (code) {
                BiometricManager.BIOMETRIC_SUCCESS -> "available"
                BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED ->
                    "none_enrolled"
                BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE ->
                    "no_hardware"
                else -> "unavailable"
            }
        } catch (e: Exception) {
            "unavailable"
        }
    }

    /// Prompt biyometrik sistèm lan. Bouton negatif la = PIN
    /// fallback la (Dart kenbe chan PIN lan vizib tout tan).
    private fun authenticateBiometric(
        title: String,
        subtitle: String,
        negativeButton: String,
        result: MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
            result.success(mapOf("status" to "error", "code" to -1))
            return
        }
        val finished = AtomicBoolean(false)
        fun finish(status: String, code: Int) {
            if (finished.compareAndSet(false, true)) {
                result.success(mapOf("status" to status, "code" to code))
            }
        }
        try {
            val builder = BiometricPrompt.Builder(this)
                .setTitle(title)
                .setNegativeButton(
                    negativeButton,
                    mainExecutor
                ) { _, _ -> finish("cancelled", 13) }
            if (subtitle.isNotEmpty()) builder.setSubtitle(subtitle)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                builder.setAllowedAuthenticators(
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
                )
            } else if (Build.VERSION.SDK_INT >=
                Build.VERSION_CODES.Q
            ) {
                @Suppress("DEPRECATION")
                builder.setDeviceCredentialAllowed(false)
            }
            builder.build().authenticate(
                CancellationSignal(),
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(
                        authResult: BiometricPrompt.AuthenticationResult?
                    ) {
                        finish("success", 0)
                    }

                    override fun onAuthenticationError(
                        errorCode: Int,
                        errString: CharSequence?
                    ) {
                        val cancelled = errorCode == 5 ||
                            errorCode == 10 || errorCode == 13
                        finish(
                            if (cancelled) "cancelled" else "error",
                            errorCode
                        )
                    }
                }
            )
        } catch (e: Exception) {
            finish("error", -1)
        }
    }

    /// Louvri enstalatè Android la sou APK telechaje a.
    /// "ok" = enstalatè a louvri; "permission" = moun lan dwe
    /// otorize enstalasyon an anvan (paramèt la louvri pou li);
    /// "error" = fichye a pa la oswa enstalatè a pa reponn.
    private fun installApk(path: String?): String {
        if (path.isNullOrEmpty()) return "error"
        val file = File(path)
        if (!file.exists() || file.length() == 0L || !file.canRead()) {
            return "error"
        }
        // Verifye pakè a parse vre anvan enstalatè a: fichye
        // koupe/koronpi bay « Un problème est survenu lors de
        // l'analyse du package » sou ekran moun lan. Isit la
        // nou retounen "corrupt": Dart efase l epi re-telechaje.
        val archive = try {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(path, 0)
        } catch (e: Exception) {
            null
        }
        if (archive == null || archive.packageName != packageName) {
            return "corrupt"
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            return try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName")
                    )
                )
                "permission"
            } catch (e: ActivityNotFoundException) {
                "error"
            }
        }
        // Tout eksepsyon (FileProvider ki pa rekonèt chemen
        // an, enstalatè ki pa reponn, sekirite...) retounen
        // "error" pwòp: Dart montre mesaj enstalasyon an epi
        // re-telechaje, olye yon erè kanal silansye.
        return try {
            val uri = FileProvider.getUriForFile(
                this, "$packageName.fileprovider", file
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(
                    uri, "application/vnd.android.package-archive"
                )
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                // Grant la pase nan ClipData tou: kèk OEM
                // (MIUI) pa transmèt grant la san sa, enstalatè
                // a pa ka li fichye a epi li echwe.
                clipData = android.content.ClipData.newRawUri("", uri)
            }
            startActivity(intent)
            "ok"
        } catch (e: Exception) {
            "error"
        }
    }


    /// Sove yon fichye medya nan galeri telefòn lan.
    /// Retounen "ok", "permission_needed" (API 28- sèlman)
    /// oswa "error". Dosye KenMessenger nan Pictures/Movies.
    private fun saveToGallery(
        path: String,
        fileName: String,
        mimeType: String,
        isVideo: Boolean
    ): String {
        val source = File(path)
        if (path.isEmpty() || fileName.isEmpty() || !source.exists()) {
            return "error"
        }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val collection = if (isVideo) {
                    MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                } else {
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                }
                val relativePath = if (isVideo) {
                    Environment.DIRECTORY_MOVIES + "/KenMessenger"
                } else {
                    Environment.DIRECTORY_PICTURES + "/KenMessenger"
                }
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(collection, values)
                    ?: return "error"
                try {
                    val output = contentResolver.openOutputStream(uri)
                        ?: return "error"
                    output.use { out ->
                        source.inputStream().use { input ->
                            input.copyTo(out)
                        }
                    }
                } catch (e: Exception) {
                    try { contentResolver.delete(uri, null, null) } catch (_: Exception) {}
                    return "error"
                }
                val done = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                contentResolver.update(uri, done, null, null)
                "ok"
            } else {
                if (checkSelfPermission(
                        android.Manifest.permission.WRITE_EXTERNAL_STORAGE
                    ) != PackageManager.PERMISSION_GRANTED
                ) {
                    return "permission_needed"
                }
                val base = Environment.getExternalStoragePublicDirectory(
                    if (isVideo) Environment.DIRECTORY_MOVIES
                    else Environment.DIRECTORY_PICTURES
                )
                val dir = File(base, "KenMessenger")
                if (!dir.exists()) dir.mkdirs()
                val dest = File(dir, fileName)
                source.inputStream().use { input ->
                    dest.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
                MediaScannerConnection.scanFile(
                    this, arrayOf(dest.absolutePath), arrayOf(mimeType), null
                )
                "ok"
            }
        } catch (e: Exception) {
            "error"
        }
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
