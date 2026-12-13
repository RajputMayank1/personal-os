package com.selfstacker.app.voice

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import com.selfstacker.app.MainActivity
import com.selfstacker.app.R
import org.json.JSONObject

/**
 * Alerts for reminders that Gemini saved while the app was closed. Once the
 * app is open it files the reminder as a task and the app's own task
 * reminders take over (lib/features/voice/voice_inbox.dart cancels these).
 */
object VoiceAlarms {
  private const val PREFS = "selfstacker_voice"
  private const val KEY = "alarms"
  private const val CHANNEL = "reminders" // the same channel as lib/core/reminders.dart
  private const val TAG = "voice"

  @Synchronized
  fun schedule(context: Context, id: String, title: String, atMillis: Long) {
    if (atMillis <= System.currentTimeMillis()) return
    val all = read(context).put(id, JSONObject().put("title", title).put("at", atMillis))
    write(context, all)
    set(context, id, title, atMillis)
  }

  @Synchronized
  fun cancel(context: Context, id: String) {
    val all = read(context)
    if (!all.has(id)) return
    all.remove(id)
    write(context, all)
    context.getSystemService(AlarmManager::class.java)?.cancel(pending(context, id, ""))
  }

  /** After a restart alarms are gone; set the ones still ahead again. */
  @Synchronized
  fun restore(context: Context) {
    val all = read(context)
    val now = System.currentTimeMillis()
    for (id in all.keys().asSequence().toList()) {
      val o = all.getJSONObject(id)
      val at = o.optLong("at")
      if (at > now) set(context, id, o.optString("title"), at) else all.remove(id)
    }
    write(context, all)
  }

  @Synchronized
  internal fun fired(context: Context, id: String, title: String) {
    write(context, read(context).apply { remove(id) })
    val nm = context.getSystemService(NotificationManager::class.java) ?: return
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && nm.getNotificationChannel(CHANNEL) == null) {
      nm.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_HIGH).apply { description = "Check-in, habits, bills and tasks" })
    }
    val open = PendingIntent.getActivity(
      context, 0,
      Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
      PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
    @Suppress("DEPRECATION")
    val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(context, CHANNEL) else Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
    val n = b.setSmallIcon(R.drawable.ic_notification)
      .setContentTitle(title)
      .setContentText("Reminder from SelfStacker")
      .setContentIntent(open)
      .setAutoCancel(true)
      .build()
    try {
      nm.notify(TAG, id.hashCode(), n)
    } catch (_: SecurityException) {
      // Notifications are switched off for the app.
    }
  }

  private fun set(context: Context, id: String, title: String, atMillis: Long) {
    val am = context.getSystemService(AlarmManager::class.java) ?: return
    // Inexact, like the app's other reminders: no exact-alarm permission needed.
    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending(context, id, title))
  }

  private fun pending(context: Context, id: String, title: String): PendingIntent = PendingIntent.getBroadcast(
    context,
    id.hashCode(),
    Intent(context, VoiceAlarmReceiver::class.java).setAction("com.selfstacker.app.VOICE_ALARM").putExtra("id", id).putExtra("title", title),
    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
  )

  private fun read(context: Context): JSONObject = try {
    JSONObject(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "{}") ?: "{}")
  } catch (_: Exception) {
    JSONObject()
  }

  private fun write(context: Context, all: JSONObject) {
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, all.toString()).apply()
  }
}

class VoiceAlarmReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    when (intent.action) {
      Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> VoiceAlarms.restore(context)
      "com.selfstacker.app.VOICE_ALARM" -> {
        val id = intent.getStringExtra("id") ?: return
        VoiceAlarms.fired(context, id, intent.getStringExtra("title") ?: "Reminder")
      }
    }
  }
}
