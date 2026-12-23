import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/dates.dart';
import '../../core/prefs.dart';
import '../../core/ui.dart' show asNum, asNumOrNull;
import '../../data/api.dart';
import '../../data/models.dart';
import 'futures_calc.dart';

/// Reads the eight weeks before the fork (and everything since) and works out
/// what you could change. The fork is today, or the day you chose your future.
Future<FuturesData> loadFutures({ChosenFuture? chosen}) async {
  final today = todayIso();
  final origin = chosen?.on ?? today;
  final from = addDays(origin, -futuresWindow);
  final last = addDays(today, -1); // today isn't over yet
  final before = addDays(origin, -1);
  final api = Api.instance, rows = Rows.instance;

  final must = await Future.wait([api.entries(from, last), api.transactions(from, today), api.timeEntries(parseIso(from)), api.profile()]);
  // These only add detail, so the page still works without them.
  Future<List<Map<String, dynamic>>> opt(Future<List<Map<String, dynamic>>> f) => f.catchError((Object _) => <Map<String, dynamic>>[]);
  final more = await Future.wait([
    opt(rows.list('reading_logs', gteColumn: 'log_date', gteValue: from)),
    opt(rows.list('workout_logs', gteColumn: 'done_on', gteValue: from)),
    opt(rows.list('synced_workouts', gteColumn: 'done_on', gteValue: from)),
    opt(rows.list('books')),
    opt(rows.list('savings_goals')),
  ]);
  final habits = await api.habits().catchError((Object _) => <Habit>[]);

  final entries = must[0] as List<DailyEntry>;
  final currency = (must[3] as Profile).currency;
  final sleep = <String, num>{}, steps = <String, num>{}, mood = <String, num>{};
  final wakes = <int>[];
  for (final e in entries) {
    final s = e.sleepMin;
    if (s != null && s > 0) sleep[e.date] = s;
    if ((e.steps ?? 0) > 0) steps[e.date] = e.steps!;
    final m = e.rating('mood');
    if (m != null) mood[e.date] = m;
    final w = e.text('wake_time');
    if (w != null && w.length >= 5) wakes.add(int.parse(w.substring(0, 2)) * 60 + int.parse(w.substring(3, 5)));
  }
  wakes.sort();

  void add(Map<String, num> m, String day, num v) {
    if (day.compareTo(from) >= 0 && day.compareTo(last) <= 0) m[day] = (m[day] ?? 0) + v;
  }

  final focus = <String, num>{}, pages = <String, num>{}, spend = <String, num>{}, workouts = <String, num>{};
  for (final t in must[2] as List<TimeEntry>) {
    if (t.endedAt != null && t.deep) add(focus, isoDate(t.startedAt), t.minutes);
  }
  for (final t in must[1] as List<Txn>) {
    // Every entry marks a day you were tracking money; only extras count towards the amount.
    add(spend, t.date, t.type == 'expense' && !fixedCosts.contains(t.category) ? t.amount : 0);
  }
  for (final r in more[0]) {
    add(pages, '${r['log_date']}', asNum(r['pages']));
  }
  for (final r in [...more[1], ...more[2]]) {
    final d = '${r['done_on']}';
    // The plan and a synced run on the same day are one workout.
    if (!workouts.containsKey(d)) add(workouts, d, 1);
  }

  final daily = <LeverId, Map<String, num>>{
    LeverId.sleep: sleep,
    LeverId.steps: steps,
    // No entry on these days means it didn't happen.
    LeverId.workouts: withZeros(workouts, last),
    LeverId.focus: withZeros(focus, last),
    LeverId.pages: withZeros(pages, last),
    LeverId.spend: withZeros(spend, last),
  };
  Map<String, num> part(LeverId id, String a, String b) => {for (final e in daily[id]!.entries) if (e.key.compareTo(a) >= 0 && e.key.compareTo(b) <= 0) e.key: e.value};

  final on = [for (final l in levers) if (Prefs.shows(l.module)) l];
  final ready = [for (final l in on) ?Lever.from(l.id, part(l.id, from, before), was: chosen?.from[l.id])];
  final reading = more[3].where((b) => b['status'] == 'reading' && asNumOrNull(b['total_pages']) != null).firstOrNull;
  final sizes = [for (final b in more[3]) if (asNumOrNull(b['total_pages']) case final num n when n >= 50) n];

  return FuturesData(
    origin: origin,
    today: today,
    levers: ready,
    since: {for (final l in on) l.id: part(l.id, origin, last)},
    mood: mood,
    wakeMin: wakes.isEmpty ? null : wakes[wakes.length ~/ 2],
    book: reading == null ? null : ReadingBook('${reading['title']}', (asNum(reading['total_pages']) - asNum(reading['current_page'])).round()),
    pagesPerBook: sizes.isEmpty ? 300 : (sizes.reduce((a, b) => a + b) / sizes.length).round(),
    savings: [
      for (final g in more[4])
        if (g['done_at'] == null && asNum(g['target_amount']) > asNum(g['saved_amount']))
          SavingsTarget('${g['name']}', (g['emoji'] as String?) ?? '🎯', asNum(g['target_amount']) - asNum(g['saved_amount'])),
    ],
    currency: currency,
    missing: [for (final l in on) if (!ready.any((r) => r.id == l.id)) l],
    habits: habits,
  );
}

/// The future you chose, kept on this phone for each account.
class FutureStore {
  FutureStore._();
  static String get _key => 'future_chosen_${Rows.instance.uid}';
  static String get _hiddenKey => 'future_invite_hidden_${Rows.instance.uid}';

  static Future<ChosenFuture?> chosen() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      return raw == null ? null : ChosenFuture.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(ChosenFuture c) async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(c.toJson()));
  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);

  static Future<bool> inviteHidden() async => (await SharedPreferences.getInstance()).getBool(_hiddenKey) ?? false;
  static Future<void> hideInvite() async => (await SharedPreferences.getInstance()).setBool(_hiddenKey, true);
}
