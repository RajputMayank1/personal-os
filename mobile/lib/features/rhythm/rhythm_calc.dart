import '../../core/dates.dart';

/// What counts as one thing you did: a habit ticked, a check-in, a focus
/// session or a money entry. Timed ones also land on the hours grid.
enum RhythmKind { habit, checkin, focus, money }

class RhythmEvent {
  const RhythmEvent(this.kind, this.date, [this.at]);
  final RhythmKind kind;
  final String date;

  /// Local time it happened, when known (habit ticks, focus sessions).
  final DateTime? at;
}

const rhythmKindLabel = {RhythmKind.habit: 'Habits', RhythmKind.checkin: 'Check-ins', RhythmKind.focus: 'Focus sessions', RhythmKind.money: 'Money entries'};

const _weekdays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

/// Your rhythm: the last 7 days against the 7 before, what they were made of,
/// and when in the week you tend to get things done.
class Rhythm {
  Rhythm._({required this.days, required this.thisWeek, required this.lastWeek, required this.byKind, required this.lastByKind, required this.hours});

  /// The last seven dates, oldest first, ending today.
  final List<String> days;
  final List<int> thisWeek;

  /// The same weekdays one week earlier.
  final List<int> lastWeek;
  final Map<RhythmKind, int> byKind;
  final Map<RhythmKind, int> lastByKind;

  /// [weekday 0 = Sunday][hour 0–23], counted over the last four weeks.
  final List<List<int>> hours;

  int get total => thisWeek.fold(0, (a, b) => a + b);
  int get lastTotal => lastWeek.fold(0, (a, b) => a + b);

  /// Whole-number change against last week, or null when last week was empty.
  int? get deltaPct => lastTotal == 0 ? null : ((total - lastTotal) * 100 / lastTotal).round();

  double get dailyAverage => total / 7;

  /// The busiest day of the last seven, or null when nothing happened.
  String? get bestDay {
    if (total == 0) return null;
    var best = 0;
    for (var i = 1; i < 7; i++) {
      if (thisWeek[i] > thisWeek[best]) best = i;
    }
    return _weekdays[weekdayBit(days[best])];
  }

  /// "Wednesdays, 2–4 pm": the busiest weekday and two-hour block on the grid.
  String? get peak {
    var bd = -1, bh = -1, bv = 0;
    for (var d = 0; d < 7; d++) {
      for (var h = 0; h < 24; h += 2) {
        final v = hours[d][h] + hours[d][h + 1];
        if (v > bv) {
          bv = v;
          bd = d;
          bh = h;
        }
      }
    }
    if (bd < 0) return null;
    String t(int h) => h == 0 || h == 24
        ? '12 am'
        : h == 12
        ? '12 pm'
        : h < 12
        ? '$h am'
        : '${h - 12} pm';
    final end = t(bh + 2), start = t(bh);
    final sameHalf = start.endsWith(end.substring(end.length - 2));
    return '${_weekdays[bd]}s, ${sameHalf ? start.substring(0, start.length - 3) : start}–$end';
  }

  static Rhythm from(List<RhythmEvent> events, String today) {
    final days = [for (var i = 6; i >= 0; i--) addDays(today, -i)];
    final before = [for (final d in days) addDays(d, -7)];
    final idx = {for (final (i, d) in days.indexed) d: i};
    final idxBefore = {for (final (i, d) in before.indexed) d: i};
    final thisWeek = List.filled(7, 0), lastWeek = List.filled(7, 0);
    final byKind = {for (final k in RhythmKind.values) k: 0};
    final lastByKind = {for (final k in RhythmKind.values) k: 0};
    final hours = List.generate(7, (_) => List.filled(24, 0));
    final gridFrom = addDays(today, -27);
    for (final e in events) {
      if (idx[e.date] case final i?) {
        thisWeek[i]++;
        byKind[e.kind] = byKind[e.kind]! + 1;
      } else if (idxBefore[e.date] case final i?) {
        lastWeek[i]++;
        lastByKind[e.kind] = lastByKind[e.kind]! + 1;
      }
      final at = e.at;
      if (at != null && e.date.compareTo(gridFrom) >= 0 && e.date.compareTo(today) <= 0) {
        hours[at.weekday % 7][at.hour]++;
      }
    }
    return Rhythm._(days: days, thisWeek: thisWeek, lastWeek: lastWeek, byKind: byKind, lastByKind: lastByKind, hours: hours);
  }
}
