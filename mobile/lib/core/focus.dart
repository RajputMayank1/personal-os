import 'package:shared_preferences/shared_preferences.dart';

import 'prefs.dart';

/// One thing a new user can say they want to improve, and the areas it turns on.
class FocusArea {
  const FocusArea(this.id, this.emoji, this.title, this.blurb, this.modules);
  final String id;
  final String emoji;
  final String title;
  final String blurb;
  final Set<String> modules;
}

const focusAreas = <FocusArea>[
  FocusArea('habits', '✅', 'Habits', 'Build streaks that stick', {'habits'}),
  FocusArea('money', '💸', 'Money', 'See where it goes, stay on budget', {'money'}),
  FocusArea('mood', '😊', 'Mood', 'Understand your ups and downs', {'journal'}),
  FocusArea('study', '🎓', 'Study', 'Exams, focus sessions and learning', {'study', 'focus', 'learn'}),
  FocusArea('fitness', '💪', 'Fitness', 'Workouts, steps, sleep and food', {'health', 'food'}),
];

/// Always on: Insights (coach, reviews) works with whatever you track.
const _alwaysOn = {'insights'};

/// The areas to switch off for a set of picked focus areas.
Set<String> hiddenForFocus(Set<String> picked) {
  final keep = {..._alwaysOn, for (final f in focusAreas) if (picked.contains(f.id)) ...f.modules};
  return {for (final (id, _, _, _) in modules) if (!keep.contains(id)) id};
}

/// Remembers, per account on this phone, that the focus question was answered.
class FocusOnboarding {
  FocusOnboarding._();
  static String _key(String user) => 'focus_picked_$user';

  /// Ask once, and only when the account still shows every area: anyone who
  /// already switched areas off has made this choice on the web.
  static Future<bool> shouldAsk(String user) async {
    if (Prefs.hidden.value.isNotEmpty) return false;
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_key(user)) ?? false);
  }

  static Future<void> markDone(String user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(user), true);
  }
}
