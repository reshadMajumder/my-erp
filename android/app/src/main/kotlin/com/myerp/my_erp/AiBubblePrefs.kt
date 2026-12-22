package com.myerp.my_erp

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray

object AiBubblePrefs {
    private const val PREFS_NAME = "ai_bubble_prefs"
    private const val KEY_ALWAYS_ON = "always_on_enabled"
    private const val KEY_USER_DISMISSED = "user_dismissed"
    private const val KEY_UNREAD = "unread_count"
    private const val KEY_LAST_PREVIEW = "last_preview"
    private const val KEY_ALARMS_JSON = "scheduled_alarms_json"
    private const val KEY_ALARM_IDS = "scheduled_alarm_ids"
    private const val MAX_ALARMS = 25

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isAlwaysOnEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ALWAYS_ON, true)

    fun setAlwaysOnEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ALWAYS_ON, enabled).apply()
    }

    fun isUserDismissed(context: Context): Boolean =
        prefs(context).getBoolean(KEY_USER_DISMISSED, false)

    fun setUserDismissed(context: Context, dismissed: Boolean) {
        prefs(context).edit().putBoolean(KEY_USER_DISMISSED, dismissed).apply()
    }

    fun getUnreadCount(context: Context): Int =
        prefs(context).getInt(KEY_UNREAD, 0)

    fun setUnreadCount(context: Context, count: Int) {
        prefs(context).edit().putInt(KEY_UNREAD, count.coerceAtLeast(0)).apply()
    }

    fun getLastPreview(context: Context): String =
        prefs(context).getString(KEY_LAST_PREVIEW, "") ?: ""

    fun setLastPreview(context: Context, preview: String) {
        prefs(context).edit().putString(KEY_LAST_PREVIEW, preview).apply()
    }

    fun scheduleAllAlarms(context: Context, itemsJson: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val p = prefs(context)

        // Cancel previously registered alarms
        val oldIdsRaw = p.getStringSet(KEY_ALARM_IDS, emptySet()) ?: emptySet()
        for (idStr in oldIdsRaw) {
            val id = idStr.toIntOrNull() ?: continue
            val cancelIntent = Intent(context, AiBubbleAlarmReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                context,
                id,
                cancelIntent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
        }

        val now = System.currentTimeMillis()
        val newIds = mutableSetOf<String>()
        val kept = JSONArray()

        try {
            val array = JSONArray(itemsJson)
            var count = 0
            for (i in 0 until array.length()) {
                if (count >= MAX_ALARMS) break
                val obj = array.optJSONObject(i) ?: continue
                val id = obj.optInt("id", 0)
                val triggerAt = obj.optLong("triggerAtMillis", 0L)
                val title = obj.optString("title", "AI Chief of Staff")
                val message = obj.optString("message", "")
                if (id == 0 || triggerAt <= now + 5_000L || message.isBlank()) continue

                val intent = Intent(context, AiBubbleAlarmReceiver::class.java).apply {
                    putExtra(AiBubbleAlarmReceiver.EXTRA_ALERT_ID, id)
                    putExtra(AiBubbleAlarmReceiver.EXTRA_TITLE, title)
                    putExtra(AiBubbleAlarmReceiver.EXTRA_MESSAGE, message)
                }
                val pi = PendingIntent.getBroadcast(
                    context,
                    id,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    } else {
                        alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAt, pi)
                    }
                    newIds.add(id.toString())
                    kept.put(obj)
                    count++
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }

        p.edit()
            .putString(KEY_ALARMS_JSON, kept.toString())
            .putStringSet(KEY_ALARM_IDS, newIds)
            .apply()
    }

    fun rescheduleStoredAlarms(context: Context) {
        val raw = prefs(context).getString(KEY_ALARMS_JSON, null) ?: return
        if (raw.isBlank()) return
        scheduleAllAlarms(context, raw)
    }
}
