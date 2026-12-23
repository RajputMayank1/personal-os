import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/charts.dart';
import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/nav.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/supabase_api.dart';
import '../checkin/checkin_screen.dart';
import '../coach/coach_chat_screen.dart';
import '../connections/connections_screen.dart';
import '../focus/focus_screen.dart';
import '../food/food_screen.dart';
import '../goals/goals_screen.dart';
import '../health/health_screen.dart';
import '../insights/cross_life.dart';
import '../insights/insights_screen.dart';
import '../study/study_screen.dart';
import 'dashboard_calc.dart';
import 'dashboard_charts.dart';
import 'dashboard_data.dart';
import 'scene.dart';

const _faces = ['😞', '🙁', '😐', '🙂', '😄'];

String _litres(num ml) => (ml / 1000).toStringAsFixed(ml % 1000 == 0 ? 0 : 1);
String _kg(num v) => v.toStringAsFixed(1);
String _thousands(num v) => v.round().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');

/// "Recovery is on track. Readiness is 57.", in two parts so the verdict can be set quieter.
(String, String, String) _headline(Readiness r) => r.score != null
    ? ('Recovery is ', '${r.word}.', 'Readiness is ${r.score}.')
    : r.baseline < baselineMin
        ? ('Learning ', 'your usual.', '${baselineMin - r.baseline} more ${baselineMin - r.baseline == 1 ? 'day' : 'days'} to go.')
        : ('How did ', 'you sleep?', 'Check in to see today.');

/// Every number that matters on one screen: readiness against your own usual,
/// sleep, steps, weight, mood, habits, deep work, money and food, the next
/// date you're working towards, and today's plan.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  Dashboard? _d;
  Object? _error;
  late final _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    SceneChoice.load();
    _load();
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await loadDashboard();
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
        if (_enter.isDismissed) MediaQuery.disableAnimationsOf(context) ? _enter.value = 1 : _enter.forward();
      }
    } catch (e) {
      if (!mounted) return;
      if (_d == null) {
        setState(() => _error = e);
      } else {
        toast(context, friendlyError(e));
      }
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _load();
  }

  void _tab(String tab) {
    Navigator.popUntil(context, (r) => r.isFirst);
    tabRequest.value = tab;
  }

  Future<void> _checkin() async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => CheckinScreen(date: todayIso())));
    if (saved == true) clearLifeLinks();
    if (mounted) _load();
  }

  Future<void> _tick(PlanItem x) async {
    if (x.checkin) return _checkin();
    if (x.taskId == null) return;
    if (await attempt(context, () => Api.instance.setTaskDone(x.taskId!, !x.done), done: x.done ? null : 'Done: ${x.title}')) _load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: SceneChoice.on,
        builder: (context, scene, _) => scene ? Theme(data: _sceneTheme, child: Builder(builder: (context) => _page(context, true))) : _page(context, false),
      );

  static final _sceneTheme = sceneTheme();

  Widget _page(BuildContext context, bool scene) {
    final body = Entrance(animation: _enter, child: _body(context));
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final actions = [
        IconButton(tooltip: scene ? 'Plain background' : 'Mountain background', onPressed: SceneChoice.toggle, icon: Icon(scene ? Icons.landscape_rounded : Icons.landscape_outlined)),
        if (!wide) IconButton(tooltip: 'Ask the coach', onPressed: () => _open(const CoachChatScreen()), icon: const Icon(Icons.chat_bubble_outline_rounded)),
        const SizedBox(width: 4),
      ];
    if (!scene) return AreaPage(title: 'Dashboard', actions: actions, body: body);
    return MountainScene(
      time: skyAt(AppClock.now().hour),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Dashboard'), actions: actions),
        body: body,
      ),
    );
  }

  Widget _body(BuildContext context) {
    final p = context.pal;
    final d = _d;
    return d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(friendlyError(_error!), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () {
                          setState(() => _error = null);
                          _load();
                        },
                        child: const Text('Try again'),
                      ),
                    ]),
            )
          : SafeArea(
              top: false,
              child: RefreshIndicator(
                onRefresh: _load,
                child: LayoutBuilder(builder: (context, c) => _layout(context, d, c)),
              ),
            );
  }

  Widget _layout(BuildContext context, Dashboard d, BoxConstraints c) {
    // Tiles grow with the reader's text size, so nothing is cut off.
    final scale = math.max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    final tiles = _tiles(context, d);
    final readiness = _ReadinessCard(d.readiness, trend: d.trend, wide: c.maxWidth >= 700, onTap: _checkin);
    final plan = _PlanCard(d, onTick: _tick, fill: c.maxWidth >= 700);
    final goal = _countdown(context, d);
    final missing = d.missing.isEmpty
        ? null
        : Padding(padding: const EdgeInsets.fromLTRB(4, 8, 4, 0), child: Text("Couldn't load ${d.missing.join(', ')}. Pull down to try again.", style: TextStyle(color: context.pal.warn, fontSize: 12)));

    if (c.maxWidth < 700) {
      return ListView(padding: const EdgeInsets.fromLTRB(14, 6, 14, 28), children: [
        _Header(d, onCoach: null, onFocus: null),
        const SizedBox(height: 10),
        readiness,
        const SizedBox(height: 10),
        _grid(tiles, 2, height: 126 * scale),
        const SizedBox(height: 10),
        SizedBox(height: 126 * scale, child: goal),
        const SizedBox(height: 10),
        plan,
        ?missing,
      ]);
    }

    final header = _Header(d, onCoach: () => _open(const CoachChatScreen()), onFocus: Prefs.shows('focus') ? () => _open(const FocusScreen()) : null);
    // Wide enough for everything side by side: fill the window exactly, and
    // scroll only when the window is too short for that.
    if (c.maxWidth >= 1140) {
      final cols = (tiles.length / 2).ceil();
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: math.max(c.maxHeight, 640 * scale),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              header,
              const SizedBox(height: 16),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(flex: 26, child: readiness),
                  const SizedBox(width: 12),
                  Expanded(flex: 74, child: _grid(tiles, cols)),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 28,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SizedBox(height: 156 * scale, child: goal),
                      const SizedBox(height: 12),
                      Expanded(child: plan),
                    ]),
                  ),
                ]),
              ),
              ?missing,
            ]),
          ),
        ),
      );
    }

    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 28), children: [
      header,
      const SizedBox(height: 14),
      SizedBox(
        height: (d.readiness.factors.length > 5 ? 450 : 400) * scale,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: readiness),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: 132 * scale, child: goal),
              const SizedBox(height: 12),
              Expanded(child: plan),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      _grid(tiles, 4, height: 170 * scale),
      ?missing,
    ]);
  }

  /// Rows of [cols] tiles; a short last row stretches to fill. With no
  /// [height] the rows share the space they're given.
  Widget _grid(List<Widget> tiles, int cols, {double? height}) {
    final gap = height == null || cols == 4 ? 12.0 : 10.0;
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += cols) {
      final row = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (j, t) in tiles.skip(i).take(cols).indexed) ...[if (j > 0) SizedBox(width: gap), Expanded(child: t)],
      ]);
      if (i > 0) rows.add(SizedBox(height: gap));
      rows.add(height == null ? Expanded(child: row) : SizedBox(height: height, child: row));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }

  List<Widget> _tiles(BuildContext context, Dashboard d) {
    final p = context.pal;
    final e = d.entry, g = d.goals;
    final days = [for (final x in d.week) weekdayShort[weekdayBit(x)].substring(0, 1)];
    final week = [for (final x in d.week) d.entries[x]];
    bool gone(String part) => d.missing.contains(part);
    double? mean(Iterable<num> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    void health() => _open(const HealthScreen());

    final sleep = [for (final x in week) x?.sleepMin];
    final sleepAvg = mean([for (final x in sleep) ?x]);

    // Weight: the latest weigh-in, against the first one in the last 30 days.
    final month = [for (var i = 29; i >= 0; i--) d.entries[addDays(d.today, -i)]?.weightKg];
    final weighed = [for (final x in month) ?x];
    final change = weighed.length < 2 ? null : weighed.last - weighed.first;

    final moods = [for (var i = 13; i >= 0; i--) d.entries[addDays(d.today, -i)]?.rating('mood')];
    final moodAvg = mean([for (final x in moods) ?x]);
    final mood = e.rating('mood');

    // Heart readings, only for those who have them.
    final nights = [for (var i = 13; i >= 0; i--) d.vitals[addDays(d.today, -i)]];
    final hrv = [for (final x in nights) x?.hrvMs], resting = [for (final x in nights) x?.restingBpm];
    Widget heart(String title, List<num?> v, String unit) {
      final avg = mean([for (final x in v) ?x])!;
      return _Tile(
        title,
        value: v.last == null ? '—' : '${v.last!.round()}',
        unit: v.last == null ? null : unit,
        sub: '${avg.round()} avg, two weeks',
        pill: '14 days',
        chart: MiniLine(v),
        onTap: () => _open(const ConnectionsScreen()),
      );
    }

    final (done, due) = d.habits.last;
    final deepWeek = d.deep.fold(0, (a, b) => a + b);
    final m = d.money;
    String money(num v) => formatMoney(v.round(), d.currency);

    return [
      if (Prefs.shows('health')) ...[
        _Tile(
          'Sleep',
          value: e.sleepMin == null ? '—' : spanLabel(e.sleepMin!),
          sub: sleepAvg == null ? 'Nothing logged this week' : '${spanLabel(sleepAvg)} avg, 7 days',
          pill: 'goal ${spanLabel(g.sleepMin)}',
          chart: MiniBars(sleep, goal: g.sleepMin, labels: days),
          onTap: health,
        ),
        _Tile(
          'Steps',
          value: e.steps == null ? '—' : _thousands(e.steps!),
          sub: 'of ${_thousands(g.steps)} today',
          pill: gone('workouts') ? '7 days' : '${d.workouts} workout ${d.workouts == 1 ? 'day' : 'days'}',
          chart: MiniBars([for (final x in week) x?.steps], goal: g.steps, labels: days),
          onTap: health,
        ),
        _Tile(
          'Weight',
          value: weighed.isEmpty ? '—' : _kg(weighed.last),
          unit: weighed.isEmpty ? null : 'kg',
          sub: weighed.isEmpty
              ? 'No weigh-in in 30 days'
              : change == null
                  ? 'One weigh-in so far'
                  : change.abs() < 0.05
                      ? 'Steady over 30 days'
                      : '${change < 0 ? 'Down' : 'Up'} ${_kg(change.abs())} in 30 days',
          pill: g.weightKg == null ? '30 days' : 'goal ${g.weightKg! % 1 == 0 ? g.weightKg!.toInt() : g.weightKg}',
          chart: MiniLine(month, target: g.weightKg),
          onTap: health,
        ),
      ],
      if (Prefs.shows('health')) ...[
        if (hrv.any((x) => x != null)) heart('HRV', hrv, 'ms'),
        if (resting.any((x) => x != null)) heart('Resting HR', resting, 'bpm'),
      ],
      _Tile(
        'Mood',
        value: mood == null ? '—' : '$mood',
        unit: mood == null ? null : 'of 5 ${_faces[(mood - 1).clamp(0, 4)]}',
        sub: moodAvg == null ? 'No check-ins yet' : '${moodAvg.toStringAsFixed(1)} avg, two weeks',
        pill: '14 days',
        chart: MiniLine(moods, low: 1, high: 5),
        onTap: () => _open(const InsightsScreen()),
      ),
      if (Prefs.shows('habits'))
        _Tile(
          'Habits',
          value: gone('habits') || due == 0 ? '—' : '$done',
          unit: gone('habits') || due == 0 ? null : 'of $due',
          sub: gone('habits') ? "Couldn't load" : due == 0 ? 'None due today' : done >= due ? 'All done today' : '${due - done} left today',
          pill: '7 days',
          chart: MiniBars([for (final (a, b) in d.habits) b == 0 ? null : a / b], goal: 1, labels: days),
          onTap: () => _tab('habits'),
        ),
      if (Prefs.shows('focus'))
        _Tile(
          'Deep work',
          value: gone('focus sessions') ? '—' : spanLabel(d.deep.last),
          sub: gone('focus sessions') ? "Couldn't load" : '${spanLabel(deepWeek)} in 7 days',
          pill: 'goal ${spanLabel(g.deepWorkMin)}',
          chart: MiniBars(d.deep, goal: g.deepWorkMin, labels: days),
          onTap: () => _open(const FocusScreen()),
        ),
      if (Prefs.shows('money'))
        _Tile(
          'Spent',
          value: gone('money') ? '—' : money(m.spent),
          sub: gone('money')
              ? "Couldn't load"
              : m.left == null
                  ? 'No monthly budget set'
                  : m.left! < 0
                      ? '${money(-m.left!)} over budget'
                      : '${money(m.perDay!.floor())} a day left',
          subColor: !gone('money') && (m.left ?? 0) < 0 ? p.bad : null,
          pill: 'this month',
          chart: gone('money') ? const SizedBox() : MiniLine(m.running, guide: m.limit, span: m.daysInMonth, fromZero: true),
          onTap: () => _tab('money'),
        ),
      if (Prefs.shows('food') && d.usesFood)
        _Tile(
          'Food',
          value: d.calories == null ? '—' : _thousands(d.calories!),
          unit: d.calories == null ? null : 'kcal',
          sub: d.calories == null ? 'No meals logged today' : d.calorieGoal == null ? 'eaten today' : 'of ${_thousands(d.calorieGoal!)} today',
          pill: 'today',
          chart: _Fuel(week: d.caloriesByDay, calorieGoal: d.calorieGoal, labels: days, protein: d.protein, proteinGoal: d.proteinGoal, water: e.waterMl, waterGoal: g.waterMl),
          onTap: () => _open(const FoodScreen()),
        )
      else if (Prefs.shows('health'))
        _Tile(
          'Water',
          value: e.waterMl == null ? '—' : _litres(e.waterMl!),
          unit: e.waterMl == null ? null : 'L',
          sub: 'of ${_litres(g.waterMl)} L today',
          pill: '7 days',
          chart: MiniBars([for (final x in week) x?.waterMl], goal: g.waterMl, labels: days),
          onTap: health,
        ),
    ];
  }

  Widget _countdown(BuildContext context, Dashboard d) {
    final c = d.countdown;
    if (c == null) {
      return _Tile('Working towards', value: '—', sub: 'Give a goal a date to count down to it', pill: 'goals', onTap: () => _open(const GoalsScreen()));
    }
    return _Tile(
      'Working towards',
      value: c.days == 0 ? 'Today' : '${c.days}',
      unit: c.days == 0 ? null : c.days == 1 ? 'day' : 'days',
      sub: c.title,
      strongSub: true,
      pill: shortDate(c.date).split(', ').last,
      chart: c.progress == null
          ? null
          : Align(
              alignment: Alignment.bottomCenter,
              child: Row(children: [
                Expanded(child: Bar(c.progress!, height: 6)),
                const SizedBox(width: 8),
                Text('${(c.progress! * 100).round()}%', style: TextStyle(color: context.pal.muted, fontSize: 12, fontFeatures: AppType.tabular)),
              ]),
            ),
      onTap: () => _open(c.exam ? const StudyScreen() : const GoalsScreen()),
    );
  }
}

/// The date, the verdict in big type, and what's behind it in one line.
class _Header extends StatelessWidget {
  const _Header(this.d, {required this.onCoach, required this.onFocus});
  final Dashboard d;
  final VoidCallback? onCoach, onFocus;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (a, b, c) = _headline(d.readiness);
    final big = MediaQuery.sizeOf(context).width >= 700;
    final style = TextStyle(color: p.text, fontSize: big ? 36 : 27, fontWeight: FontWeight.w600, letterSpacing: -1, height: 1.12, shadows: p == scenePalette ? const [Shadow(color: Color(0x73000000), blurRadius: 14)] : null);
    final year = parseIso(d.today).year;
    final left = DateTime.utc(year, 12, 31).difference(parseIso(d.today)).inDays;
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${longDate(d.today)} · ${left == 0 ? 'last day of $year' : '$left ${left == 1 ? 'day' : 'days'} left in $year'}', style: TextStyle(color: p.muted, fontSize: 12.5)),
      const SizedBox(height: 4),
      Text.rich(TextSpan(style: style, children: [TextSpan(text: a), TextSpan(text: b, style: TextStyle(color: p.faint)), TextSpan(text: '\n$c')])),
    ]);
    if (onCoach == null) return Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: text);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: text),
      OutlinedButton(onPressed: onCoach, child: const Text('Ask coach')),
      if (onFocus != null) ...[const SizedBox(width: 10), FilledButton(onPressed: onFocus, child: const Text('Start focus'))],
    ]);
  }
}

class _TileHead extends StatelessWidget {
  const _TileHead(this.title, {this.pill});
  final String title;
  final String? pill;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return LayoutBuilder(
      builder: (context, c) => Row(children: [
        // The name keeps its room; the small print beside it gives way.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: c.maxWidth * (pill == null ? 1 : 0.75)),
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13, fontWeight: FontWeight.w600)),
        ),
        if (pill != null) ...[
          const SizedBox(width: 6),
          Expanded(
            child: Text(pill!, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.faint, fontSize: 11, fontFeatures: AppType.tabular)),
          ),
        ],
      ]),
    );
  }
}

/// One number, a line about it, and a small chart in whatever space is left.
class _Tile extends StatelessWidget {
  const _Tile(this.title, {required this.value, this.unit, required this.sub, this.subColor, this.strongSub = false, this.pill, this.chart, this.onTap});
  final String title, value, sub;
  final String? unit, pill;
  final Color? subColor;
  final bool strongSub;
  final Widget? chart;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return LayoutBuilder(builder: (context, c) {
      final roomy = c.maxHeight >= 150;
      return Semantics(
        button: onTap != null,
        label: '$title: ${value == '—' ? 'nothing yet' : value} ${unit ?? ''}. $sub',
        excludeSemantics: true,
        onTap: onTap,
        child: GlassCard(
          radius: 20,
          padding: EdgeInsets.fromLTRB(14, roomy ? 14 : 11, 14, roomy ? 14 : 11),
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _TileHead(title, pill: pill),
            SizedBox(height: roomy ? 6 : 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(TextSpan(children: [
                TextSpan(text: value, style: TextStyle(color: p.text, fontSize: roomy ? 32 : 25, fontWeight: FontWeight.w600, letterSpacing: -1, height: 1.1, fontFeatures: AppType.tabular)),
                if (unit != null) TextSpan(text: ' $unit', style: TextStyle(color: p.muted, fontSize: 13)),
              ])),
            ),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: subColor ?? (strongSub ? p.text : p.muted), fontSize: strongSub ? 13.5 : 12, fontWeight: strongSub ? FontWeight.w600 : FontWeight.w400)),
            SizedBox(height: roomy ? 12 : 6),
            // On a tall tile the chart keeps to the bottom rather than stretching.
            Expanded(
              child: Align(alignment: Alignment.bottomCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 150), child: chart ?? const SizedBox())),
            ),
          ]),
        ),
      );
    });
  }
}

/// Protein and water as two thin bars, under the week's calories when there's room.
class _Fuel extends StatelessWidget {
  const _Fuel({required this.week, this.calorieGoal, required this.labels, this.protein, this.proteinGoal, this.water, required this.waterGoal});
  final List<num?> week;
  final List<String> labels;
  final num? calorieGoal, protein, proteinGoal;
  final int? water;
  final int waterGoal;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    Widget row(String label, String value, double f) => Row(children: [
          Expanded(flex: 2, child: Bar(f, height: 5)),
          const SizedBox(width: 8),
          Flexible(
            flex: 3,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$label $value', style: TextStyle(color: p.muted, fontSize: 11, fontFeatures: AppType.tabular)),
            ),
          ),
        ]);
    return LayoutBuilder(
      builder: (context, c) {
        final roomy = c.maxHeight >= 110;
        final bars = Column(mainAxisSize: roomy ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.end, children: [
          if (roomy) ...[Expanded(child: MiniBars(week, goal: calorieGoal, labels: labels)), const SizedBox(height: 10)],
          row('Protein', protein == null ? '—' : '${protein!.round()} g', protein == null || (proteinGoal ?? 0) <= 0 ? 0 : protein! / proteinGoal!),
          const SizedBox(height: 2),
          row('Water', water == null ? '—' : '${_litres(water!)} L', water == null || waterGoal <= 0 ? 0 : water! / waterGoal),
        ]);
        // A short tile shrinks the two bars rather than letting them spill out.
        return roomy ? bars : FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.bottomCenter, child: SizedBox(width: c.maxWidth, child: bars));
      },
    );
  }
}

/// The readiness ring, and each thing it's made of against your usual.
class _ReadinessCard extends StatelessWidget {
  const _ReadinessCard(this.r, {required this.trend, required this.wide, required this.onTap});
  final Readiness r;
  final List<int?> trend;
  final bool wide;
  final VoidCallback onTap;

  static String _value(ReadinessFactor f) => switch (f.id) {
        'sleep' => spanLabel(f.value),
        'hrv' => '${f.value.round()} ms',
        'resting' => '${f.value.round()} bpm',
        _ => '${f.value}/5',
      };

  static String _diff(ReadinessFactor f) {
    final rating = !const {'sleep', 'hrv', 'resting'}.contains(f.id);
    final d = rating ? (f.diff * 10).round() / 10 : f.diff.round();
    if (d == 0) return 'usual';
    return '${d > 0 ? '↑' : '↓'} ${f.id == 'sleep' ? spanLabel(d.abs()) : rating ? d.abs().toStringAsFixed(1) : d.abs()}';
  }

  Widget _factor(BuildContext context, ReadinessFactor f) {
    final p = context.pal;
    final row = Row(children: [
      Expanded(child: Text(f.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12.5))),
      Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(_value(f), style: TextStyle(color: p.text, fontSize: 12.5, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular)))),
      const SizedBox(width: 8),
      SizedBox(
        width: 58 * math.max(1, MediaQuery.textScalerOf(context).scale(12) / 12),
        child: Text(
          _diff(f),
          textAlign: TextAlign.right,
          maxLines: 1,
          style: TextStyle(color: f.z.abs() < 0.25 ? p.faint : f.z > 0 ? p.good : p.bad, fontSize: 12, fontWeight: FontWeight.w600, fontFeatures: AppType.tabular),
        ),
      ),
    ]);
    // Boxes for a few; more than that sit closer together.
    if (!wide || r.factors.length > 3) return Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: row);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: p.text.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = Curves.easeOutCubic.transform(Entrance.of(context));
    final idea = suggestionFor(r);
    final suggestion = idea == null ? null : Text(idea, style: TextStyle(color: p.text, fontSize: 13, height: 1.35, fontWeight: FontWeight.w500));
    Widget ring(double size) => Semantics(
      label: r.score == null ? 'Readiness: not enough logged yet' : 'Readiness ${r.score} of 100',
      excludeSemantics: true,
      child: Ring(
        value: (r.score ?? 0) / 100 * t,
        colors: [p.accent, p.accent],
        size: size,
        stroke: wide ? 11 : 9,
        child: Text(r.score == null ? '—' : '${(r.score! * t).round()}', textScaler: TextScaler.noScaling, style: TextStyle(color: p.text, fontSize: size * 0.34, fontWeight: FontWeight.w500, letterSpacing: -2, fontFeatures: AppType.tabular)),
      ),
    );
    final note = Text(
      r.score != null
          ? 'Against your own last 60 days. 50 is a typical day for you.'
          : r.baseline < baselineMin
              ? 'Log sleep and check in for a week and this compares each day with your usual.'
              : 'Add last night\'s sleep and how you feel, and today gets a score.',
      style: TextStyle(color: p.faint, fontSize: 11.5),
    );
    final rows = [for (final f in r.factors) _factor(context, f)];
    final empty = r.score == null ? Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: onTap, child: const Text('Check in'))) : null;

    if (!wide) {
      // With large text the ring sits above its parts instead of squeezing them.
      final big = MediaQuery.textScalerOf(context).scale(10) > 13;
      final detail = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [...rows, const SizedBox(height: 4), note, if (empty != null) ...[const SizedBox(height: 8), empty]]);
      return GlassCard(
        radius: 24,
        padding: const EdgeInsets.all(14),
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          big
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Center(child: ring(104)), const SizedBox(height: 10), detail])
            : Row(children: [ring(104), const SizedBox(width: 16), Expanded(child: detail)]),
          if (suggestion != null) ...[const SizedBox(height: 10), suggestion],
        ]),
      );
    }
    return LayoutBuilder(builder: (context, box) => GlassCard(
      radius: 24,
      padding: const EdgeInsets.all(18),
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const _TileHead('Readiness', pill: 'out of 100'),
        Expanded(child: LayoutBuilder(builder: (context, c) => Center(child: ring(math.min(math.min(c.maxWidth, c.maxHeight) * 0.86, 210))))),
        if (suggestion != null) ...[suggestion, const SizedBox(height: 10)],
        // On a short card the ring keeps its room and the trend gives way.
        if (trend.whereType<int>().length >= 3 && box.maxHeight >= MediaQuery.textScalerOf(context).scale(r.factors.length > 5 ? 500 : 400)) ...[
          Semantics(
            label: 'Readiness over the last 14 days',
            excludeSemantics: true,
            child: Tooltip(message: 'Readiness, last 14 days. The dashed line is a typical day.', child: SizedBox(height: 44, child: MiniLine(trend, target: 50))),
          ),
          const SizedBox(height: 8),
        ],
        note,
        const SizedBox(height: 4),
        ...rows,
        if (empty != null) ...[const SizedBox(height: 10), empty],
      ]),
    ));
  }
}

/// Today in order, with the next thing picked out. Tap a task to tick it off.
class _PlanCard extends StatelessWidget {
  const _PlanCard(this.d, {required this.onTick, required this.fill});
  final Dashboard d;
  final ValueChanged<PlanItem> onTick;

  /// Scroll inside the card (wide layouts) instead of growing with the page.
  final bool fill;

  Widget _row(BuildContext context, PlanItem x, bool next) {
    final p = context.pal;
    final fg = next ? p.onAccent : p.text;
    final quiet = next ? p.onAccent.withValues(alpha: 0.75) : p.faint;
    final can = x.taskId != null || (x.checkin && !x.done);
    return Semantics(
      button: can,
      checked: can ? x.done : null,
      label: '${next ? 'Next: ' : ''}${x.title}${x.time == null ? '' : ', ${x.time}'}${x.overdue ? ', overdue' : ''}${x.done ? ', done' : ''}',
      excludeSemantics: true,
      onTap: can ? () => onTick(x) : null,
      child: Material(
        color: next ? p.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: can ? () => onTick(x) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(children: [
              SizedBox(
                width: 40 * math.max(1, MediaQuery.textScalerOf(context).scale(11.5) / 11.5),
                child: Text(x.time ?? (next ? 'Next' : ''), style: TextStyle(color: quiet, fontSize: 11.5, fontFeatures: AppType.tabular)),
              ),
              Icon(x.done ? Icons.check_circle_rounded : Icons.circle_outlined, size: 17, color: next ? p.onAccent : x.done ? p.good : p.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(x.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: x.done ? p.muted : fg, fontSize: 13.5, fontWeight: next ? FontWeight.w700 : FontWeight.w500)),
              ),
              if (x.overdue) Text('overdue', style: TextStyle(color: next ? p.onAccent : p.bad, fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = d.plan;
    final next = nextInPlan(plan, _nowHm());
    final rows = [for (final (i, x) in plan.indexed) _row(context, x, i == next)];
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 6), child: _TileHead("Today's plan", pill: '${plan.where((x) => x.done).length} of ${plan.length} done')),
        if (fill) Expanded(child: ListView(padding: EdgeInsets.zero, children: rows)) else ...rows,
      ]),
    );
  }
}

String _nowHm() {
  final n = AppClock.now();
  return '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')}';
}

/// On Today: the verdict in one line, and the way in.
class DashboardLink extends StatefulWidget {
  const DashboardLink({super.key, this.watch, this.onBack});

  /// Reads readiness again whenever this changes (today's entry after a check-in).
  final Object? watch;
  final VoidCallback? onBack;

  @override
  State<DashboardLink> createState() => _DashboardLinkState();
}

class _DashboardLinkState extends State<DashboardLink> {
  Readiness? _r;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DashboardLink old) {
    super.didUpdateWidget(old);
    if (!identical(old.watch, widget.watch)) _load();
  }

  Future<void> _load() async {
    try {
      final r = await loadReadiness();
      if (mounted) setState(() => _r = r);
    } catch (_) {
      // The link still opens the dashboard without a score.
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final r = _r;
    return GlassCard(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
        widget.onBack?.call();
      },
      child: Row(children: [
        Ring(
          value: (r?.score ?? 0) / 100,
          colors: [p.accent, p.accent],
          size: 44,
          stroke: 4.5,
          child: Text(r?.score == null ? '—' : '${r!.score}', textScaler: TextScaler.noScaling, style: TextStyle(color: p.text, fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r?.score == null ? 'Your dashboard' : 'Recovery is ${r!.word}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
            Text('Every number on one screen', style: TextStyle(color: p.muted, fontSize: 12.5)),
          ]),
        ),
        Icon(Icons.chevron_right, color: p.muted),
      ]),
    );
  }
}
