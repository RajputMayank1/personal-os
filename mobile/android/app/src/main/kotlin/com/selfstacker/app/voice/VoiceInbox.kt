package com.selfstacker.app.voice

import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject

/**
 * Notes and reminders said to Google Assistant (res/xml/shortcuts.xml), kept
 * on the phone until the app saves them to the account
 * (lib/features/voice/voice_inbox.dart). Kept here first so nothing is lost
 * when the phone is offline or the app isn't signed in yet.
 */
object VoiceInbox {
  private const val PREFS = "selfstacker_voice"
  private const val KEY = "inbox"
  private const val MAX = 50

  /** Assistant opens the app with selfstacker://voice/note?text=… or …/remind?text=… */
  fun fromIntent(context: Context, intent: Intent?): Boolean {
    val uri = intent?.data ?: return false
    // Reopened from recent apps: this request was already saved.
    if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return false
    if (uri.scheme != "selfstacker" || uri.host != "voice") return false
    val kind = if (uri.pathSegments.firstOrNull() == "remind") "remind" else "note"
    fun q(name: String) = uri.getQueryParameter(name)?.trim()?.takeIf { it.isNotEmpty() }
    // Built-in "save X" sends a name and maybe a description; custom ones send text.
    val text = listOfNotNull(q("text"), q("details")).joinToString("\n")
    add(context, kind, text, q("title"), q("date"), q("time"), "assistant")
    // Flutter would read the link as a page to open; it's handled here instead.
    intent.data = null
    return true
  }

  @Synchronized
  fun add(context: Context, kind: String, text: String, title: String?, date: String?, time: String?, source: String): String? {
    if (text.isBlank() && title.isNullOrBlank()) return null
    val items = read(context)
    if (items.length() >= MAX) return null
    val id = "${System.currentTimeMillis()}-${(1000..9999).random()}"
    items.put(
      JSONObject()
        .put("id", id)
        .put("kind", kind)
        .put("text", text.take(5000))
        .put("title", title?.take(200))
        .put("date", date)
        .put("time", time)
        .put("source", source)
    )
    write(context, items)
    return id
  }

  @Synchronized
  fun pending(context: Context): List<Map<String, Any?>> {
    val items = read(context)
    return (0 until items.length()).map { i ->
      val o = items.getJSONObject(i)
      o.keys().asSequence().associateWith { k -> o.opt(k).takeUnless { it == JSONObject.NULL } }
    }
  }

  @Synchronized
  fun done(context: Context, id: String) {
    val items = read(context)
    val left = JSONArray()
    for (i in 0 until items.length()) {
      val o = items.getJSONObject(i)
      if (o.optString("id") != id) left.put(o)
    }
    write(context, left)
  }

  private fun read(context: Context): JSONArray = try {
    JSONArray(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]"))
  } catch (_: Exception) {
    JSONArray()
  }

  private fun write(context: Context, items: JSONArray) {
    context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, items.toString()).apply()
  }
}
