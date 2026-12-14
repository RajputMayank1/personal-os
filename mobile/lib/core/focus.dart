import 'package:shared_preferences/shared_preferences.dart';

import 'prefs.dart';

/// One thing a new user can say they want to improve, the areas it turns on,
/// and what it adds to the home page, so the picker can show that more picks
/// mean a fuller home.
class FocusArea {
  const FocusArea(this.id, this.emoji, this.title, this.blurb, this.modules, {this.cards = const [], this.spaces = const [], this.featured = false});

  /// Fitness and Study are highlighted in the picker and on the home page.
  final bool featured;
  final String id;
  final String emoji;
  final String title;
  final String blurb;
  final Set<String> modules;

  /// Cards and tiles this adds to Today.
  final List<String> cards;

  /// Spaces this adds to Today's "Your spaces" grid.
  final List<String> spaces;
}

const focusAreas = <FocusArea>[
  FocusArea('habits', '✅', 'Habits', 'Build streaks that stick', {'habits'}, cards: ["Today's habits", 'Habits done'], spaces: ['Habits']),
  FocusArea('money', '💸', 'Money', 'See where it goes, stay on budget', {'money'}, cards: ['Spent today', 'Month and budgets'], spaces: ['Money', 'Bills', 'Net worth']),
  FocusArea('mood', '😊', 'Mood & journal', 'Understand your ups and downs', {'journal'}, cards: ['Mood today'], spaces: ['Journal']),
  FocusArea('fitness', '💪', 'Fitness & health', 'Home or gym workouts, sleep, food', {'health', 'food'},
      cards: ['Water', 'Steps', 'Water and workouts'], spaces: ['Health', 'Fitness', 'Food', 'Connected apps'], featured: true),
  FocusArea('study', '🎓', 'Study & focus', 'Exam prep, focus sessions, learning', {'study', 'focus', 'learn'}, spaces: ['Study', 'Focus', 'Time log', 'Learn'], featured: true),
  FocusArea('goals', '🎯', 'Goals & projects', 'Big goals, broken into steps', {'goals', 'projects'}, spaces: ['Goals', 'Projects']),
  FocusArea('notes', '📝', 'Notes & trackers', 'Ideas, lists and your own trackers', {'notes', 'trackers'}, spaces: ['Notes', 'Trackers']),
  FocusArea('life', '🏡', 'Home & people', 'Family lists, renewals and birthdays', {'life', 'family'}, spaces: ['Life admin', 'Family']),
  FocusArea('travel', '✈️', 'Travel & fun', 'Trips, watchlist and the things you own', {'travel', 'media', 'stuff'}, spaces: ['Travel', 'Watchlist', 'Things']),
];

/// What every home page has, whatever you pick.
const baseCards = ['10-second check-in', 'Quick log', 'Top 3 today', 'Across your life', 'Coming up'];

/// Spaces that are always on (Motivation vault, Selfie journal, Future
/// letters, Gratitude jar, Wind down, Tasks, Ask the coach, Templates).
const baseSpaces = 8;

/// What the home page will show for a set of picks: (cards, spaces).
(List<String>, List<String>) homeFor(Set<String> picked) => (
      [...baseCards, for (final f in focusAreas) if (picked.contains(f.id)) ...f.cards],
      [for (final f in focusAreas) if (picked.contains(f.id)) ...f.spaces],
    );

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
