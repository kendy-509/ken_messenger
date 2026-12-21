package com.kendy.ken_messenger

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

/// Telechajman mise à jour an background vre: sèvis foreground
/// ak notifikasyon pwogrè. Moun lan ka soti nan dialog la,
/// minimize app la, telechajman an kontinye. Lè li fini,
/// notifikasyon « prête » a louvri app la, dialog la reparèt
/// epi enstalasyon an pati otomatikman (otorizasyon deja bay
/// oswa apre otorizasyon an).
class UpdateDownloadService : Service() {
    companion object {
        const val ACTION_START = "ken_messenger.UPDATE_DOWNLOAD_START"
        const val ACTION_CANCEL = "ken_messenger.UPDATE_DOWNLOAD_CANCEL"
        const val EXTRA_URL = "url"
        const val EXTRA_PATH = "path"
        private const val CHANNEL_ID = "ken_updates"
        private const val NOTIF_ID = 7101

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        @Volatile
        var running: Boolean = false
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var cancelled = false
    private var connection: HttpURLConnection? = null
    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int {
        when (intent?.action) {
            ACTION_CANCEL -> {
                cancelled = true
                try {
                    connection?.disconnect()
                } catch (_: Exception) {
                }
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                running = false
                return START_NOT_STICKY
            }
            ACTION_START -> {
                val url = intent.getStringExtra(EXTRA_URL)
                val path = intent.getStringExtra(EXTRA_PATH)
                if (url.isNullOrEmpty() || path.isNullOrEmpty()) {
                    stopSelf()
                    return START_NOT_STICKY
                }
                if (running) return START_STICKY
                running = true
                cancelled = false
                createChannel()
                startForegroundCompat(progressNotification(0, 0))
                worker = Thread { download(url, path) }.apply {
                    isDaemon = true
                    start()
                }
                return START_STICKY
            }
        }
        return START_NOT_STICKY
    }

    private fun download(url: String, path: String) {
        val target = File(path)
        val part = File("$path.part")
        try {
            target.parentFile?.mkdirs()
            if (part.exists()) part.delete()
            val conn = URL(url).openConnection() as HttpURLConnection
            connection = conn
            conn.instanceFollowRedirects = true
            conn.connectTimeout = 30000
            conn.readTimeout = 60000
            conn.setRequestProperty("Accept-Encoding", "identity")
            conn.setRequestProperty("User-Agent", "KenMessenger-Update")
            conn.connect()
            if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                throw Exception("HTTP ${conn.responseCode}")
            }
            val total = conn.contentLengthLong
            var received = 0L
            var lastSent = 0L
            conn.inputStream.use { input ->
                FileOutputStream(part).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        if (cancelled) {
                            part.delete()
                            return
                        }
                        val read = input.read(buffer)
                        if (read < 0) break
                        output.write(buffer, 0, read)
                        received += read
                        if (received - lastSent >= 256 * 1024 ||
                            received == total
                        ) {
                            lastSent = received
                            sendEvent(received, total, null, null)
                            notifyProgress(received, total)
                        }
                    }
                    output.flush()
                }
            }
            if (cancelled) {
                part.delete()
                return
            }
            if (received == 0L || (total > 0 && received != total)) {
                part.delete()
                throw Exception("Telechajman enkonplè")
            }
            // Entegrite: APK = ZIP (PK\x03\x04).
            val head = ByteArray(4)
            part.inputStream().use { it.read(head) }
            if (head[0] != 0x50.toByte() || head[1] != 0x4B.toByte() ||
                head[2] != 0x03.toByte() || head[3] != 0x04.toByte()
            ) {
                part.delete()
                throw Exception("Fichye telechaje a pa yon APK")
            }
            // Pakè a dwe parse vre (menm verifikasyon ak
            // enstalatè a) anvan nou di li pare.
            val archive = try {
                @Suppress("DEPRECATION")
                packageManager.getPackageArchiveInfo(part.absolutePath, 0)
            } catch (e: Exception) {
                null
            }
            if (archive == null || archive.packageName != packageName) {
                part.delete()
                throw Exception("Pakè telechaje a koronpi")
            }
            if (target.exists()) target.delete()
            if (!part.renameTo(target)) {
                part.copyTo(target, overwrite = true)
                part.delete()
            }
            sendEvent(received, if (total > 0) total else received, path, null)
            notifyReady()
        } catch (e: Exception) {
            if (!cancelled) {
                try {
                    part.delete()
                } catch (_: Exception) {
                }
                sendEvent(0, 0, null, e.message ?: "erè telechajman")
                notifyError()
            }
        } finally {
            running = false
            connection = null
            stopForeground(STOP_FOREGROUND_DETACH)
            stopSelf()
        }
    }

    private fun sendEvent(
        received: Long,
        total: Long,
        filePath: String?,
        error: String?
    ) {
        val sink = eventSink ?: return
        mainHandler.post {
            try {
                sink.success(
                    mapOf(
                        "received" to received,
                        "total" to total,
                        "filePath" to filePath,
                        "error" to error
                    )
                )
            } catch (_: Exception) {
            }
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Mise à jour",
                    NotificationManager.IMPORTANCE_LOW
                )
            )
        }
    }

    private fun openAppIntent(): PendingIntent {
        val intent = packageManager.getLaunchIntentForPackage(packageName)
            ?: Intent(this, MainActivity::class.java)
        intent.addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        )
        return PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun baseNotification(): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Ken Messenger")
            .setContentIntent(openAppIntent())
            .setOnlyAlertOnce(true)
    }

    private fun progressNotification(received: Long, total: Long): Notification {
        val percent = if (total > 0) (received * 100 / total).toInt() else 0
        return baseNotification()
            .setContentText("Téléchargement de la mise à jour… $percent%")
            .setOngoing(true)
            .setProgress(100, percent, total <= 0)
            .build()
    }

    private fun notifyProgress(received: Long, total: Long) {
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIF_ID, progressNotification(received, total))
    }

    private fun notifyReady() {
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(
            NOTIF_ID,
            baseNotification()
                .setContentText(
                    "Mise à jour prête. Touchez pour installer."
                )
                .setOngoing(false)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun notifyError() {
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(
            NOTIF_ID,
            baseNotification()
                .setContentText(
                    "Téléchargement interrompu. Touchez pour réessayer."
                )
                .setOngoing(false)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIF_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(NOTIF_ID, notification)
        }
    }
}
