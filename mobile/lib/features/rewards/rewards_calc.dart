import '../../core/dates.dart';

/// XP, levels, day goals and weekly badges. Pure, so it can be tested
/// without a phone; RewardsStore keeps the ledger.

// ---------------------------------------------------------------- XP awards

/// What each thing you do is worth.
class Xp {
  Xp._();
  static const checkin = 20;
  static const habit = 10;
  static const task = 10;
  static const dayComplete = 50;
  static const gameMin = 5;
  static const gameMax = 40;

  /// Bonus XP for a game score: one point per 5, between 5 and 40.
  static int forGame(int score) => (score ~/ 5).clamp(gameMin, gameMax);
}

/// One award. The key makes it count once (checkin|2026-12-10, habit|id|date …).
class Award {
  const Award(this.key, this.date, this.xp);
  final String key;
  final String date;
  final int xp;
}

/// The awards a day's data is worth. Habits and tasks only count when done.
List<Award> awardsFor({
  required String date,
  required bool checkedIn,
  Iterable<String> habitsDone = const [],
  Iterable<String> tasksDone = const [],
  bool dayComplete = false,
}) =>
    [
      if (checkedIn) Award('checkin|$date', date, Xp.checkin),
      for (final h in habitsDone) Award('habit|$h|$date', date, Xp.habit),
      for (final t in tasksDone) Award('task|$t', date, Xp.task),
      if (dayComplete) Award('day|$date', date, Xp.dayComplete),
    ];

// ---------------------------------------------------------------- levels

/// Total XP needed to reach a level: 0, 100, 300, 600, 1000 … (50·L·(L−1)).
int xpForLevel(int level) => level <= 1 ? 0 : 50 * level * (level - 1);

int levelFor(int xp) {
  var l = 1;
  while (xpForLevel(l + 1) <= xp) {
    l++;
  }
  return l;
}

const _titles = ['Seedling', 'Sprout', 'Sapling', 'Bloom', 'Grove', 'Trailblazer', 'Summit', 'Luminary', 'Legend'];

String levelTitle(int level) => _titles[(level - 1).clamp(0, _titles.length - 1)];

class LevelInfo {
  LevelInfo(this.xp) : level = levelFor(xp);
  final int xp;
  final int level;
  int get floor => xpForLevel(level);
  int get next => xpForLevel(level + 1);
  int get into => xp - floor;
  int get span => next - floor;
  int get toNext => next - xp;
  double get progress => span == 0 ? 0 : into / span;
  String get title => levelTitle(level);
}

// ---------------------------------------------------------------- day goals

/// One of today's goals. Finishing all of them unlocks the game.
class DayGoal {
  const DayGoal(this.id, this.emoji, this.label, this.done, {this.detail});
  final String id;
  final String emoji;
  final String label;
  final bool done;
  final String? detail;
}

/// Check in, every habit due today, and your top 3. A goal with nothing in it
/// (no habits due, no top tasks) doesn't count, so the day is always doable.
List<DayGoal> dayGoals({required bool checkedIn, required int habitsDue, required int habitsDone, required int tasks, required int tasksDone, bool habitsOn = true}) => [
      DayGoal('checkin', '🌙', 'Check in', checkedIn),
      if (habitsOn && habitsDue > 0) DayGoal('habits', '✅', 'Habits', habitsDone >= habitsDue, detail: '$habitsDone/$habitsDue'),
      if (tasks > 0) DayGoal('tasks', '☑️', 'Top 3', tasksDone >= tasks, detail: '$tasksDone/$tasks'),
    ];

bool dayComplete(List<DayGoal> goals) => goals.isNotEmpty && goals.every((g) => g.done);

// ---------------------------------------------------------------- badges

class WeekBadge {
  const WeekBadge(this.id, this.emoji, this.title, this.how, this.have, this.need);
  final String id;
  final String emoji;
  final String title;
  final String how;
  final int have;
  final int need;
  bool get earned => have >= need;
  double get progress => need == 0 ? 1 : (have / need).clamp(0.0, 1.0);
}

/// Monday of the week [date] falls in.
String weekStart(String date) => addDays(date, -(parseIso(date).weekday - 1));

/// This week's badges, from Monday to today.
List<WeekBadge> weekBadges({
  required int checkins,
  required int habitsDue,
  required int habitsDone,
  required int completeDays,
  required int gameDays,
  required int waterDays,
  required int weekXp,
}) {
  final rate = habitsDue == 0 ? 0 : (habitsDone * 100 / habitsDue).round();
  return [
    WeekBadge('evenings', '🌙', 'Every evening', 'Check in 5 days this week', checkins, 5),
    WeekBadge('complete', '🏆', 'Full house', 'Finish all day goals on 3 days', completeDays, 3),
    WeekBadge('habits', '🔥', 'Habit hero', 'Hit 80% of habits (5 due or more)', habitsDue < 5 ? 0 : rate, 80),
    WeekBadge('lanterns', '🏮', 'Lantern keeper', 'Play Lantern Lift on 3 days', gameDays, 3),
    WeekBadge('water', '💧', 'Well watered', 'Reach your water goal on 4 days', waterDays, 4),
    WeekBadge('xp', '⚡', 'Power week', 'Earn 400 XP this week', weekXp, 400),
  ];
}
