// Two futures: where you end up if nothing changes, next to where you end up
// if you change a few things. Plain arithmetic on your own last eight weeks
// (a daily average times the days left), never a guess about things you
// haven't logged. Pure and unit tested.
import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../patterns/patterns.dart' show Comparison, compareGroups, formatDuration, meanOf, variance;

/// Eight whole weeks, so every weekday counts the same number of times.
const futuresWindow = 56;

/// Days needed before a daily average means anything.
const futuresMinDays = 7;

/// Metres in a step, for turning steps into a distance. Everyone's differs, so
/// distances are always shown as "about".
const _stride = 0.75;

/// Fixed costs aren't something you choose day to day, so "extras" leaves them out.
const fixedCosts = {'Rent', 'Bills', 'Education', 'Health', 'Family'};

enum LeverId { sleep, steps, workouts, focus, pages, spend }

class LeverInfo {
  const LeverInfo(this.id, this.emoji, this.label, this.module, this.needs, {this.better = 1});
  final LeverId id;
  final String emoji, label, module;

  /// What to log to switch this one on.
  final String needs;

  /// 1 when more is better, -1 when less is (spending).
  final int better;
}

const levers = [
  LeverInfo(LeverId.sleep, '😴', 'Sleep', 'health', 'bed and wake times'),
  LeverInfo(LeverId.steps, '👟', 'Steps', 'health', 'steps'),
  LeverInfo(LeverId.workouts, '🏋️', 'Workouts', 'health', 'workouts'),
  LeverInfo(LeverId.focus, '🧠', 'Focus time', 'focus', 'focus sessions'),
  LeverInfo(LeverId.pages, '📖', 'Reading', 'learn', 'pages you read'),
  LeverInfo(LeverId.spend, '💸', 'Spending on extras', 'money', 'what you spend', better: -1),
];

/// One thing you could change, with how it has gone lately.
class Lever {
  Lever._(this.info, this.now, this.daily, this.sd, this.min, this.max, this.step);
  final LeverInfo info;

  /// Your average: a day's minutes, steps, pages or money, or workouts a week.
  final double now;

  /// The days behind the average.
  final Map<String, num> daily;

  /// How much single days swing around the average.
  final double sd;
  final double min, max, step;

  LeverId get id => info.id;

  /// A setting as an amount a day.
  double perDay(double v) => id == LeverId.workouts ? v / 7 : v;

  /// Snaps to a round number, but leaves "as I am now" exactly where it is.
  double snap(double v) => (v - now).abs() < step / 2 ? now : ((v / step).round() * step).clamp(min, max).toDouble();

  /// How much better than now a day is at [v]; negative when it's worse.
  double gainPerDay(double v) => (perDay(v) - perDay(now)) * info.better;

  /// Null when there isn't enough to go on.
  /// [was] keeps the average you started from, once you've chosen a future.
  static Lever? from(LeverId id, Map<String, num> daily, {double? was}) {
    if (daily.length < futuresMinDays) return null;
    final info = levers.firstWhere((l) => l.id == id);
    final xs = daily.values.toList();
    final mean = meanOf(xs), sd = math.sqrt(variance(xs));
    if (id != LeverId.sleep && mean <= 0) return null;
    final now = was ?? (id == LeverId.workouts ? mean * 7 : mean);
    final (double lo, double hi, double step) = switch (id) {
      LeverId.sleep => (300, 570, 15),
      LeverId.steps => (1000, 20000, 250),
      LeverId.workouts => (0, 7, 1),
      LeverId.focus => (0, 360, 5),
      LeverId.pages => (0, 80, 1),
      LeverId.spend => (0, _nice(now * 2), _nice(now / 20)),
    };
    return Lever._(info, now, daily, sd, math.min(lo, now), math.max(hi, now), step);
  }
}

/// The nearest 1, 2 or 5 times a power of ten at or above [v].
double _nice(double v) {
  if (v <= 1) return 1;
  final p = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
  for (final m in const [1, 2, 5, 10]) {
    if (m * p >= v - 1e-9) return m * p;
  }
  return 10 * p;
}

/// Fills in the days between the first entry and [to] with zero: for things
/// where a day without an entry is a day you didn't do it.
Map<String, num> withZeros(Map<String, num> logged, String to) {
  if (logged.isEmpty) return const {};
  final first = logged.keys.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
  return {for (var d = first; d.compareTo(to) <= 0; d = addDays(d, 1)) d: logged[d] ?? 0};
}

class ReadingBook {
  const ReadingBook(this.title, this.pagesLeft);
  final String title;
  final int pagesLeft;
}

class SavingsTarget {
  const SavingsTarget(this.name, this.emoji, this.left);
  final String name, emoji;
  final num left;
}

/// Everything the two futures are worked out from.
class FuturesData {
  FuturesData({
    required this.origin,
    required this.today,
    required this.levers,
    this.since = const {},
    this.mood = const {},
    this.wakeMin,
    this.book,
    this.pagesPerBook = 300,
    this.savings = const [],
    this.currency = 'INR',
    this.missing = const [],
    this.habits = const [],
  });

  /// The day the road forks: today, or the day you chose your future.
  final String origin;
  final String today;
  final List<Lever> levers;

  /// What you've done from [origin] to yesterday, by lever.
  final Map<LeverId, Map<String, num>> since;
  final Map<String, num> mood;

  /// The usual time you wake up, in minutes after midnight.
  final int? wakeMin;
  final ReadingBook? book;
  final int pagesPerBook;
  final List<SavingsTarget> savings;
  final String currency;

  /// Things you could change if you logged a little more.
  final List<LeverInfo> missing;
  final List<Habit> habits;

  Lever? lever(LeverId id) => levers.where((l) => l.id == id).firstOrNull;
  String money(num n) => formatMoney(n.round(), currency);
}

typedef Targets = Map<LeverId, double>;

/// The levers moved off "as I am now", keeping only the ones that improve things when asked.
List<Lever> changed(FuturesData d, Targets t, {bool betterOnly = false}) =>
    [for (final l in d.levers) if (t[l.id] != null && (betterOnly ? l.gainPerDay(t[l.id]!) > 1e-9 : l.gainPerDay(t[l.id]!).abs() > 1e-9)) l];

int daysBetween(String a, String b) => parseIso(b).difference(parseIso(a)).inDays;

// ------------------------------------------------------------------ presets

class FuturePreset {
  const FuturePreset(this.id, this.label, this.moves);
  final String id, label;
  final Map<LeverId, double Function(double now)> moves;

  Targets apply(FuturesData d) => {for (final l in d.levers) l.id: moves[l.id] == null ? l.now : l.snap(moves[l.id]!(l.now).clamp(l.min, l.max))};
}

double _atLeast(double now, double plus, double target) => math.max(now + plus, math.min(target, now + 2 * plus));

final futurePresets = <FuturePreset>[
  FuturePreset('little', 'A little better', {
    // Nobody needs more than 8 and a half hours to be "better".
    LeverId.sleep: (n) => n >= 510 ? n : math.min(510, n + 30),
    LeverId.steps: (n) => n + 1500,
    LeverId.focus: (n) => n + 20,
    LeverId.pages: (n) => n + 5,
    LeverId.workouts: (n) => n.round() + 1,
    LeverId.spend: (n) => n * 0.85,
  }),
  FuturePreset('rested', 'Well rested', {LeverId.sleep: (n) => n >= 510 ? n : math.min(510, _atLeast(n, 30, 480)), LeverId.steps: (n) => n + 1000}),
  FuturePreset('fitter', 'Fitter', {LeverId.steps: (n) => _atLeast(n, 2000, 10000), LeverId.workouts: (n) => n.round() + 2}),
  FuturePreset('sharper', 'Sharper', {LeverId.focus: (n) => n + 45, LeverId.pages: (n) => n + 10}),
  FuturePreset('richer', 'Richer', {LeverId.spend: (n) => n * 0.7}),
  FuturePreset('slide', 'If I let it slide', {
    LeverId.sleep: (n) => n - 45,
    LeverId.steps: (n) => n * 0.7,
    LeverId.focus: (n) => n * 0.5,
    LeverId.pages: (n) => n * 0.4,
    LeverId.workouts: (n) => math.max(0, n.round() - 1),
    LeverId.spend: (n) => n * 1.25,
  }),
];

// ----------------------------------------------------------------- horizons

/// How far ahead you can look: (label, date).
List<(String, String)> horizons(String today) {
  final d = parseIso(today);
  // From July on, "the end of the year" is too close to be a future.
  final year = d.month >= 7 ? d.year + 1 : d.year;
  return [
    ('3 months', isoDate(DateTime.utc(d.year, d.month + 3, d.day))),
    ('6 months', isoDate(DateTime.utc(d.year, d.month + 6, d.day))),
    ('End of $year', '$year-12-31'),
    ('5 years', isoDate(DateTime.utc(d.year + 5, d.month, d.day))),
  ];
}

// -------------------------------------------------------------------- words

final _int = NumberFormat.decimalPattern('en_IN');
String count(num n) => _int.format(n.round());

/// "6h 58m a night", "7,240 steps a day", "2.5 a week".
String paceText(FuturesData d, LeverId id, double v) => switch (id) {
      LeverId.sleep => '${formatDuration(v.round())} a night',
      LeverId.steps => '${count(v)} a day',
      LeverId.workouts => '${v == v.roundToDouble() ? v.round() : v.toStringAsFixed(1)} a week',
      LeverId.focus => '${v < 60 ? '${v.round()} min' : formatDuration(v.round())} a day',
      LeverId.pages => '${count(v)} ${v.round() == 1 ? 'page' : 'pages'} a day',
      LeverId.spend => '${d.money(v)} a day',
    };

double _km(num steps) => steps * _stride / 1000;

/// What a pace adds up to over [days].
String totalText(FuturesData d, Lever l, double v, int days) {
  final n = l.perDay(v) * days;
  return switch (l.id) {
    LeverId.sleep => '${count(n / 60)} h',
    LeverId.steps => '${count(_km(n))} km',
    LeverId.workouts => count(n),
    LeverId.focus => '${count(n / 60)} h',
    LeverId.pages => '${count(n)} pages',
    LeverId.spend => d.money(n),
  };
}

/// What a total is of: "slept", "walked", "spent on extras".
String totalLabel(LeverId id) => switch (id) {
      LeverId.sleep => 'Hours slept',
      LeverId.steps => 'Walked, about',
      LeverId.workouts => 'Workouts',
      LeverId.focus => 'Focused work',
      LeverId.pages => 'Pages read',
      LeverId.spend => 'Spent on extras',
    };

/// The difference after [days], in words: "+289 h of sleep", "₹45,000 kept".
String gainText(FuturesData d, Lever l, double v, num days) {
  final g = l.gainPerDay(v) * days;
  final a = g.abs();
  final sign = g >= 0 ? '+' : '−';
  return switch (l.id) {
    LeverId.sleep => '$sign${count(a / 60)} h of sleep',
    LeverId.steps => '$sign${count(_km(a))} km',
    LeverId.workouts => '$sign${count(a)} ${a.round() == 1 ? 'workout' : 'workouts'}',
    LeverId.focus => '$sign${count(a / 60)} h of focus',
    LeverId.pages => '$sign${count(a)} pages',
    LeverId.spend => '${d.money(a)} ${g >= 0 ? 'kept' : 'more spent'}',
  };
}

/// The same difference as something you can picture, or null.
String? pictureText(FuturesData d, Lever l, double v, int days) {
  final g = l.gainPerDay(v) * days;
  final a = g.abs();
  final more = g >= 0 ? 'more' : 'fewer';
  String? n(double x, String one, String many) => x < 1 ? null : 'about ${count(x)} ${x.round() == 1 ? one : many}';
  return switch (l.id) {
    LeverId.sleep => n(a / 480, '$more full night', '$more full nights'),
    LeverId.steps => n(_km(a) / 42.195, 'marathon $more', '${g >= 0 ? 'extra' : 'fewer'} marathons, on foot'),
    LeverId.focus => n(a / 480, '$more 8-hour work day', '$more 8-hour work days'),
    LeverId.pages => n(a / d.pagesPerBook, '$more book', '$more books'),
    LeverId.workouts || LeverId.spend => null,
  };
}

/// Days until the change is bigger than your normal ups and downs (twice the
/// swing a random run of days would give). Null when nothing changed.
int? daysToShow(Lever l, double v) {
  final g = l.gainPerDay(v).abs();
  if (g < 1e-9) return null;
  return math.max(7, (4 * l.sd * l.sd / (g * g)).ceil());
}

// --------------------------------------------------------------- milestones

class Milestone {
  const Milestone({required this.lever, required this.emoji, required this.text, required this.day, this.nowDay, this.onlyHere = false});
  final LeverId lever;
  final String emoji, text;

  /// Days from the fork on the changed road, and on the road you're on now.
  final int day;
  final int? nowDay;

  /// True when the change itself is what pays for it.
  final bool onlyHere;

  /// Days sooner than you'd get there now; negative is later.
  int? get sooner => nowDay == null ? null : nowDay! - day;
}

int? _reach(double perDay, num amount) => perDay <= 1e-9 ? null : math.max(1, (amount / perDay - 1e-9).ceil());

const _walks = [
  (500, '500 km on foot'),
  (1000, '1,000 km on foot'),
  (1400, 'As far as Mumbai to Delhi, on foot'),
  (3200, 'The length of India, on foot'),
  (6400, 'The length of India and back, on foot'),
];

/// What happens on the way, in date order, within [days] of the fork.
List<Milestone> milestones(FuturesData d, Targets t, int days) {
  final out = <Milestone>[];
  for (final l in changed(d, t)) {
    final to = l.perDay(t[l.id]!), now = l.perDay(l.now);
    void mark(String emoji, String text, num amount) {
      final day = _reach(to, amount);
      if (day != null && day <= days) out.add(Milestone(lever: l.id, emoji: emoji, text: text, day: day, nowDay: _reach(now, amount)));
    }

    switch (l.id) {
      case LeverId.steps:
        for (final (km, text) in _walks) {
          mark('👟', text, km * 1000 / _stride);
        }
      case LeverId.pages:
        final b = d.book;
        if (b != null && b.pagesLeft > 0) mark('📖', 'You finish ${b.title}', b.pagesLeft);
        for (final n in const [5, 10, 25, 50, 100]) {
          mark('📚', '$n books read', n * d.pagesPerBook);
        }
      case LeverId.focus:
        for (final h in const [100, 250, 500, 1000, 2000]) {
          mark('🧠', '${count(h)} hours of focused work', h * 60);
        }
      case LeverId.workouts:
        for (final n in const [50, 100, 250, 500]) {
          mark('🏋️', '$n workouts', n);
        }
      case LeverId.sleep:
        final g = l.gainPerDay(t[l.id]!);
        final day = _reach(g, 7 * 24 * 60);
        if (day != null && day <= days) out.add(Milestone(lever: l.id, emoji: '😴', text: 'A whole extra week of sleep', day: day, onlyHere: true));
      case LeverId.spend:
        // Only the money the change keeps, one goal after another, smallest first.
        final g = l.gainPerDay(t[l.id]!);
        num need = 0;
        for (final s in [...d.savings]..sort((a, b) => a.left.compareTo(b.left))) {
          need += s.left;
          final day = _reach(g, need);
          if (day != null && day <= days) out.add(Milestone(lever: l.id, emoji: s.emoji, text: '${s.name} paid for by the difference alone', day: day, onlyHere: true));
        }
    }
  }
  return out..sort((a, b) => a.day.compareTo(b.day));
}

/// The few worth listing: at most [perLever] each, the nearest first, so one
/// thing can't fill the list.
List<Milestone> highlights(List<Milestone> all, {int perLever = 2, int max = 7}) {
  final seen = <LeverId, int>{};
  return [for (final m in all) if ((seen[m.lever] = (seen[m.lever] ?? 0) + 1) <= perLever) m].take(max).toList();
}

// ------------------------------------------------------ days already like this

/// The days in the last eight weeks that already looked like the future picked.
class LivedDays {
  const LivedDays({required this.days, required this.of, this.closest, this.closestMet = 0, this.wanted = 0, this.mood});

  /// Matching days, oldest first.
  final List<String> days;

  /// Days with everything logged.
  final int of;

  /// When none matched: the day that came nearest, and how many changes it had.
  final String? closest;
  final int closestMet, wanted;

  /// Mood on those days against the rest, when there's enough of both.
  final Comparison? mood;

  /// "up", "down" or "same" when mood can be compared, else null.
  String? get moodSays => mood == null
      ? null
      : mood!.p < 0.05 && mood!.diff.abs() >= 0.3
          ? (mood!.diff > 0 ? 'up' : 'down')
          : 'same';
}

LivedDays livedDays(FuturesData d, Targets t) {
  final want = changed(d, t, betterOnly: true);
  if (want.isEmpty) return const LivedDays(days: [], of: 0);
  bool met(Lever l, String day) {
    final x = l.daily[day]!;
    // A workout day is a day with a workout, however many a week you want.
    if (l.id == LeverId.workouts) return x > 0;
    return (x - l.perDay(t[l.id]!)) * l.info.better >= -1e-9;
  }

  final all = [for (final day in want.first.daily.keys) if (want.every((l) => l.daily.containsKey(day))) day]..sort();
  final hit = <String>[], rest = <String>[];
  String? closest;
  var best = 0;
  for (final day in all) {
    final n = want.where((l) => met(l, day)).length;
    (n == want.length ? hit : rest).add(day);
    if (n > 0 && n >= best) {
      best = n;
      closest = day;
    }
  }
  List<num> moods(List<String> ds) => [for (final x in ds) ?d.mood[x]];
  return LivedDays(
    days: hit,
    of: all.length,
    closest: hit.isEmpty ? closest : null,
    closestMet: best,
    wanted: want.length,
    mood: compareGroups(moods(hit), moods(rest)),
  );
}

// -------------------------------------------------------- the future you chose

class ChosenFuture {
  const ChosenFuture({required this.on, required this.until, required this.from, required this.to});
  final String on, until;
  final Targets from, to;

  Map<String, dynamic> toJson() => {
        'on': on,
        'until': until,
        'from': {for (final e in from.entries) e.key.name: e.value},
        'to': {for (final e in to.entries) e.key.name: e.value},
      };

  static ChosenFuture? fromJson(Object? j) {
    if (j is! Map || j['on'] is! String || j['until'] is! String) return null;
    Targets read(Object? m) => {
          if (m is Map)
            for (final l in LeverId.values)
              if (m[l.name] is num) l: (m[l.name] as num).toDouble(),
        };
    final to = read(j['to']);
    return to.isEmpty ? null : ChosenFuture(on: j['on'] as String, until: j['until'] as String, from: read(j['from']), to: to);
  }
}

class LeverProgress {
  const LeverProgress(this.id, this.from, this.to, this.actual, this.days);
  final LeverId id;
  final double from, to;

  /// The average since you chose, or null with under three days logged.
  final double? actual;
  final int days;

  /// 0 = still where you were, 1 = living the future you chose.
  double? get share => actual == null || to == from ? null : ((actual! - from) / (to - from)).clamp(0.0, 1.0);
}

class FutureProgress {
  const FutureProgress(this.day, this.total, this.parts);

  /// Which day of the chosen future today is, from 1.
  final int day;
  final int total;
  final List<LeverProgress> parts;

  bool get arrived => day > total;

  /// Which road you're on, across everything you chose to change: 0 to 1.
  double? get share {
    final s = [for (final p in parts) ?p.share];
    return s.isEmpty ? null : meanOf(s);
  }

  String get says {
    final s = share;
    if (s == null) return 'Log three days and you\'ll see which road you\'re on.';
    if (s >= 0.9) return 'You\'re living the future you chose.';
    if (s >= 0.6) return 'You\'re closer to the future you chose.';
    if (s >= 0.4) return 'You\'re halfway between the two roads.';
    if (s > 0.1) return 'You\'ve left the old road, but only just.';
    return 'You\'re still on the old road. Today can change that.';
  }
}

FutureProgress progressOf(ChosenFuture c, Map<LeverId, Map<String, num>> since, String today) {
  final total = daysBetween(c.on, c.until);
  return FutureProgress(daysBetween(c.on, today) + 1, total, [
    for (final e in c.to.entries)
      if (c.from[e.key] != null)
        () {
          final xs = (since[e.key] ?? const <String, num>{}).values.toList();
          final avg = xs.length < 3 ? null : meanOf(xs) * (e.key == LeverId.workouts ? 7 : 1);
          return LeverProgress(e.key, c.from[e.key]!, e.value, avg, xs.length);
        }(),
  ]);
}

// ------------------------------------------------------------- habits, letter

/// The habit that gets you onto the new road, or null when a lever got worse.
Habit? habitFor(FuturesData d, Lever l, double v, String today) {
  if (l.gainPerDay(v) <= 1e-9) return null;
  Habit h(String name, String emoji, {String time = 'any', num? goal, String? unit, String? auto, int? perWeek, String color = 'amber'}) =>
      Habit(id: '', name: name, emoji: emoji, startDate: today, timeOfDay: time, goalValue: goal, goalUnit: unit, autoFrom: auto, perWeek: perWeek, color: color);
  final n = v.round();
  switch (l.id) {
    case LeverId.sleep:
      final wake = d.wakeMin;
      if (wake == null) return h('Sleep ${formatDuration(n)}', '😴', time: 'evening', color: 'violet');
      // To the nearest five minutes.
      final bed = (((wake - n) % 1440 + 1440) % 1440 / 5).floor() * 5;
      final hour = bed ~/ 60, m = (bed % 60).toString().padLeft(2, '0');
      return h('In bed by ${hour % 12 == 0 ? 12 : hour % 12}:$m ${hour < 12 ? 'am' : 'pm'}', '😴', time: 'evening', color: 'violet');
    case LeverId.steps:
      return h('Walk ${count(n)} steps', '👟', goal: n, unit: 'steps', auto: 'steps', color: 'green');
    case LeverId.workouts:
      // The app's weekly habits go up to 6; 7 is simply every day.
      return n >= 7 ? h('Work out every day', '🏋️', auto: 'workout', color: 'rose') : h('Work out $n× a week', '🏋️', perWeek: math.max(1, n), auto: 'workout', color: 'rose');
    case LeverId.focus:
      return h('Focus for ${n < 60 ? '$n min' : formatDuration(n)}', '🧠', goal: n, unit: 'min', auto: 'focus', color: 'sky');
    case LeverId.pages:
      return h('Read $n ${n == 1 ? 'page' : 'pages'}', '📖', time: 'evening', goal: n, unit: 'pages', auto: 'reading', color: 'amber');
    case LeverId.spend:
      return h('Keep extras under ${d.money(v)}', '💸', time: 'evening', color: 'teal');
  }
}

String dayMonthYear(String iso) {
  final x = parseIso(iso);
  return '${x.day} ${monthNames[x.month - 1]} ${x.year}';
}

String _was(FuturesData d, LeverId id, double from, double to) {
  final a = paceText(d, id, from), b = paceText(d, id, to);
  return switch (id) {
    LeverId.sleep => 'sleeping $b instead of $a',
    LeverId.steps => 'walking ${b.replaceFirst(' a day', ' steps a day')} instead of ${a.replaceFirst(' a day', '')}',
    LeverId.workouts => 'working out $b instead of ${a.replaceFirst(' a week', '')}',
    LeverId.focus => 'focusing for $b instead of ${a.replaceFirst(' a day', '')}',
    LeverId.pages => 'reading $b instead of ${a.replaceFirst(RegExp(r' pages? a day'), '')}',
    LeverId.spend => 'spending $b on extras instead of ${a.replaceFirst(' a day', '')}',
  };
}

String joinWords(List<String> xs) => xs.length < 2 ? xs.join() : '${xs.sublist(0, xs.length - 1).join(', ')} and ${xs.last}';

/// A first draft of the letter that opens on the last day.
String letterDraft(FuturesData d, Targets t, String until) {
  final days = daysBetween(d.today, until);
  final ls = changed(d, t, betterOnly: true);
  return [
    'Hey, it\'s me, on ${dayMonthYear(d.today)}.',
    'Today I looked at two versions of you and picked one. From now on I\'m ${joinWords([for (final l in ls) _was(d, l.id, l.now, t[l.id]!)])}.',
    'If I kept it up, this is what you have today that you wouldn\'t have had: ${joinWords([for (final l in ls) gainText(d, l, t[l.id]!, days).replaceFirst('+', '')])}.',
    'If I didn\'t, that\'s all right too. Open the app, look at the two roads again and pick one from where you are.',
    'I did this for you.',
  ].join('\n\n');
}
