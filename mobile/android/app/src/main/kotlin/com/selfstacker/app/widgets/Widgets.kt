package com.selfstacker.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import com.selfstacker.app.MainActivity
import com.selfstacker.app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// The app writes a small snapshot (lib/core/home_widgets.dart); these draw it.
// A tap opens the app with selfstacker://widget/<action>, handled in HomeShell.

private fun open(context: Context, path: String): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("selfstacker://widget/$path"))

private fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

/** The snapshot is from today (on a new day it's yesterday's, so don't show it as today's). */
private fun SharedPreferences.fresh() = getString("date", null) == today()

private fun SharedPreferences.signedIn() = getString("date", null) != null

private fun SharedPreferences.int(key: String) = (all[key] as? Number)?.toInt() ?: 0

class HabitsWidget : HomeWidgetProvider() {
  private val rows = intArrayOf(R.id.habit_row_0, R.id.habit_row_1, R.id.habit_row_2, R.id.habit_row_3)
  private val labels = intArrayOf(R.id.habit_label_0, R.id.habit_label_1, R.id.habit_label_2, R.id.habit_label_3)
  private val checks = intArrayOf(R.id.habit_check_0, R.id.habit_check_1, R.id.habit_check_2, R.id.habit_check_3)

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_habits)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=habits"))
      val fresh = widgetData.fresh()
      val on = widgetData.getBoolean("habits_on", true)
      val total = widgetData.int("habits_total")
      val done = widgetData.int("habits_done")
      val best = widgetData.int("habits_best")
      val message = when {
        !widgetData.signedIn() -> "Open SelfStacker to sign in"
        !on -> "Habits are switched off. Tap to open the app."
        !fresh -> "A new day! Tap to see today's habits."
        total == 0 -> "Nothing due today. Tap to add a habit."
        else -> null
      }
      v.setTextViewText(R.id.habits_title, if (fresh && best >= 2) "✅  Habits · 🔥 $best" else "✅  Habits")
      v.setTextViewText(R.id.habits_count, if (fresh && total > 0) "$done of $total" else "Today")
      v.setProgressBar(R.id.habits_progress, 100, if (fresh && total > 0) done * 100 / total else 0, false)
      v.setViewVisibility(R.id.habits_empty, if (message != null) View.VISIBLE else View.GONE)
      v.setTextViewText(R.id.habits_empty, message ?: "")
      for (i in rows.indices) {
        val habitId = widgetData.getString("habit_${i}_id", null)
        if (message != null || habitId == null) {
          v.setViewVisibility(rows[i], View.GONE)
          continue
        }
        val ticked = widgetData.getBoolean("habit_${i}_done", false)
        v.setViewVisibility(rows[i], View.VISIBLE)
        v.setTextViewText(labels[i], widgetData.getString("habit_${i}_label", "") ?: "")
        v.setTextViewText(checks[i], if (ticked) "✓" else "○")
        v.setOnClickPendingIntent(rows[i], open(context, if (ticked) "open?to=habits" else "habit?id=${Uri.encode(habitId)}"))
      }
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class MoneyWidget : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_money)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=money"))
      v.setOnClickPendingIntent(R.id.money_add, open(context, "expense"))
      val fresh = widgetData.fresh() && widgetData.getBoolean("money_ok", false)
      val on = widgetData.getBoolean("money_on", true)
      v.setTextViewText(R.id.money_today, if (fresh) widgetData.getString("money_today", "—") else "—")
      v.setTextViewText(
          R.id.money_sub,
          when {
            !widgetData.signedIn() -> "Open SelfStacker to sign in"
            !on -> "Money is switched off. Tap to open the app."
            !fresh -> "Tap to refresh"
            else -> widgetData.getString("money_sub", "") ?: ""
          },
      )
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class MoodWidget : HomeWidgetProvider() {
  private val faces = intArrayOf(R.id.mood_1, R.id.mood_2, R.id.mood_3, R.id.mood_4, R.id.mood_5)

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_mood)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "checkin"))
      val mood = if (widgetData.fresh()) widgetData.int("mood") else 0
      v.setTextViewText(R.id.mood_title, if (mood in 1..5) "Feeling $mood/5 today · tap to change" else "How are you feeling?")
      for (i in faces.indices) {
        v.setInt(faces[i], "setBackgroundResource", if (mood == i + 1) R.drawable.widget_mood_on else R.drawable.widget_mood_off)
        v.setOnClickPendingIntent(faces[i], open(context, "mood?v=${i + 1}"))
      }
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class ScoreWidget : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_score)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=today"))
      val fresh = widgetData.fresh()
      val score = if (widgetData.contains("life_score")) widgetData.int("life_score") else -1
      val level = widgetData.int("level")
      v.setTextViewText(R.id.score_value, if (score >= 0) "$score" else "—")
      v.setTextViewText(R.id.score_level, if (level > 0) "Level $level" else "Level 1")
      v.setTextViewText(R.id.score_title, widgetData.getString("level_title", "Seedling") ?: "Seedling")
      v.setProgressBar(R.id.score_xp, 100, widgetData.int("xp_pct"), false)
      v.setTextViewText(R.id.score_xp_line, widgetData.getString("xp_line", "") ?: "")
      val total = widgetData.int("goals_total")
      val done = widgetData.int("goals_done")
      v.setTextViewText(
          R.id.score_goals,
          when {
            !widgetData.signedIn() -> "Open SelfStacker to sign in"
            !fresh -> "A new day! Tap to see today's goals."
            total == 0 -> "Tap to see today"
            widgetData.getBoolean("game_ready", false) -> "✓ All $total goals done · 🏮 Lantern Lift ready"
            else -> "$done of $total goals done today"
          },
      )
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class StreakWidget : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_streak)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "checkin"))
      val streak = widgetData.int("streak")
      v.setTextViewText(R.id.streak_value, "$streak")
      v.setTextViewText(R.id.streak_label, if (streak == 1) "day streak" else "days in a row")
      v.setTextViewText(
          R.id.streak_sub,
          when {
            !widgetData.signedIn() -> "Open SelfStacker to sign in"
            streak == 0 -> "Check in tonight to start one"
            else -> "Tap to check in and keep it going"
          },
      )
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class TasksWidget : HomeWidgetProvider() {
  private val rows = intArrayOf(R.id.task_row_0, R.id.task_row_1, R.id.task_row_2)
  private val labels = intArrayOf(R.id.task_label_0, R.id.task_label_1, R.id.task_label_2)
  private val checks = intArrayOf(R.id.task_check_0, R.id.task_check_1, R.id.task_check_2)

  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_tasks)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=today"))
      val fresh = widgetData.fresh()
      val total = widgetData.int("tasks_total")
      val done = widgetData.int("tasks_done")
      val message = when {
        !widgetData.signedIn() -> "Open SelfStacker to sign in"
        !fresh -> "A new day! Tap to pick today's top 3."
        total == 0 -> "No top 3 yet. Tap to pick them."
        else -> null
      }
      v.setTextViewText(R.id.tasks_count, if (fresh && total > 0) "$done of $total" else "Today")
      v.setViewVisibility(R.id.tasks_empty, if (message != null) View.VISIBLE else View.GONE)
      v.setTextViewText(R.id.tasks_empty, message ?: "")
      for (i in rows.indices) {
        val taskId = widgetData.getString("task_${i}_id", null)
        if (message != null || taskId == null) {
          v.setViewVisibility(rows[i], View.GONE)
          continue
        }
        val ticked = widgetData.getBoolean("task_${i}_done", false)
        v.setViewVisibility(rows[i], View.VISIBLE)
        v.setTextViewText(labels[i], widgetData.getString("task_${i}_title", "") ?: "")
        v.setTextViewText(checks[i], if (ticked) "✓" else "○")
        v.setOnClickPendingIntent(rows[i], open(context, if (ticked) "open?to=today" else "task?id=${Uri.encode(taskId)}"))
      }
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class WaterWidget : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_water)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=today"))
      v.setOnClickPendingIntent(R.id.water_add, open(context, "water?ml=250"))
      val fresh = widgetData.fresh() && widgetData.contains("water_text")
      val pct = if (fresh) widgetData.int("water_pct") else 0
      v.setTextViewText(R.id.water_text, if (fresh) widgetData.getString("water_text", "—") else "—")
      v.setProgressBar(R.id.water_progress, 100, pct, false)
      v.setTextViewText(
          R.id.water_sub,
          when {
            !widgetData.signedIn() -> "Open SelfStacker to sign in"
            !widgetData.getBoolean("water_on", true) -> "Health is switched off. Tap to open the app."
            !fresh -> "Tap to refresh"
            pct >= 100 -> "Goal reached. Well done!"
            else -> "${100 - pct}% to go today"
          },
      )
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}

class QuoteWidget : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
    for (id in appWidgetIds) {
      val v = RemoteViews(context.packageName, R.layout.widget_quote)
      v.setOnClickPendingIntent(R.id.widget_root, open(context, "open?to=today"))
      val quote = widgetData.getString("quote", null)
      v.setTextViewText(R.id.quote_text, quote ?: "Well begun is half done.")
      v.setTextViewText(R.id.quote_by, "— " + (if (quote != null) widgetData.getString("quote_by", "") else "Aristotle"))
      appWidgetManager.updateAppWidget(id, v)
    }
  }
}
