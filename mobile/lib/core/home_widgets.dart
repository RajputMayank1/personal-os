import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../features/habits/habits_store.dart';
import '../features/money/money_store.dart';
import 'dates.dart';
import 'money.dart';
import 'prefs.dart';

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

  /// What each widget can add to the home screen: (Android class, emoji, title, blurb).
  static const all = [
    (habitsWidget, '✅', 'Habits', "Today's habits, one tap to tick"),
    (moneyWidget, '💸', 'Spending', 'Spent today and this month'),
    (moodWidget, '😊', 'Mood', 'Check in with one tap'),
  ];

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
      final data = snapshot(habits: habits, money: money, mood: mood);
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
