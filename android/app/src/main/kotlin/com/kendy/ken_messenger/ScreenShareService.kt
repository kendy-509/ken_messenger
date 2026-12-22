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
import android.os.IBinder

/// Sèvis foreground `mediaProjection` pou pataj ekran an pandan
/// apèl la (#11). Android 14+ egzije sèvis sa a K AP KOURI anvan
/// capture ekran an kòmanse: Dart lanse l (`start`), apre li rele
/// `setScreenShareEnabled(true)` LiveKit la, epi li kanpe l
/// (`stop`) lè pataj la fini oswa apèl la fini. Notifikasyon an
/// pwòp, san son, epi li louvri app la lè yo touche l.
class ScreenShareService : Service() {
    companion object {
        const val ACTION_START = "ken_messenger.SCREEN_SHARE_START"
        const val ACTION_STOP = "ken_messenger.SCREEN_SHARE_STOP"
        private const val CHANNEL_ID = "ken_screen_share"
        private const val NOTIF_ID = 7102
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(
        intent: Intent?,
        flags: Int,
        startId: Int
    ): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                createChannel()
                try {
                    startForegroundCompat(sharingNotification())
                } catch (e: SecurityException) {
                    // Konsantman MediaProjection poko bay (Android
                    // 14+): pa janm kite sa touye app la. Dart
                    // mande konsantman an anvan kounya; sa a se
                    // filet sekirite a sèlman.
                    stopSelf()
                }
                return START_NOT_STICKY
            }
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // App la fèmen nan Recents: pataj la pa dwe rete vivan.
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Partage d’écran",
                    NotificationManager.IMPORTANCE_LOW
                )
            )
        }
    }

    private fun sharingNotification(): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val openApp = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Ken Messenger")
            .setContentText("Partage d’écran en cours")
            .setContentIntent(openApp)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIF_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIF_ID, notification)
        }
    }
}
