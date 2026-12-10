import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../features/habits/habits_store.dart';
import '../features/money/money_store.dart';
import '../features/rewards/rewards_store.dart';
import 'dates.dart';
import 'money.dart';
import 'prefs.dart';
import 'quotes.dart';

/// The Android home-screen widgets: habits, today's spending and a mood
/// check-in. The app writes a small snapshot whenever its data changes or it
/// goes to the background; the widgets draw that snapshot (Kotlin, see
/// android/app/src/main/kotlin/com/selfstacker/app/widgets/).
class HomeWidgets {
  HomeWidgets._();

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static const habitsWidget = 'com.selfstacker.app.widgets.HabitsWidget';
  static const moneyWidget = 'com.selfstacker.app.widgets.MoneyWidget';
  static const moodWidget = 'com.selfstacker.app.widgets.MoodWidget';
  static const scoreWidget = 'com.selfstacker.app.widgets.ScoreWidget';
  static const streakWidget = 'com.selfstacker.app.widgets.StreakWidget';
  static const tasksWidget = 'com.selfstacker.app.widgets.TasksWidget';
  static const waterWidget = 'com.selfstacker.app.widgets.WaterWidget';
  static const quoteWidget = 'com.selfstacker.app.widgets.QuoteWidget';

  /// What each widget can add to the home screen: (Android class, emoji, title, blurb).
  static const all = [
    (scoreWidget, '🌟', 'Life score & level', 'Your score, level, XP and today\'s goals'),
    (habitsWidget, '✅', 'Habits', "Today's habits, one tap to tick"),
    (tasksWidget, '☑️', 'Top 3', "Today's top 3 tasks, tap to tick"),
    (streakWidget, '🔥', 'Streak', 'Your check-in streak at a glance'),
    (waterWidget, '💧', 'Water', 'Glasses today, +1 with one tap'),
    (moneyWidget, '💸', 'Spending', 'Spent today and this month'),
    (moodWidget, '😊', 'Mood', 'Check in with one tap'),
    (quoteWidget, '🪶', 'Daily quote', 'A short line to start the day, handwritten'),
  ];

  /// What Today knows that the stores don't: life score, level, streak, top 3, water.
  static Map<String, Object?> _extras = const {};

  /// The values for the score, streak, top-3, water and quote widgets.
  static Map<String, Object?> extras({required String date, RewardsSnapshot? rewards, int? lifeScore, int? streak, List<Task> tasks = const [], int? waterMl, int? waterGoal}) {
    final out = <String, Object?>{};
    out['life_score'] = lifeScore ?? -1;
    if (rewards != null) {
      final l = rewards.level;
      out['level'] = l.level;
      out['level_title'] = l.title;
      out['xp_pct'] = (l.progress * 100).round();
      out['xp_line'] = '${l.toNext} XP to level ${l.level + 1}';
      out['goals_done'] = rewards.goalsDone;
      out['goals_total'] = rewards.goals.length;
      out['game_ready'] = rewards.complete;
    }
    out['streak'] = streak ?? 0;
    out['tasks_total'] = tasks.length;
    out['tasks_done'] = tasks.where((t) => t.done).length;
    for (var i = 0; i < 3; i++) {
      final t = i < tasks.length ? tasks[i] : null;
      out['task_${i}_id'] = t?.id;
      out['task_${i}_title'] = t?.title;
      out['task_${i}_done'] = t?.done ?? false;
    }
    final goal = waterGoal ?? 2500;
    final ml = waterMl ?? 0;
    String l(int v) => (v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : (v % 100 == 0 ? 1 : 2));
    out['water_ml'] = ml;
    out['water_pct'] = goal <= 0 ? 0 : (ml * 100 / goal).round().clamp(0, 100);
    out['water_text'] = '${l(ml)} of ${l(goal)} L';
    out['water_on'] = Prefs.shows('health');
    final (q, by) = quoteFor(date);
    out['quote'] = q;
    out['quote_by'] = by;
    return out;
  }

  static void setExtras(Map<String, Object?> e, HabitsStore habits, MoneyStore money) {
    _extras = e;
    schedule(habits, money);
  }

  static const maxHabits = 4;

  /// The snapshot as plain values, so it can be tested without a phone.
  static Map<String, Object?> snapshot({required HabitsStore habits, required MoneyStore money, int? mood}) {
    final t = todayIso();
    final out = <String, Object?>{'date': t};
    // Habits: the ones due today, not-done first, so the widget shows what's left.
    final due = habits.dueOn(t);
    bool done(Habit h) => habits.logFor(h.id, t)?.status == 'done';
    final ordered = [...due.where((h) => !done(h)), ...due.where(done)];
    out['habits_on'] = Prefs.shows('habits');
    out['habits_total'] = due.length;
    out['habits_done'] = due.where(done).length;
    var best = 0;
    for (final h in due) {
      final s = habits.streak(h);
      if (s > best) best = s;
    }
    out['habits_best'] = best;
    for (var i = 0; i < maxHabits; i++) {
      final h = i < ordered.length ? ordered[i] : null;
      out['habit_${i}_id'] = h?.id;
      out['habit_${i}_label'] = h == null ? null : '${h.emoji ?? '•'}  ${h.name}';
      out['habit_${i}_done'] = h != null && done(h);
    }
    // Money: only meaningful while the store shows the current month.
    final cur = money.month == monthStart(t) && !money.loading;
    out['money_on'] = Prefs.shows('money');
    out['money_ok'] = cur;
    out['money_today'] = cur ? formatMoney(money.spentOn(t), money.currency) : '—';
    out['money_month'] = cur ? formatMoney(money.spent, money.currency) : '—';
    final overall = money.budgets.where((b) => b.category == null).firstOrNull;
    out['money_sub'] = !cur
        ? 'Open the app to refresh'
        : overall == null
            ? 'This month: ${formatMoney(money.spent, money.currency)}'
            : money.spent > overall.limit
                ? 'Over budget by ${formatMoney(money.spent - overall.limit, money.currency)}'
                : '${formatMoney(overall.limit - money.spent, money.currency)} left this month';
    out['mood'] = mood ?? 0;
    return out;
  }

  static Timer? _debounce;

  /// Writes the snapshot and redraws the widgets. Safe to call often.
  static void schedule(HabitsStore habits, MoneyStore money) {
    if (!supported) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), () => sync(habits, money));
  }

  static Future<void> sync(HabitsStore habits, MoneyStore money) async {
    if (!supported) return;
    try {
      int? mood;
      try {
        mood = (await Api.instance.entry(todayIso())).rating('mood');
      } catch (_) {}
      final data = {...snapshot(habits: habits, money: money, mood: mood), ..._extras};
      for (final e in data.entries) {
        await HomeWidget.saveWidgetData(e.key, e.value);
      }
      await _redraw();
    } catch (_) {
      // A widget that's a little behind is fine; never break the app over it.
    }
  }

  /// After sign-out: the widgets go back to "Open SelfStacker".
  static Future<void> clear() async {
    _extras = const {};
    if (!supported) return;
    try {
      await HomeWidget.saveWidgetData<String>('date', null);
      await _redraw();
    } catch (_) {}
  }

  static Future<void> _redraw() async {
    for (final (name, _, _, _) in all) {
      await HomeWidget.updateWidget(qualifiedAndroidName: name);
    }
  }

  static Future<bool> canPin() async {
    if (!supported) return false;
    try {
      return await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> pin(String name) => HomeWidget.requestPinWidget(qualifiedAndroidName: name);

  /// Taps on a widget arrive as selfstacker://widget/ACTION?…
  static Future<Uri?> launchedFrom() async {
    if (!supported) return null;
    try {
      return await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {
      return null;
    }
  }

  static Stream<Uri?> get clicks => supported ? HomeWidget.widgetClicked : const Stream.empty();
}
