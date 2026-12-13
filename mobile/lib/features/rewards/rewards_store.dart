import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/dates.dart';
import '../../core/prefs.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../habits/habits_store.dart';
import 'rewards_calc.dart';

/// Today's goals, level and this week's badges, as Today and the day summary show them.
class RewardsSnapshot {
  RewardsSnapshot({required this.goals, required this.level, required this.badges, required this.todayXp, required this.playedToday, required this.gameBest, this.tomorrowHabits = 0, this.goalsSet = const Goals(), this.waterMl = 0, this.focus});
  final List<DayGoal> goals;
  final LevelInfo level;
  final List<WeekBadge> badges;
  final int todayXp;
  final bool playedToday;
  final int gameBest;
  final int tomorrowHabits;
  final Goals goalsSet;
  final int waterMl;

  /// Tonight's "focus for tomorrow" from the check-in.
  final String? focus;
  bool get complete => dayComplete(goals);
  int get goalsDone => goals.where((g) => g.done).length;
}

/// The XP ledger, kept on this phone per account. Every award has a key, so
/// syncing the same day again never counts twice; entries older than 70 days
/// are dropped from the log but stay in the total.
class RewardsStore extends ChangeNotifier {
  RewardsStore._();
  static final instance = RewardsStore._();

  String _user = 'me';
  int xp = 0;
  int gameBest = 0;
  final Map<String, (String, int)> _log = {};
  bool _loaded = false;
  RewardsSnapshot? last;

  String get _key => 'rewards_v1_$_user';

  /// Who's signed in; loads their ledger.
  Future<void> open(String user) async {
    if (_loaded && user == _user) return;
    _user = user;
    _loaded = false;
    last = null;
    await _ensure();
  }

  Future<void> _ensure() async {
    if (_loaded) return;
    xp = 0;
    gameBest = 0;
    _log.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) restore(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {}
    _loaded = true;
  }

  @visibleForTesting
  void restore(Map<String, dynamic> j) {
    xp = (j['xp'] as num?)?.toInt() ?? 0;
    gameBest = (j['best'] as num?)?.toInt() ?? 0;
    _log.clear();
    for (final e in ((j['log'] as Map?) ?? const {}).entries) {
      final v = e.value as List;
      _log['${e.key}'] = ('${v[0]}', (v[1] as num).toInt());
    }
  }

  Map<String, dynamic> toJson() => {
        'xp': xp,
        'best': gameBest,
        'log': {for (final e in _log.entries) e.key: [e.value.$1, e.value.$2]},
      };

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(toJson()));
    } catch (_) {}
  }

  /// Adds the awards not counted yet; returns the XP gained.
  @visibleForTesting
  int apply(Iterable<Award> awards, String today) {
    var gained = 0;
    for (final a in awards) {
      if (_log.containsKey(a.key)) continue;
      _log[a.key] = (a.date, a.xp);
      xp += a.xp;
      gained += a.xp;
    }
    final cutoff = addDays(today, -70);
    _log.removeWhere((_, v) => v.$1.compareTo(cutoff) < 0);
    return gained;
  }

  int xpBetween(String from, String to) => _log.values.where((v) => v.$1.compareTo(from) >= 0 && v.$1.compareTo(to) <= 0).fold(0, (s, v) => s + v.$2);
  int daysWith(String prefix, String from, String to) => _log.entries.where((e) => e.key.startsWith(prefix) && e.value.$1.compareTo(from) >= 0 && e.value.$1.compareTo(to) <= 0).length;
  bool has(String key) => _log.containsKey(key);

  /// Records a game; the first one each day earns bonus XP. Returns the XP gained.
  Future<int> recordGame(int score) async {
    await _ensure();
    final t = todayIso();
    if (score > gameBest) gameBest = score;
    final gained = apply([Award('game|$t', t, Xp.forGame(score))], t);
    await _save();
    notifyListeners();
    return gained;
  }

  /// Reads the last week, counts anything new and works out today's goals and
  /// this week's badges. Safe to call often.
  Future<RewardsSnapshot> refresh(HabitsStore habits, {List<Task>? tasks}) async {
    await _ensure();
    final t = todayIso();
    final week = weekStart(t);
    final from = week.compareTo(addDays(t, -6)) < 0 ? week : addDays(t, -6);
    final api = Api.instance;
    if (habits.loading) await habits.load();
    final r = await Future.wait([api.entries(from, t), api.goals(), if (tasks == null) api.topTasks(t)]);
    final entries = {for (final e in r[0] as List<DailyEntry>) e.date: e};
    final goals = r[1] as Goals;
    final top = tasks ?? r[2] as List<Task>;
    final habitsOn = Prefs.shows('habits');

    bool done(Habit h, String d) => habits.logFor(h.id, d)?.status == 'done';
    List<DayGoal> goalsOn(String d, {List<Task>? dayTasks}) {
      final due = habits.dueOn(d);
      return dayGoals(
        checkedIn: entries[d]?.hasCheckin ?? false,
        habitsDue: due.length,
        habitsDone: due.where((h) => done(h, d)).length,
        tasks: dayTasks?.length ?? 0,
        tasksDone: dayTasks?.where((x) => x.done).length ?? 0,
        habitsOn: habitsOn,
      );
    }

    final before = xp;
    final awards = <Award>[];
    for (var d = from; d.compareTo(t) <= 0; d = addDays(d, 1)) {
      final dayTasks = d == t ? top : null;
      awards.addAll(awardsFor(
        date: d,
        checkedIn: entries[d]?.hasCheckin ?? false,
        habitsDone: habitsOn ? habits.dueOn(d).where((h) => done(h, d)).map((h) => h.id) : const [],
        tasksDone: dayTasks?.where((x) => x.done).map((x) => x.id) ?? const [],
        // Past days only count as complete from the check-in and habits; their top 3 isn't loaded.
        dayComplete: dayComplete(goalsOn(d, dayTasks: dayTasks)),
      ));
    }
    apply(awards, t);
    if (xp != before) await _save();

    // This week, Monday to today.
    var checkins = 0, due = 0, hit = 0, water = 0;
    for (var d = week; d.compareTo(t) <= 0; d = addDays(d, 1)) {
      final e = entries[d];
      if (e?.hasCheckin ?? false) checkins++;
      if ((e?.waterMl ?? 0) >= goals.waterMl && goals.waterMl > 0) water++;
      if (habitsOn) {
        final list = habits.dueOn(d);
        due += list.length;
        hit += list.where((h) => done(h, d)).length;
      }
    }
    final snap = RewardsSnapshot(
      goals: goalsOn(t, dayTasks: top),
      level: LevelInfo(xp),
      badges: weekBadges(
        checkins: checkins,
        habitsDue: due,
        habitsDone: hit,
        completeDays: daysWith('day|', week, t),
        gameDays: daysWith('game|', week, t),
        waterDays: water,
        weekXp: xpBetween(week, t),
      ),
      todayXp: xpBetween(t, t),
      playedToday: has('game|$t'),
      gameBest: gameBest,
      tomorrowHabits: habitsOn ? habits.dueOn(addDays(t, 1)).length : 0,
      goalsSet: goals,
      waterMl: entries[t]?.waterMl ?? 0,
      focus: entries[t]?.text('top_focus'),
    );
    last = snap;
    notifyListeners();
    return snap;
  }
}
