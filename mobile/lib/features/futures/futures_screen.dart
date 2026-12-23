import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/supabase_api.dart' show friendlyError;
import 'choose_sheet.dart';
import 'fork_chart.dart';
import 'future_share.dart';
import 'futures_calc.dart';
import 'futures_data.dart';

/// Two futures: the road you're on, and the one you'd be on if you changed a
/// few things. Slide to change them, choose one, then see which you're walking.
class FuturesScreen extends StatefulWidget {
  const FuturesScreen({super.key});

  @override
  State<FuturesScreen> createState() => _FuturesScreenState();
}

class _FuturesScreenState extends State<FuturesScreen> with TickerProviderStateMixin {
  late final _draw = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  late final _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 450))..addListener(_onMove);
  FuturesData? _d;
  ChosenFuture? _chosen;
  Object? _error;

  /// Where the sliders are going, and what's on screen on the way there.
  Targets _to = {}, _shown = {}, _from = {};
  LeverId? _focus;
  String? _preset = 'little';
  int _horizon = 2;
  double? _at;

  bool get _tracking => _chosen != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _draw.dispose();
    _move.dispose();
    super.dispose();
  }

  Future<void> _load({bool again = false}) async {
    try {
      final before = _chosen;
      final c = again ? null : await FutureStore.chosen();
      final d = await loadFutures(chosen: c);
      if (!mounted) return;
      final start = c != null
          ? {for (final l in d.levers) l.id: c.to[l.id] ?? l.now}
          : again && before != null
              ? {for (final l in d.levers) l.id: l.snap((before.to[l.id] ?? l.now).clamp(l.min, l.max))}
              : futurePresets.first.apply(d);
      setState(() {
        _d = d;
        _chosen = c;
        _error = null;
        _to = start;
        _shown = {...start};
        _preset = c == null && !again ? 'little' : null;
        _focus = _bestFocus(d, start);
        _at = null;
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _draw.value = 1;
      } else {
        _draw.forward(from: 0);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// The biggest change, to open on.
  LeverId? _bestFocus(FuturesData d, Targets t) {
    final c = changed(d, t)..sort((a, b) => _strength(b, t).compareTo(_strength(a, t)));
    // One you can picture ("28 more full nights") makes the better opening.
    return (c.where((l) => pictureText(d, l, t[l.id]!, 365) != null).firstOrNull ?? c.firstOrNull)?.id ?? d.levers.firstOrNull?.id;
  }

  void _onMove() {
    final k = Curves.easeOutCubic.transform(_move.value);
    setState(() => _shown = {for (final e in _to.entries) e.key: (_from[e.key] ?? e.value) + (e.value - (_from[e.key] ?? e.value)) * k});
  }

  void _pick(FuturePreset p) {
    HapticFeedback.selectionClick();
    final d = _d!;
    _from = {..._shown};
    _to = p.apply(d);
    setState(() {
      _preset = p.id;
      _at = null;
      if (changed(d, _to).every((l) => l.id != _focus)) _focus = _bestFocus(d, _to);
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _shown = {..._to});
    } else {
      _move.forward(from: 0);
    }
  }

  void _slide(Lever l, double raw) {
    final v = l.snap(raw);
    _move.stop();
    if (v != _to[l.id]) HapticFeedback.selectionClick();
    setState(() {
      _to = {..._to, l.id: v};
      _shown = {..._to};
      _focus = l.id;
      _preset = null;
      _at = null;
    });
  }

  double _strength(Lever l, Targets t) => math.sqrt(((t[l.id] ?? l.now) - l.now).abs() / (l.max - l.min)).clamp(0.0, 1.0);

  String get _until => _chosen?.until ?? horizons(_d!.today)[_horizon].$2;
  int get _days => math.max(1, daysBetween(_d!.origin, _until));

  Future<void> _choose() async {
    final done = await showChooseSheet(context, d: _d!, targets: _to, until: _until);
    if (done != true || !mounted) return;
    HapticFeedback.mediumImpact();
    toast(context, 'Chosen. See you on ${dayMonthYear(_until)}.');
    _load();
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stop following this future?'),
        content: const Text('Your habits and letter stay. You can choose again any time.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')), TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Stop'))],
      ),
    );
    if (ok != true) return;
    await FutureStore.clear();
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d, p = context.pal;
    final ready = d != null && d.levers.isNotEmpty;
    final canChoose = ready && !_tracking && changed(d, _to, betterOnly: true).isNotEmpty;
    return AreaPage(
      title: '',
      actions: [
        if (ready && _focus != null && changed(d, _to).any((l) => l.id == _focus))
          IconButton(tooltip: 'Share this', icon: const Icon(Icons.ios_share), onPressed: () => showFutureShare(context, d: d, targets: _to, focus: _focus!, until: _until, strand: _strandOf(d.lever(_focus!)!))),
        if (_tracking) IconButton(tooltip: 'Stop following this future', icon: const Icon(Icons.close), onPressed: _leave),
      ],
      fab: canChoose ? FloatingActionButton.extended(onPressed: _choose, icon: const Icon(Icons.alt_route), label: const Text('Choose this future')) : null,
      body: d == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(friendlyError(_error!), style: TextStyle(color: p.muted)),
                      const SizedBox(height: 12),
                      OutlinedButton(onPressed: () { setState(() => _error = null); _load(); }, child: const Text('Try again')),
                    ]),
            )
          : LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 840;
              final side = math.max(16.0, (c.maxWidth - 1100) / 2);
              final pad = EdgeInsets.fromLTRB(side, 4, side, 110);
              if (!ready) {
                return ListView(padding: pad, children: [
                  _header(p),
                  EmptyState(
                    emoji: '🛤️',
                    title: 'A week of days, and your futures show up',
                    hint: d.missing.isEmpty ? 'Switch on Health, Focus, Learn or Money in your spaces to use this.' : 'Log any one of these for $futuresMinDays days: ${joinWords([for (final m in d.missing) m.needs])}.',
                  ),
                ]);
              }
              final left = [_fork(d, p), const SizedBox(height: 12), _ledger(d, p)];
              final right = [if (_tracking) _progress(d, p) else _controls(d, p)];
              final below = [_onTheWay(d, p), _lived(d, p), _howItWorks(d, p)];
              Widget col(List<Widget> xs) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: xs);
              return ListView(padding: pad, children: [
                _header(p),
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 6, child: col([...left, ...below.take(1)])),
                    const SizedBox(width: 14),
                    Expanded(flex: 5, child: col([...right, ...below.skip(1)])),
                  ])
                else
                  col([left[0], const SizedBox(height: 12), ...right, const SizedBox(height: 12), left[2], ...below]),
              ]);
            }),
    );
  }

  Widget _header(Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('TWO FUTURES', style: AppType.kicker(p.muted)),
          const SizedBox(height: 6),
          Text(
            _tracking ? 'The road you chose' : 'Same you, two roads',
            style: TextStyle(color: p.text, fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -1.1, height: 1.1),
          ),
          const SizedBox(height: 4),
          Text(
            _tracking ? 'You picked this on ${dayMonthYear(_chosen!.on)}. The white line is you since then.' : 'One if nothing changes, one if you change this. Both come from your last 8 weeks.',
            style: TextStyle(color: p.muted, fontSize: 14),
          ),
        ]),
      );

  // ------------------------------------------------------------------ fork

  ForkStrand _strandOf(Lever l) {
    final v = _shown[l.id] ?? l.now;
    return ForkStrand(
      gain: l.gainPerDay(v),
      sd: l.sd,
      strength: _strength(l, _shown),
      past: runningGap(l, _d!.origin),
      since: _tracking ? sinceGap(l, _chosen!.from[l.id] ?? l.now, _d!.since[l.id] ?? const {}, _d!.origin, _d!.today) : const [],
      marks: [for (final m in milestones(_d!, _shown, _days)) if (m.lever == l.id) m.day],
    );
  }

  Widget _fork(FuturesData d, Palette p) {
    final l = d.lever(_focus!)!;
    final v = _shown[l.id]!;
    final gain = l.gainPerDay(v);
    final moved = gain.abs() > 1e-9;
    final day = (_at ?? _days.toDouble()).round();
    final date = addDays(d.origin, day);
    final shows = daysToShow(l, v);
    final picture = pictureText(d, l, v, day);
    final color = gain < 0 ? ForkColors.worse : ForkColors.next;
    final head = moved ? gainText(d, l, v, day) : 'One road';
    final sub = moved ? 'by ${dayMonthYear(date)}${picture == null ? '' : ', $picture'}' : 'Move a slider to see where it leads.';
    final others = [for (final o in changed(d, _shown)) if (o.id != l.id) _strandOf(o)];
    final chips = _tracking ? [for (final x in d.levers) if (_chosen!.to.containsKey(x.id)) x] : d.levers;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [ForkColors.top, ForkColors.bottom]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 24, spreadRadius: -8, offset: const Offset(0, 12))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(head, maxLines: 1, style: AppType.serif(size: 32, color: moved ? color : ForkColors.text))),
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(color: ForkColors.muted, fontSize: 13.5)),
          ]),
        ),
        Semantics(
          label: '${l.info.label}. $head $sub',
          excludeSemantics: true,
          child: LayoutBuilder(builder: (context, c) {
            final h = c.maxWidth >= 560 ? 300.0 : 230.0;
            void look(Offset o) => setState(() => _at = ForkPainter.dayAt(o.dx, c.maxWidth, _days));
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (e) => look(e.localPosition),
              onTapUp: (_) => setState(() => _at = null),
              onHorizontalDragUpdate: (e) => look(e.localPosition),
              onHorizontalDragEnd: (_) => setState(() => _at = null),
              onHorizontalDragCancel: () => setState(() => _at = null),
              child: AnimatedBuilder(
                animation: _draw,
                builder: (context, _) => CustomPaint(
                  size: Size(c.maxWidth, h),
                  painter: ForkPainter(main: _strandOf(l), others: others, days: _days, draw: Curves.easeInOutCubic.transform(_draw.value), at: _at, endLabel: shortEnd(_until)),
                ),
              ),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Wrap(spacing: 14, runSpacing: 4, children: [
            _key(ForkColors.now, '${_tracking ? 'As you were' : 'As you are'}: ${paceText(d, l.id, l.now)}'),
            if (moved) _key(color, '${_tracking ? 'What you chose' : 'If you change'}: ${paceText(d, l.id, v)}'),
            if (_tracking) _key(ForkColors.text, 'You, since you chose'),
          ]),
        ),
        if (moved && !_tracking)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              shows! <= _days ? gain < 0 ? 'By about ${shortEnd(addDays(d.origin, shows))} the slide is bigger than your usual ups and downs.' : 'Keep it up until about ${shortEnd(addDays(d.origin, shows))} and it\'s bigger than your usual ups and downs.' : 'This change is smaller than your usual ups and downs, so it would be hard to notice by then.',
              style: const TextStyle(color: ForkColors.muted, fontSize: 12.5, height: 1.35),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Row(children: [
            for (final x in chips)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _NightChip(label: '${x.info.emoji} ${x.info.label}', selected: x.id == l.id, onTap: () => setState(() { _focus = x.id; _at = null; })),
              ),
          ]),
        ),
      ]),
    );
  }

  Widget _key(Color c, String s) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 14, height: 3, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Flexible(child: Text(s, style: const TextStyle(color: ForkColors.text, fontSize: 12))),
      ]);

  // -------------------------------------------------------------- controls

  Widget _controls(FuturesData d, Palette p) {
    final hs = horizons(d.today);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GlassCard(
        radius: 24,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('What would you change?'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in futurePresets)
              if (changed(d, f.apply(d)).isNotEmpty) _choice(p, f.label, _preset == f.id, () => _pick(f)),
          ]),
          const SizedBox(height: 10),
          for (final l in d.levers) _slider(d, l, p),
          if (d.missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Log ${joinWords([for (final m in d.missing) m.needs])} for a week to change ${d.missing.length == 1 ? 'that' : 'those'} here too.', style: TextStyle(color: p.muted, fontSize: 12.5)),
            ),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        radius: 24,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('How far ahead?'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, h) in hs.indexed)
              _choice(p, h.$1, _horizon == i, () => setState(() {
                    _horizon = i;
                    _at = null;
                  })),
          ]),
        ]),
      ),
    ]);
  }

  Widget _choice(Palette p, String label, bool on, VoidCallback tap) => ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: p.accent,
        labelStyle: TextStyle(color: on ? p.onAccent : p.text, fontWeight: FontWeight.w600, fontSize: 13),
        onSelected: (_) => tap(),
      );

  Widget _slider(FuturesData d, Lever l, Palette p) {
    final v = _shown[l.id]!.clamp(l.min, l.max);
    final g = l.gainPerDay(v);
    final c = g > 1e-9 ? p.accent2 : g < -1e-9 ? p.bad : p.muted;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(l.info.emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 8),
          Expanded(child: Text(l.info.label, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          Flexible(child: Text(paceText(d, l.id, v), textAlign: TextAlign.right, style: TextStyle(color: g == 0 ? p.text : c, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular))),
        ]),
        SizedBox(
          height: 34,
          child: Stack(alignment: Alignment.center, children: [
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                activeTrackColor: p.text.withValues(alpha: 0.14),
                inactiveTrackColor: p.text.withValues(alpha: 0.14),
                thumbColor: g == 0 ? p.accent : c,
                overlayColor: c.withValues(alpha: 0.14),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10, elevation: 2),
                trackShape: _FromNowTrack(now: (l.now - l.min) / (l.max - l.min), color: c, tick: p.text),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                value: v,
                min: l.min,
                max: l.max,
                semanticFormatterCallback: (x) => paceText(d, l.id, l.snap(x)),
                onChanged: (x) => _slide(l, x),
              ),
            ),
          ]),
        ),
        Text('Now ${paceText(d, l.id, l.now)}', style: TextStyle(color: p.faint, fontSize: 12)),
      ]),
    );
  }

  // ---------------------------------------------------------------- ledger

  Widget _ledger(FuturesData d, Palette p) {
    final ls = changed(d, _shown);
    if (ls.isEmpty) return const SizedBox.shrink();
    Widget cell(String s, Color c, {FontWeight w = FontWeight.w700}) => Expanded(
          flex: 4,
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(s, style: TextStyle(color: c, fontWeight: w, fontSize: 16, fontFeatures: AppType.tabular))),
        );
    return GlassCard(
      radius: 24,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CardTitle('By ${dayMonthYear(_until)}'),
        Row(children: [
          const Expanded(flex: 5, child: SizedBox()),
          Expanded(flex: 4, child: Text(_tracking ? 'As you were' : 'As you are', textAlign: TextAlign.right, style: TextStyle(color: p.muted, fontSize: 12))),
          const SizedBox(width: 12),
          Expanded(flex: 4, child: Text(_tracking ? 'What you chose' : 'If you change', textAlign: TextAlign.right, style: TextStyle(color: p.muted, fontSize: 12))),
        ]),
        for (final l in ls)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(flex: 5, child: Text('${l.info.emoji}  ${totalLabel(l.id)}', style: TextStyle(color: p.text, fontSize: 14))),
              cell(totalText(d, l, l.now, _days), p.muted, w: FontWeight.w500),
              const SizedBox(width: 12),
              cell(totalText(d, l, _shown[l.id]!, _days), l.gainPerDay(_shown[l.id]!) > 0 ? p.text : p.bad),
            ]),
          ),
      ]),
    );
  }

  // ------------------------------------------------------------ on the way

  Widget _onTheWay(FuturesData d, Palette p) {
    final ms = highlights(milestones(d, _to, _days));
    if (ms.isEmpty) return const SizedBox.shrink();
    String against(Milestone m) {
      if (m.onlyHere) return 'Only on this road';
      final s = m.sooner;
      if (s == null) return 'Never, the way things are';
      if (s == 0) return 'Same day either way';
      return '${_span(s.abs())} ${s > 0 ? 'sooner' : 'later'} than the way you\'re going';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        radius: 24,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('On the way'),
          for (final (i, m) in ms.indexed)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(width: 74, child: Padding(padding: const EdgeInsets.only(top: 1), child: Text(shortEnd(addDays(d.origin, m.day)), style: TextStyle(color: p.muted, fontSize: 12, fontFeatures: AppType.tabular)))),
                Column(children: [
                  Container(width: 11, height: 11, margin: const EdgeInsets.only(top: 3), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: p.accent2, width: 2))),
                  if (i < ms.length - 1) Expanded(child: Container(width: 1.5, color: p.accent2.withValues(alpha: 0.35))),
                ]),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m.emoji} ${m.text}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600, height: 1.3)),
                      const SizedBox(height: 2),
                      Text(against(m), style: TextStyle(color: (m.sooner ?? 1) >= 0 ? p.good : p.bad, fontSize: 12.5)),
                    ]),
                  ),
                ),
              ]),
            ),
        ]),
      ),
    );
  }

  // ------------------------------------------------------- already like this

  Widget _lived(FuturesData d, Palette p) {
    if (_tracking || changed(d, _to, betterOnly: true).isEmpty) return const SizedBox.shrink();
    final l = livedDays(d, _to);
    if (l.of < futuresMinDays) return const SizedBox.shrink();
    final n = l.days.length;
    final String head, body;
    if (n > 0) {
      head = 'You\'ve already lived $n ${n == 1 ? 'day' : 'days'} like this.';
      final m = l.mood;
      String f(double x) => x.toStringAsFixed(1);
      body = [
        n == 1 ? 'It was ${shortDate(l.days.last)}.' : 'Out of ${l.of}, the latest on ${shortDate(l.days.last)}.',
        switch (l.moodSays) {
          'up' => 'Your mood averaged ${f(m!.meanA)} on them, against ${f(m.meanB)} on the rest.',
          'down' => 'Your mood was lower on them, ${f(m!.meanA)} against ${f(m.meanB)}, so go easy.',
          'same' => 'Your mood was about the same as on other days.',
          _ => '',
        },
      ].where((s) => s.isNotEmpty).join(' ');
    } else {
      head = 'This would be a new kind of day for you.';
      final near = l.closest == null ? 'None of your last ${l.of} days came close. A smaller step might be easier to keep.' : '${shortDate(l.closest!)} came closest, with ${l.closestMet} of these ${l.wanted} changes.';
      body = l.wanted > 3 ? '$near Starting with two or three is easier to keep.' : near;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: HeroGlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('IS IT REALISTIC?', style: AppType.kicker(p.muted)),
          const SizedBox(height: 8),
          Text(head, style: AppType.serif(size: 21, color: p.text)),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: p.muted, height: 1.4)),
        ]),
      ),
    );
  }

  Widget _howItWorks(FuturesData d, Palette p) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
        child: Text(
          'Worked out on your phone: your daily average over the 8 weeks to ${shortDate(addDays(d.origin, -1))}, times the days ahead. It shows what a pace adds up to, not a promise. '
          'The 8 weeks on the left of the picture are zoomed in so you can see your ups and downs. '
          'Distances assume 75 cm a step. Extras leave out rent, bills, education, health and family.',
          style: TextStyle(color: p.faint, fontSize: 12, height: 1.45),
        ),
      );

  // --------------------------------------------------------------- progress

  Widget _progress(FuturesData d, Palette p) {
    final g = progressOf(_chosen!, d.since, d.today);
    return GlassCard(
      radius: 24,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(g.arrived ? 'YOU MADE IT TO THE DAY' : 'DAY ${g.day} OF ${g.total}', style: AppType.kicker(p.muted)),
        const SizedBox(height: 8),
        Text(g.says, style: AppType.serif(size: 22, color: p.text)),
        const SizedBox(height: 16),
        RoadBar(share: g.share),
        const SizedBox(height: 8),
        for (final x in g.parts)
          if (d.lever(x.id) != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                Text(d.lever(x.id)!.info.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.actual == null ? d.lever(x.id)!.info.label : paceText(d, x.id, x.actual!), style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                    Text(x.actual == null ? 'Logged ${x.days} of 3 days needed' : 'from ${paceText(d, x.id, x.from)}, aiming for ${paceText(d, x.id, x.to)}', style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                ),
                if (x.share != null) Text('${(x.share! * 100).round()}%', style: TextStyle(color: x.share! >= 0.6 ? p.good : p.text, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular)),
              ]),
            ),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: OutlinedButton(onPressed: () => _load(again: true), child: const Text('Look at the roads again'))),
      ]),
    );
  }
}

/// "14 Mar", or "Mar 2028" further out than next year.
String shortEnd(String iso) {
  final d = parseIso(iso);
  final m = monthNames[d.month - 1].substring(0, 3);
  return d.year == parseIso(todayIso()).year ? '${d.day} $m' : "${d.day} $m '${(d.year % 100).toString().padLeft(2, '0')}";
}

String _span(int days) {
  if (days < 14) return '$days ${days == 1 ? 'day' : 'days'}';
  if (days < 60) return '${(days / 7).round()} weeks';
  if (days < 700) return '${(days / 30.44).round()} months';
  return '${(days / 365.25).round()} years';
}

/// Where you are between the two roads: the old one on the left, the one you chose on the right.
class RoadBar extends StatelessWidget {
  const RoadBar({super.key, required this.share, this.labels = true});
  final double? share;
  final bool labels;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = share;
    return Semantics(
      label: s == null ? 'Not enough days yet' : '${(s * 100).round()}% of the way to the future you chose',
      excludeSemantics: true,
      child: Column(children: [
        SizedBox(
          height: 18,
          child: LayoutBuilder(builder: (context, c) {
            return Stack(alignment: Alignment.centerLeft, children: [
              Container(
                height: 6,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), gradient: LinearGradient(colors: [p.text.withValues(alpha: 0.16), p.accent2])),
              ),
              if (s != null)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: s),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (context, t, _) => Transform.translate(
                    offset: Offset((c.maxWidth - 18) * t, 0),
                    child: Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent, border: Border.all(color: p.surface, width: 3), boxShadow: [BoxShadow(color: p.shadow, blurRadius: 6)])),
                  ),
                ),
            ]);
          }),
        ),
        if (labels) ...[
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Old road', style: TextStyle(color: p.muted, fontSize: 12)),
            Text('The one you chose', style: TextStyle(color: p.muted, fontSize: 12)),
          ]),
        ],
      ]),
    );
  }
}

class _NightChip extends StatelessWidget {
  const _NightChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? ForkColors.text : Colors.white.withValues(alpha: 0.09),
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Text(label, style: TextStyle(color: selected ? ForkColors.top : ForkColors.text, fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      );
}

/// A slider track coloured from "now" to where you've moved it, with a tick at now.
class _FromNowTrack extends RoundedRectSliderTrackShape {
  const _FromNowTrack({required this.now, required this.color, required this.tick});
  final double now;
  final Color color, tick;

  @override
  void paint(PaintingContext context, Offset offset,
      {required RenderBox parentBox, required SliderThemeData sliderTheme, required Animation<double> enableAnimation, required TextDirection textDirection, required Offset thumbCenter, Offset? secondaryOffset, bool isDiscrete = false, bool isEnabled = false, double additionalActiveTrackHeight = 0}) {
    super.paint(context, offset,
        parentBox: parentBox,
        sliderTheme: sliderTheme,
        enableAnimation: enableAnimation,
        textDirection: textDirection,
        thumbCenter: thumbCenter,
        secondaryOffset: secondaryOffset,
        isDiscrete: isDiscrete,
        isEnabled: isEnabled,
        additionalActiveTrackHeight: 0);
    final r = getPreferredRect(parentBox: parentBox, offset: offset, sliderTheme: sliderTheme, isEnabled: isEnabled, isDiscrete: isDiscrete);
    final at = textDirection == TextDirection.rtl ? r.right - r.width * now : r.left + r.width * now;
    context.canvas.drawRRect(RRect.fromLTRBR(math.min(at, thumbCenter.dx), r.top, math.max(at, thumbCenter.dx), r.bottom, const Radius.circular(2)), Paint()..color = color);
    context.canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(at, r.center.dy), width: 3, height: 14), const Radius.circular(2)), Paint()..color = tick.withValues(alpha: 0.55));
  }
}
