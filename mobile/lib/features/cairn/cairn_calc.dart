import '../../core/dates.dart';
import '../../data/models.dart';

/// The Daily Cairn: every habit you finish drops one stone on that day's
/// stack. Everything here is derived from habit logs; nothing new is stored.

/// The four life areas a stone is tinted by.
enum CairnDomain { health, focus, money, mood }

const _money = ['budget', 'spend', 'no-spend', 'no spend', 'save', 'saving', 'money', 'invest', 'expense', '₹', 'rupee', 'sip'];
const _mood = ['meditat', 'journal', 'gratitude', 'grateful', 'mindful', 'breath', 'breathe', 'pray', 'affirm', 'mood', 'calm', 'therapy', 'reflect', 'social media', 'screen', 'phone', 'call ', 'family', 'friend', 'smile', 'kind'];
const _focus = ['study', 'read', 'book', 'page', 'focus', 'task', 'learn', 'course', 'code', 'coding', 'write', 'writing', 'practice', 'plan', 'deep work', 'language', 'revise', 'revision', 'homework', 'top 3', 'clean', 'tidy', 'bed'];
const _health = ['water', 'step', 'walk', 'run', 'gym', 'workout', 'work out', 'exercise', 'yoga', 'stretch', 'push', 'squat', 'sleep', 'fruit', 'protein', 'sugar', 'junk', 'vitamin', 'floss', 'brush', 'cycle', 'swim', 'sun', 'eat', 'cook', 'diet', 'fast', 'smok', 'alcohol', 'drink'];

const _emojiDomain = {
  '💧': CairnDomain.health, '🚶': CairnDomain.health, '🏃': CairnDomain.health, '🏋️': CairnDomain.health, '💪': CairnDomain.health,
  '🍎': CairnDomain.health, '🥗': CairnDomain.health, '😴': CairnDomain.health, '👟': CairnDomain.health, '🤸': CairnDomain.health,
  '🍬': CairnDomain.health, '🍔': CairnDomain.health, '💊': CairnDomain.health,
  '📖': CairnDomain.focus, '📚': CairnDomain.focus, '✍️': CairnDomain.focus, '🎯': CairnDomain.focus, '💻': CairnDomain.focus, '📝': CairnDomain.focus,
  '💸': CairnDomain.money, '💰': CairnDomain.money, '🪙': CairnDomain.money, '🏦': CairnDomain.money, '💳': CairnDomain.money,
  '🧘': CairnDomain.mood, '📓': CairnDomain.mood, '🙏': CairnDomain.mood, '😊': CairnDomain.mood, '🌙': CairnDomain.mood, '❤️': CairnDomain.mood,
};

/// Which life area a habit belongs to: what ticks it off automatically
/// first, then its name, then its emoji. Anything unclear counts as focus.
CairnDomain cairnDomain(Habit h) {
  switch (h.autoFrom) {
    case 'workout' || 'steps' || 'water':
      return CairnDomain.health;
    case 'focus' || 'reading':
      return CairnDomain.focus;
  }
  final name = ' ${h.name.toLowerCase()} ';
  bool any(List<String> words) => words.any(name.contains);
  if (any(_money) || (h.moneyPerDay != null && h.kind == 'build' && !any(_health))) return CairnDomain.money;
  if (any(_mood)) return CairnDomain.mood;
  if (any(_health)) return CairnDomain.health;
  if (any(_focus)) return CairnDomain.focus;
  return _emojiDomain[h.emoji] ?? CairnDomain.focus;
}

class CairnStone {
  const CairnStone({required this.habitId, required this.name, required this.emoji, required this.domain, this.at});
  final String habitId;
  final String name;
  final String? emoji;
  final CairnDomain domain;
  final DateTime? at;
}

class CairnDay {
  const CairnDay({required this.date, required this.stones, required this.complete, required this.isToday});
  final String date;

  /// Bottom to top, in the order they were ticked.
  final List<CairnStone> stones;

  /// Every habit scheduled for the day was done: the top stone gets a halo.
  final bool complete;
  final bool isToday;
}

const _timeOrder = {'morning': 0, 'afternoon': 1, 'any': 2, 'evening': 3};

/// One day's stack: the habits marked done that day, oldest tick first.
/// Logs without a time (older data) fall back to the habit's time of day.
CairnDay cairnDay(List<Habit> habits, Map<String, Map<String, HabitLog>> logs, String date, String today) {
  final done = <(Habit, HabitLog)>[
    for (final h in habits)
      if (logs[h.id]?[date] case final l? when l.status == 'done') (h, l),
  ];
  done.sort((a, b) {
    final ta = a.$2.at, tb = b.$2.at;
    if (ta != null && tb != null && ta != tb) return ta.compareTo(tb);
    if ((ta == null) != (tb == null)) return ta == null ? -1 : 1;
    final oa = _timeOrder[a.$1.timeOfDay] ?? 2, ob = _timeOrder[b.$1.timeOfDay] ?? 2;
    if (oa != ob) return oa.compareTo(ob);
    return a.$1.name.compareTo(b.$1.name);
  });
  // "Scheduled" means due on a fixed day; an "x times a week" habit only
  // counts on days you did it, so it never stands between you and the halo.
  final scheduled = habits.where((h) => h.perWeek == null && h.isDue(date, weekdayBit(date)));
  final doneIds = {for (final (h, _) in done) h.id};
  return CairnDay(
    date: date,
    isToday: date == today,
    complete: done.isNotEmpty && scheduled.every((h) => doneIds.contains(h.id)),
    stones: [for (final (h, l) in done) CairnStone(habitId: h.id, name: h.name, emoji: h.emoji, domain: cairnDomain(h), at: l.at)],
  );
}

/// The last seven days, oldest first, ending today.
List<CairnDay> cairnWeek(List<Habit> habits, Map<String, Map<String, HabitLog>> logs, String today) =>
    [for (var i = 6; i >= 0; i--) cairnDay(habits, logs, addDays(today, -i), today)];

int cairnStones(List<CairnDay> week) => week.fold(0, (n, d) => n + d.stones.length);

/// Rolling consistency: days with at least one stone. Never a reset.
int cairnActiveDays(List<CairnDay> week) => week.where((d) => d.stones.isNotEmpty).length;

/// Stone geometry, bottom to top: width, height and a small sideways nudge
/// so the stack looks hand-balanced. Only six are drawn; more show a spark.
const cairnShape = <(double, double, double)>[
  (36, 12, 0),
  (32, 11, -1.5),
  (29, 11, 2.0),
  (26, 10, -1.0),
  (23, 10, 1.5),
  (20, 9, 0),
];
const cairnGap = 1.5;
const cairnMaxVisible = 6;

/// The bottom edge (distance above the baseline) of stone [i].
double cairnStoneBottom(int i) {
  var y = 0.0;
  for (var k = 0; k < i && k < cairnShape.length; k++) {
    y += cairnShape[k].$2 + cairnGap;
  }
  return y;
}
