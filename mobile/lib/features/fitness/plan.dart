import 'dart:math' as math;

import '../../core/dates.dart';
import 'exercises.dart';
import 'figure.dart';
import 'gym_exercises.dart';

const fitnessCategories = [
  (id: 'lose_weight', label: 'Lose weight', blurb: 'Cardio and full-body moves that burn energy', emoji: '🔥'),
  (id: 'strength', label: 'Get stronger', blurb: 'Legs, chest, arms and back with your body weight', emoji: '💪'),
  (id: 'stamina', label: 'More stamina', blurb: 'Keep going longer without getting out of breath', emoji: '🏃'),
  (id: 'core', label: 'Stronger core', blurb: 'Abs and the muscles that hold you steady', emoji: '🎯'),
  (id: 'flexibility', label: 'Flexibility', blurb: 'Gentle stretches to move more freely', emoji: '🤸'),
  (id: 'posture', label: 'Better posture', blurb: 'Back and shoulders, good after long desk days', emoji: '🧍'),
  (id: 'calm', label: 'Stress less', blurb: 'Slow movement and breathing to wind down', emoji: '🧘'),
];
const fitnessLevels = [
  (id: 'beginner', label: 'Beginner', blurb: 'New or getting back into it'),
  (id: 'intermediate', label: 'Regular', blurb: 'I exercise sometimes'),
  (id: 'advanced', label: 'Fit', blurb: 'I train most weeks'),
];
const sessionMinutes = [10, 20, 30, 45];

/// Where you work out. Home needs no equipment; the gym uses machines,
/// cables, barbells and dumbbells.
const workoutPlaces = [
  (id: 'home', label: 'Home workout', short: 'Home', blurb: 'No equipment, any room', emoji: '🏠'),
  (id: 'gym', label: 'Gym workout', short: 'Gym', blurb: 'Machines, barbells and dumbbells', emoji: '🏋️'),
];

/// Every exercise, home and gym.
const allExercises = [...exercises, ...gymExercises];

/// The body part an exercise works, for browsing the library.
String bodyGroup(Exercise e) {
  final a = e.area.toLowerCase();
  if (e.role == 'warmup') return 'Warm up';
  if (e.role == 'cooldown') return 'Stretch and breathe';
  if (a.contains('cardio') || a.contains('whole body')) return 'Cardio and full body';
  if (a.contains('chest')) return 'Chest';
  if (a.contains('back') && !a.contains('lower back') || a.contains('spine')) return 'Back';
  if (a.contains('shoulder')) return 'Shoulders';
  if (a.contains('arm')) return 'Arms';
  if (a.contains('core') || a.contains('abs')) return 'Core';
  return 'Legs and glutes';
}

const bodyGroups = ['Chest', 'Back', 'Shoulders', 'Arms', 'Legs and glutes', 'Core', 'Cardio and full body', 'Warm up', 'Stretch and breathe'];

/// The library for a place: gym also lists the warm-ups and stretches that
/// work anywhere.
List<Exercise> libraryFor(String place) => place == 'gym'
    ? [...gymExercises, for (final e in exercises) if (e.role != 'main') e]
    : exercises;

String categoryLabel(String c) => fitnessCategories.where((x) => x.id == c).firstOrNull?.label ?? c;

// Checked in order; the first match wins. Includes common Hinglish words.
final _keywords = <(String, RegExp)>[
  ('calm', RegExp(r'stress|anxi|relax|calm|sleep better|tension|tanav')),
  ('posture', RegExp(r'posture|back ?pain|backache|desk|neck|shoulder|slouch|kamar')),
  ('flexibility', RegExp(r'flexib|stretch|yoga|mobility|split|toe|tight|stiff')),
  ('core', RegExp(r'\babs?\b|six ?pack|core|plank|tummy|stomach|pet\b')),
  ('stamina', RegExp(r'stamina|run|jog|\b(?:5|10|21) ?k\b|marathon|cardio|breath|endurance|stairs|football|cricket')),
  ('lose_weight', RegExp(r'lose|weight|fat|slim|belly|kg|kilo|wajan|vajan|motapa|thin|tone')),
  ('strength', RegExp(r'strong|strength|muscle|push ?-?ups?|pull ?-?ups?|bulk|arms?\b|chest|legs?\b|taqat|takat|power')),
];

/// Guesses what the person wants from what they typed.
String? inferGoal(String text) {
  final t = text.toLowerCase();
  for (final (c, re) in _keywords) {
    if (re.hasMatch(t)) return c;
  }
  return null;
}

const _mainCount = {10: 3, 20: 5, 30: 7, 45: 9};

// Gym sets take longer (heavier, with more rest), so fewer exercises fit.
const _gymCount = {10: 3, 20: 4, 30: 5, 45: 7};

class FitnessGoal {
  FitnessGoal.fromRow(Map<String, dynamic> r)
      : id = '${r['id']}',
        goalText = '${r['goal_text'] ?? ''}',
        category = '${r['category']}',
        level = '${r['level']}',
        daysPerWeek = (r['days_per_week'] as num?)?.toInt() ?? 3,
        minutes = (r['minutes'] as num?)?.toInt() ?? 20,
        startDate = '${r['start_date']}',
        endDate = '${r['end_date']}',
        place = r['place'] == 'gym' ? 'gym' : 'home';
  final String id, goalText, category, level, startDate, endDate;
  final int daysPerWeek, minutes;

  /// 'home' or 'gym'.
  final String place;

  static const columns = 'id,goal_text,category,level,days_per_week,minutes,start_date,end_date,place';
}

typedef Item = ({Exercise exercise, Dose dose});

class Session {
  Session(this.date, this.number, this.warmup, this.main, this.rounds, this.cooldown, {this.place = 'home'});
  final String date, place;
  final int number, rounds;
  final List<Item> warmup, main, cooldown;
}

/// Which days of each week (0 = the start day) are workout days, spread evenly.
List<int> weekPattern(int daysPerWeek) {
  final k = daysPerWeek.clamp(1, 7);
  return [for (var i = 0; i < k; i++) (i * 7 / k).round()];
}

/// Every workout date from start to end.
List<String> workoutDates(FitnessGoal g) {
  final days = weekPattern(g.daysPerWeek);
  final out = <String>[];
  var i = 0;
  for (var d = g.startDate; d.compareTo(g.endDate) <= 0; d = addDays(d, 1), i++) {
    if (days.contains(i % 7)) out.add(d);
  }
  return out;
}

bool _fits(Exercise e, String category, String level) => e.levels.contains(level) && e.goals.contains(category);
Item _item(Exercise e, String level) => (exercise: e, dose: e.dose[level]!);

/// The pool of main exercises for a goal and level. At the gym, the gym moves
/// come first, topped up with mat work (planks, stretches) when a goal needs it.
List<Exercise> mainPool(String category, String level, {String place = 'home'}) {
  final gentle = category == 'calm' || category == 'flexibility';
  final home = exercises.where((e) => (e.role == 'main' || (gentle && e.role == 'cooldown')) && _fits(e, category, level)).toList();
  if (place != 'gym') return home;
  final gym = gymExercises.where((e) => e.role == 'main' && _fits(e, category, level)).toList();
  final want = _gymCount[30]!;
  if (gym.length >= want) return gym;
  // Bodyweight moves you'd do on a gym mat, not cardio you'd do at home.
  final mat = home.where((e) => !const ['jumping-jacks', 'high-knees', 'march'].contains(e.id));
  return [...gym, ...mat.take(want - gym.length + 2)];
}

Session _build(FitnessGoal g, int index, String date) {
  final gym = g.place == 'gym';
  final pool = mainPool(g.category, g.level, place: g.place);
  final want = (gym ? _gymCount : _mainCount)[g.minutes] ?? 5;
  final int count = math.min(want, pool.length);
  final int start = pool.isEmpty ? 0 : (index * math.max<int>(1, count ~/ 2)) % pool.length;
  final main = [for (var i = 0; i < count; i++) pool[(start + i) % pool.length]];
  final mainIds = {for (final e in main) e.id};
  final warmups = [
    if (gym) ...gymExercises.where((e) => e.role == 'warmup' && _fits(e, g.category, g.level)),
    ...exercises.where((e) => e.role == 'warmup' && _fits(e, g.category, g.level)),
  ];
  final allCool = exercises.where((e) => e.role == 'cooldown' && _fits(e, g.category, g.level)).toList();
  final unused = allCool.where((e) => !mainIds.contains(e.id)).toList();
  final cool = unused.isNotEmpty ? unused : allCool.where((e) => e.id == 'breathing' || e.id == 'childs-pose').toList();
  List<Exercise> pick(List<Exercise> l, int n) => [for (var i = 0; i < math.min(n, l.length); i++) l[(index + i) % l.length]];
  // At the gym, always start on the treadmill, then add a mobility move.
  List<Exercise> warm(int n) => gym ? warmups.take(n).toList() : pick(warmups, n);
  return Session(
    date,
    index + 1,
    [for (final e in warm(g.minutes >= 30 ? 2 : 1)) _item(e, g.level)],
    [for (final e in main) _item(e, g.level)],
    // Gym work is straight sets; home circuits go round again to fill the time.
    gym || count == 0 ? 1 : (want / count).round().clamp(1, 3),
    [for (final e in pick(cool, g.minutes >= 30 ? 2 : 1)) _item(e, g.level)],
    place: g.place,
  );
}

List<Session> buildPlan(FitnessGoal g) => [for (final (i, d) in workoutDates(g).indexed) _build(g, i, d)];

Session? sessionFor(FitnessGoal g, String date) {
  final i = workoutDates(g).indexOf(date);
  return i < 0 ? null : _build(g, i, date);
}

Session? nextSession(FitnessGoal g, String from) {
  final dates = workoutDates(g);
  final i = dates.indexWhere((d) => d.compareTo(from) >= 0);
  return i < 0 ? null : _build(g, i, dates[i]);
}

/// "3 × 12", "3 × 30 s", "2 × 10 each side".
String formatDose(Dose d) => '${d.sets} × ${d.reps != null ? '${d.reps}' : '${d.seconds} s'}${d.perSide ? ' each side' : ''}';
