import '../../core/dates.dart';
import '../../data/models.dart';

/// Everything a weekly review or monthly report shows for one period.
class PeriodStats {
  PeriodStats({
    required this.days,
    required this.checkins,
    required this.mood,
    required this.energy,
    required this.sleepH,
    required this.steps,
    required this.habitRate,
    required this.spent,
    required this.earned,
    required this.deepH,
    required this.byCategory,
    required this.habitRates,
    required this.best,
    required this.worst,
    required this.wins,
  });
  final int days;
  final int checkins;
  final double? mood, energy, sleepH, steps, habitRate;
  final num spent, earned;
  final double deepH;
  final Map<String, num> byCategory;
  final Map<String, double> habitRates; // habit id → share of due days done
  final DailyEntry? best, worst;
  final List<(String, String)> wins; // date, text
}

double? _avg(Iterable<num?> xs) {
  final v = xs.whereType<num>().toList();
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

PeriodStats periodStats({
  required String from,
  required String to,
  required List<DailyEntry> entries,
  required List<Habit> habits,
  required List<HabitLog> logs,
  required List<Txn> txns,
  required List<TimeEntry> time,
}) {
  final inRange = entries.where((e) => e.date.compareTo(from) >= 0 && e.date.compareTo(to) <= 0).toList();
  final days = parseIso(to).difference(parseIso(from)).inDays + 1;
  final done = {for (final l in logs) if (l.status == 'done' && l.date.compareTo(from) >= 0 && l.date.compareTo(to) <= 0) '${l.habitId}|${l.date}'};
  var due = 0, hit = 0;
  final rates = <String, double>{};
  for (final h in habits) {
    var hd = 0, hh = 0;
    for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
      if (!h.isDue(d, weekdayBit(d))) continue;
      hd++;
      if (done.contains('${h.id}|$d')) hh++;
    }
    if (hd > 0) rates[h.id] = hh / hd;
    due += hd;
    hit += hh;
  }
  final spentTx = txns.where((t) => t.type == 'expense' && t.date.compareTo(from) >= 0 && t.date.compareTo(to) <= 0);
  final byCat = <String, num>{};
  for (final t in spentTx) {
    byCat[t.category ?? 'Other'] = (byCat[t.category ?? 'Other'] ?? 0) + t.amount;
  }
  final rated = inRange.where((e) => e.rating('mood') != null).toList()..sort((a, b) => a.rating('mood')!.compareTo(b.rating('mood')!));
  DateTime local(String iso) => parseIso(iso).let((d) => DateTime(d.year, d.month, d.day));
  final fromDt = local(from), toDt = local(addDays(to, 1));
  return PeriodStats(
    days: days,
    checkins: inRange.where((e) => e.hasCheckin).length,
    mood: _avg(inRange.map((e) => e.rating('mood'))),
    energy: _avg(inRange.map((e) => e.rating('energy'))),
    sleepH: _avg(inRange.map((e) => e.sleepMin)).let((m) => m == null ? null : m / 60),
    steps: _avg(inRange.map((e) => e.steps)),
    habitRate: due == 0 ? null : hit / due,
    spent: spentTx.fold<num>(0, (s, t) => s + t.amount),
    earned: txns.where((t) => t.type == 'income' && t.date.compareTo(from) >= 0 && t.date.compareTo(to) <= 0).fold<num>(0, (s, t) => s + t.amount),
    deepH: time.where((t) => t.deep && !t.startedAt.isBefore(fromDt) && t.startedAt.isBefore(toDt)).fold<int>(0, (s, t) => s + t.minutes) / 60,
    byCategory: Map.fromEntries(byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value))),
    habitRates: rates,
    best: rated.isEmpty ? null : rated.last,
    worst: rated.length < 2 ? null : rated.first,
    wins: [for (final e in inRange.reversed) if ((e.text('went_well') ?? '').isNotEmpty) (e.date, e.text('went_well')!)],
  );
}

/// One plain sentence about the period, from the biggest change.
String digest(PeriodStats now, PeriodStats before) {
  final parts = <String>[];
  if (now.habitRate != null) parts.add('${(now.habitRate! * 100).round()}% of habits done');
  if (now.mood != null && before.mood != null && (now.mood! - before.mood!).abs() >= 0.3) {
    parts.add('mood ${now.mood! > before.mood! ? 'up' : 'down'} ${(now.mood! - before.mood!).abs().toStringAsFixed(1)}');
  }
  if (now.deepH >= 1) parts.add('${now.deepH.toStringAsFixed(1)} h of deep work');
  if (before.spent > 0 && now.spent > 0) {
    final ch = (now.spent - before.spent) / before.spent;
    if (ch.abs() >= 0.15) parts.add('spending ${ch > 0 ? 'up' : 'down'} ${(ch.abs() * 100).round()}%');
  }
  if (parts.isEmpty) return '';
  final s = parts.join(', ');
  return '${s[0].toUpperCase()}${s.substring(1)}.';
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
