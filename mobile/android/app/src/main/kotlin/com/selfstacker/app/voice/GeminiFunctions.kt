package com.selfstacker.app.voice

import androidx.annotation.RequiresApi
import androidx.appfunctions.AppFunctionInvalidArgumentException
import androidx.appfunctions.AppFunctionService
import androidx.appfunctions.AppFunctionServiceEntryPoint
import androidx.appfunctions.AppFunctionDeclaration
import androidx.appfunctions.AppFunctionSerializable
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Gemini on Android (AppFunctions): "Add a note to SelfStacker…",
 * "Remind me in SelfStacker to pay rent tomorrow at 5 PM". Runs without
 * opening the app: each request is queued (VoiceInbox) and saved to the
 * account the next time the app opens. A reminder with a time also gets an
 * alert on the phone straight away (VoiceAlarms).
 *
 * KSP generates GeminiFunctionService from this class (see AndroidManifest.xml).
 */
@RequiresApi(36)
@AppFunctionServiceEntryPoint(
  serviceName = "GeminiFunctionService",
  appFunctionXmlFileName = "selfstacker_app_functions",
)
abstract class BaseGeminiFunctionService : AppFunctionService() {
  /**
   * Saves a note in the user's SelfStacker notes.
   *
   * @param note The note to save.
   * @return The saved note.
   */
  @AppFunctionDeclaration(isDescribedByKDoc = true)
  suspend fun createNote(note: NewNote): SavedItem = withContext(Dispatchers.IO) {
    val text = note.content?.trim().orEmpty()
    val title = note.title?.trim()?.takeIf { it.isNotEmpty() }
    if (text.isEmpty() && title == null) throw AppFunctionInvalidArgumentException("A note needs some text or a title.")
    val id = VoiceInbox.add(this@BaseGeminiFunctionService, "note", text, title, null, null, "gemini")
      ?: throw AppFunctionInvalidArgumentException("SelfStacker has too many unsaved notes. Open the app to save them first.")
    SavedItem(id = id, kind = "note", title = title ?: text.take(80), remindAt = null)
  }

  /**
   * Sets a reminder in SelfStacker. It is saved as a task, and the phone
   * shows an alert at the given time.
   *
   * @param reminder What to be reminded about, and when.
   * @return The saved reminder.
   */
  @AppFunctionDeclaration(isDescribedByKDoc = true)
  suspend fun createReminder(reminder: NewReminder): SavedItem = withContext(Dispatchers.IO) {
    val text = reminder.text.trim()
    if (text.isEmpty()) throw AppFunctionInvalidArgumentException("Say what the reminder is for.")
    val at = reminder.remindAt
    val date = at?.toLocalDate()?.toString()
    val time = at?.toLocalTime()?.format(DateTimeFormatter.ofPattern("HH:mm"))
    val ctx = this@BaseGeminiFunctionService
    val id = VoiceInbox.add(ctx, "remind", text, null, date, time, "gemini")
      ?: throw AppFunctionInvalidArgumentException("SelfStacker has too many unsaved reminders. Open the app to save them first.")
    if (at != null) VoiceAlarms.schedule(ctx, id, text.replaceFirstChar { it.uppercase() }, at.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli())
    SavedItem(id = id, kind = "reminder", title = text, remindAt = at)
  }
}

/** A note to save. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class NewNote(
  /** A short title for the note, if the user gave one. */
  val title: String?,
  /** The text of the note, as the user said it. */
  val content: String?,
)

/** A reminder to set. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class NewReminder(
  /** What to remind the user about, for example "pay rent". Leave the date and time out of this text. */
  val text: String,
  /** When to remind the user, in the phone's local time. Leave empty if the user gave no time. */
  val remindAt: LocalDateTime?,
)

/** A note or reminder saved in SelfStacker. */
@AppFunctionSerializable(isDescribedByKDoc = true)
data class SavedItem(
  /** The ID of the saved item. */
  val id: String,
  /** "note" or "reminder". */
  val kind: String,
  /** The note's title or the reminder's text. */
  val title: String,
  /** When the reminder will alert, if it has a time. */
  val remindAt: LocalDateTime?,
)
