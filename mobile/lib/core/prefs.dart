import 'package:flutter/material.dart';

import '../data/api.dart';
import 'dates.dart';

/// Settings that change how the whole app looks: theme and which areas show.
/// Loaded once after sign-in from user_settings, saved back when changed.
class Prefs {
  Prefs._();
  static final hidden = ValueNotifier<Set<String>>({});
  static ValueNotifier<ThemeMode>? themeMode;

  static ThemeMode _mode(String? s) => switch (s) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system };
  static String modeName(ThemeMode m) => switch (m) { ThemeMode.light => 'light', ThemeMode.dark => 'dark', _ => 'system' };

  /// Reads the profile's time zone before any screen works out "today".
  static Future<void> loadZone() async {
    try {
      final r = await Rows.instance.list('profiles').timeout(const Duration(seconds: 6));
      AppClock.setZone(r.isEmpty ? null : r.first['timezone'] as String?);
    } catch (_) {
      AppClock.setZone(null);
    }
  }

  static Future<void> load(ValueNotifier<ThemeMode> mode) async {
    themeMode = mode;
    try {
      final r = await Rows.instance.list('user_settings');
      if (r.isEmpty) return;
      mode.value = _mode(r.first['theme'] as String?);
      hidden.value = {...((r.first['hidden_modules'] as List?) ?? const []).map((e) => '$e')};
    } catch (_) {
      // Settings are a nicety; the app works with the defaults.
    }
  }

  static Future<void> setTheme(ThemeMode m) async {
    themeMode?.value = m;
    await Rows.instance.update('user_settings', {}, {'theme': modeName(m)});
  }

  static Future<void> setHidden(Set<String> h) async {
    final before = hidden.value;
    hidden.value = h;
    try {
      await Rows.instance.update('user_settings', {}, {'hidden_modules': h.toList()..sort()});
    } catch (e) {
      hidden.value = before;
      rethrow;
    }
  }

  static bool shows(String id) => !hidden.value.contains(id);
}

/// The areas you can switch off, as on the web app.
const modules = <(String, String, String, String)>[
  ('habits', '✅', 'Habits', 'Habits and streaks'),
  ('money', '💸', 'Money', 'Spending, budgets, bills, savings and net worth'),
  ('health', '❤️', 'Health', 'Water, steps, sleep and weight'),
  ('food', '🥗', 'Food', 'Meals, caffeine, fasting and groceries'),
  ('focus', '🧠', 'Focus', 'Focus timer and deep work'),
  ('projects', '🗂️', 'Projects', 'Projects broken into steps'),
  ('goals', '🎯', 'Goals', 'Goals and key results'),
  ('notes', '📝', 'Notes', 'Notes and checklists'),
  ('journal', '📖', 'Journal', 'Wins, gratitude and reflections'),
  ('study', '🎓', 'Study', 'Exams, chapters and study sessions'),
  ('learn', '📚', 'Learn', 'Books, courses and skills'),
  ('media', '🎬', 'Watchlist', 'Movies, shows, games and podcasts'),
  ('trackers', '📊', 'Trackers', 'Your own daily trackers'),
  ('life', '🗂️', 'Life admin', 'Renewals and people'),
  ('travel', '✈️', 'Travel', 'Trips, packing and places'),
  ('stuff', '📦', 'Things', 'What you own and cost per use'),
  ('family', '🏡', 'Family', 'Shared lists with your household'),
  ('insights', '💡', 'Insights and reviews', 'Coach, weekly review, monthly report and patterns'),
];
