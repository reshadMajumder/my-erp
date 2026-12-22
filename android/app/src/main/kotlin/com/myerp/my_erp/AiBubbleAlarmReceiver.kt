package com.myerp.my_erp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.core.content.ContextCompat

class AiBubbleAlarmReceiver : BroadcastReceiver() {
    companion object {
        const val EXTRA_ALERT_ID = "extra_alert_id"
        const val EXTRA_TITLE = "extra_title"
        const val EXTRA_MESSAGE = "extra_message"
        private const val FALLBACK_CHANNEL_ID = "ai_checkin_alerts"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val alertId = intent.getIntExtra(EXTRA_ALERT_ID, (System.currentTimeMillis() and 0x7fffffff).toInt())
        val title = intent.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() } ?: "AI Chief of Staff"
        val message = intent.getStringExtra(EXTRA_MESSAGE)?.takeIf { it.isNotBlank() } ?: return

        val nextUnread = AiBubblePrefs.getUnreadCount(context) + 1
        AiBubblePrefs.setUnreadCount(context, nextUnread)
        AiBubblePrefs.setUserDismissed(context, false)
        AiBubblePrefs.setLastPreview(context, message)

        if (AiBubblePrefs.isAlwaysOnEnabled(context) && Settings.canDrawOverlays(context)) {
            try {
                ContextCompat.startForegroundService(
                    context,
                    AiOverlayService.incomingMessageIntent(context, nextUnread, message),
                )
                return
            } catch (_: Exception) {
            }
        }

        // Fallback high-priority notification when overlay permission is not granted
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                FALLBACK_CHANNEL_ID,
                "AI Check-In Messages",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply {
                description = "Proactive AI Chief of Staff deadline & project check-ins"
            }
            manager.createNotificationChannel(channel)
        }

        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(AiOverlayService.EXTRA_OPEN_AI_CHAT, true)
        }
        val pi = PendingIntent.getActivity(
            context,
            alertId,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, FALLBACK_CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val notif = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(message)
            .setStyle(Notification.BigTextStyle().bigText(message))
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        manager.notify(alertId, notif)
    }
}
