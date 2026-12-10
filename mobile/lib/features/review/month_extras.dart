import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../timelog/timelog_screen.dart';

/// The rest of the month across every area: food, work, learning, fun, people.
class MonthExtras {
  MonthExtras(this.food, this.focus, this.learning, this.media, this.trips, this.people);
  final ({int daysLogged, int? avgCalories, int? avgCaffeine, num alcohol, int alcoholDays, int fasts, int fastsReached}) food;
  final ({int totalMin, int deepMin, List<String> top, List<String> goalsDone}) focus;
  final ({int pages, int readingDays, List<String> books, List<String> courses, int practiceMin}) learning;
  final List<({String title, int? rating})> media;
  final List<String> trips;
  final ({int conversations, int people}) people;
}

bool _in(Object? d, String s, String e) => d != null && '$d'.length >= 10 && '$d'.substring(0, 10).compareTo(s) >= 0 && '$d'.substring(0, 10).compareTo(e) <= 0;

Future<MonthExtras> loadMonthExtras(String start, String end) async {
  Future<List<Map<String, dynamic>>> q(String t, String col, {Map<String, Object?> eq = const {}}) => Rows.instance.list(t, eq: eq, gteColumn: col, gteValue: start).catchError((_) => <Map<String, dynamic>>[]);
  final r = await Future.wait([
    q('meals', 'eaten_on'),
    q('drinks', 'drunk_on'),
    Api.instance.timeEntries(AppClock.instant(parseIso(start))).catchError((_) => <TimeEntry>[]),
    q('reading_logs', 'log_date'),
    q('books', 'finished_on', eq: {'status': 'finished'}),
    q('courses', 'finished_on', eq: {'status': 'finished'}),
    q('skill_practice', 'practiced_on'),
    q('media_items', 'finished_on', eq: {'status': 'done'}),
    q('goals', 'done_at', eq: {'status': 'done'}),
    Rows.instance.list('trips', gteColumn: 'end_date', gteValue: start).catchError((_) => <Map<String, dynamic>>[]),
    q('interactions', 'happened_on'),
    Rows.instance.list('fasts', gteColumn: 'started_at', gteValue: AppClock.instant(parseIso(start)).toUtc().toIso8601String()).catchError((_) => <Map<String, dynamic>>[]),
  ]);
  List<Map<String, dynamic>> rows(int i, String col) => [for (final x in r[i] as List<Map<String, dynamic>>) if (_in(x[col], start, end)) x];
  final meals = rows(0, 'eaten_on'), drinks = rows(1, 'drunk_on');
  final foodDays = {for (final m in meals) if (m['calories'] != null) '${m['eaten_on']}'};
  final caffeineDays = {for (final d in drinks) if (d['kind'] == 'caffeine') '${d['drunk_on']}'};
  final caffeine = drinks.where((d) => d['kind'] == 'caffeine').fold<num>(0, (s, d) => s + asNum(d['caffeine_mg']));
  final alcohol = drinks.where((d) => d['kind'] != 'caffeine').fold<num>(0, (s, d) => s + asNum(d['alcohol_units']));
  final fasts = [
    for (final f in r[11] as List<Map<String, dynamic>>)
      if (f['ended_at'] != null && _in(isoDate(AppClock.wall(DateTime.parse('${f['started_at']}'))), start, end)) f
  ];
  final reached = fasts.where((f) => DateTime.parse('${f['ended_at']}').difference(DateTime.parse('${f['started_at']}')).inMinutes / 60 >= asNum(f['target_hours'])).length;
  final time = [for (final t in r[2] as List<TimeEntry>) if (t.endedAt != null && _in(isoDate(t.startedAt), start, end)) t];
  final byLabel = <String, ({String label, int min})>{};
  for (final t in time) {
    final k = t.label.trim().toLowerCase();
    byLabel[k] = (label: byLabel[k]?.label ?? t.label.trim(), min: (byLabel[k]?.min ?? 0) + t.minutes);
  }
  final top = (byLabel.values.toList()..sort((a, b) => b.min.compareTo(a.min))).take(3).map((x) => x.label).toList();
  final pages = rows(3, 'log_date');
  final interactions = rows(10, 'happened_on');
  return MonthExtras(
    (
      daysLogged: foodDays.length,
      avgCalories: foodDays.isEmpty ? null : (meals.fold<num>(0, (s, m) => s + asNum(m['calories'])) / foodDays.length).round(),
      avgCaffeine: caffeineDays.isEmpty ? null : (caffeine / caffeineDays.length).round(),
      alcohol: (alcohol * 10).round() / 10,
      alcoholDays: {for (final d in drinks) if (d['kind'] == 'alcohol') '${d['drunk_on']}'}.length,
      fasts: fasts.length,
      fastsReached: reached,
    ),
    (
      totalMin: time.fold(0, (s, t) => s + t.minutes),
      deepMin: time.where((t) => t.deep).fold(0, (s, t) => s + t.minutes),
      top: top,
      goalsDone: [for (final g in r[8] as List<Map<String, dynamic>>) if (g['done_at'] != null && _in(isoDate(AppClock.wall(DateTime.parse('${g['done_at']}'))), start, end)) '${g['title']}'],
    ),
    (
      pages: pages.fold(0, (s, x) => s + asNum(x['pages']).toInt()),
      readingDays: {for (final x in pages) '${x['log_date']}'}.length,
      books: [for (final b in rows(4, 'finished_on')) '${b['title']}'],
      courses: [for (final c in rows(5, 'finished_on')) '${c['title']}'],
      practiceMin: rows(6, 'practiced_on').fold(0, (s, x) => s + asNum(x['minutes']).toInt()),
    ),
    [for (final m in rows(7, 'finished_on')) (title: '${m['title']}', rating: (m['rating'] as num?)?.toInt())],
    [for (final t in r[9] as List<Map<String, dynamic>>) if ('${t['start_date']}'.compareTo(end) <= 0) '${t['name']}'],
    (conversations: interactions.length, people: {for (final i in interactions) '${i['person_id']}'}.length),
  );
}

/// The extra cards of the monthly report.
class MonthExtrasCards extends StatefulWidget {
  const MonthExtrasCards({super.key, required this.start, required this.end});
  final String start, end;
  @override
  State<MonthExtrasCards> createState() => _MonthExtrasCardsState();
}

class _MonthExtrasCardsState extends State<MonthExtrasCards> {
  MonthExtras? _x;

  @override
  void initState() {
    super.initState();
    loadMonthExtras(widget.start, widget.end).then((x) => mounted ? setState(() => _x = x) : null, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final x = _x;
    if (x == null) return const SizedBox.shrink();
    bool any(List<num?> v) => v.any((n) => n != null && n != 0);
    return Column(children: [
      if (any([x.food.daysLogged, x.food.alcohol, x.food.fasts]))
        _card(context, 'Food and drink', [
          ('🍽️', 'Average calories', x.food.avgCalories == null ? '—' : '${x.food.avgCalories}', x.food.daysLogged > 0 ? '${x.food.daysLogged} days logged' : null),
          ('☕', 'Caffeine a day', x.food.avgCaffeine == null ? '—' : '${x.food.avgCaffeine} mg', null),
          ('🍷', 'Alcohol', '${x.food.alcohol} drinks', x.food.alcoholDays > 0 ? 'on ${x.food.alcoholDays} days' : null),
          ('⏳', 'Fasts', '${x.food.fasts}', x.food.fasts > 0 ? '${x.food.fastsReached} reached the goal' : null),
        ]),
      if (any([x.focus.totalMin, x.focus.goalsDone.length]))
        _card(context, 'Work and goals', [
          ('🧠', 'Deep work', formatMins(x.focus.deepMin), null),
          ('⏱️', 'Time tracked', formatMins(x.focus.totalMin), x.focus.top.isEmpty ? null : x.focus.top.join(', ')),
          ('🎯', 'Goals achieved', '${x.focus.goalsDone.length}', x.focus.goalsDone.isEmpty ? null : x.focus.goalsDone.join(', ')),
        ]),
      if (any([x.learning.pages, x.learning.books.length, x.learning.practiceMin, x.media.length]))
        _card(context, 'Learning and fun', [
          ('📖', 'Pages read', '${x.learning.pages}', x.learning.readingDays > 0 ? 'on ${x.learning.readingDays} days' : null),
          ('📚', 'Books finished', '${x.learning.books.length}', x.learning.books.isEmpty ? null : x.learning.books.join(', ')),
          ('🎸', 'Practice', formatMins(x.learning.practiceMin), x.learning.courses.isEmpty ? null : 'Finished ${x.learning.courses.join(', ')}'),
          ('🎬', 'Watched and played', '${x.media.length}', x.media.isEmpty ? null : x.media.take(3).map((m) => '${m.title}${m.rating != null ? ' ${'★' * m.rating!}' : ''}').join(', ')),
        ]),
      if (any([x.people.conversations, x.trips.length]))
        _card(context, 'People and places', [
          ('💬', 'Conversations logged', '${x.people.conversations}', x.people.people > 0 ? 'with ${x.people.people} ${x.people.people == 1 ? 'person' : 'people'}' : null),
          ('✈️', 'Trips', '${x.trips.length}', x.trips.isEmpty ? null : x.trips.join(', ')),
        ]),
    ]);
  }

  Widget _card(BuildContext context, String title, List<(String, String, String, String?)> stats) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(title),
          LayoutBuilder(
            builder: (_, c) => Wrap(runSpacing: 12, children: [
              for (final (emoji, label, value, sub) in stats)
                SizedBox(
                  width: c.maxWidth / 2,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('$emoji  $label', style: TextStyle(color: p.muted, fontSize: 12)),
                    Text(value, style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w700)),
                    if (sub != null) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 11)),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
