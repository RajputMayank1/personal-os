import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/share_file.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../pro/pro_gate.dart';
import 'card_paint.dart';
import 'share_widgets.dart';

/// Year Wrapped: your year as a story of cards. Tap through, then share one
/// card or all of them. Mood, sleep and money cards stay out of "Share all"
/// unless you switch them on, and habit names are hidden unless you ask.
class WrappedScreen extends StatefulWidget {
  const WrappedScreen({super.key, this.year});
  final int? year;

  @override
  State<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends State<WrappedScreen> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Map<String, dynamic>? _data;
  String? _error;
  int? _year;
  int _index = 0;
  bool _habitNames = false, _showName = false, _withPrivate = false, _busy = false;
  String _themeId = 'mix';

  @override
  void initState() {
    super.initState();
    _year = widget.year;
    _load();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    final r = await Server.call('wrapped', {if (_year != null) 'year': _year});
    if (!mounted) return;
    setState(() {
      if (r['ok'] == true) {
        _data = r;
        _year = (r['year'] as num).toInt();
        _index = 0;
      } else {
        _error = '${r['error'] ?? 'Something went wrong'}';
      }
    });
    _anim.forward(from: 0);
  }

  List<Slide> get _slides => [for (final s in (_data?[_habitNames ? 'named' : 'slides'] as List? ?? const [])) Slide.fromJson(Map<String, dynamic>.from(s as Map))];
  ShareTheme _themeFor(int i) => _themeId == 'mix' ? shareThemes[i % shareThemes.length] : shareTheme(_themeId);
  String? get _name => _showName ? (_data?['name'] as String?) : null;
  /// Pro gets every card and no SelfStacker mark; free gets the main cards.
  bool get _pro => _data?['pro'] == true;
  int get _locked => (_data?['locked'] as num?)?.toInt() ?? 0;

  void _go(int d) {
    final n = _slides.length;
    final next = (_index + d).clamp(0, n - 1);
    if (next == _index) return;
    setState(() => _index = next);
    _anim.forward(from: 0);
  }

  Future<void> _shareOne() async {
    final s = _slides[_index];
    setState(() => _busy = true);
    try {
      final png = await renderPng(wrappedW.toInt(), wrappedH.toInt(), (c) => paintSlide(c, s, _themeFor(_index), year: _year!, name: _name, brand: !_pro));
      await shareImages([('selfstacker-$_year-${s.id}.png', png)], caption: 'My $_year with SelfStacker');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareAll() async {
    final slides = _slides;
    setState(() => _busy = true);
    try {
      final files = <(String, Uint8List)>[];
      for (final (i, s) in slides.indexed) {
        if (s.private && !_withPrivate) continue;
        files.add(('selfstacker-$_year-${(i + 1).toString().padLeft(2, '0')}-${s.id}.png', await renderPng(wrappedW.toInt(), wrappedH.toInt(), (c) => paintSlide(c, s, _themeFor(i), year: _year!, name: _name, brand: !_pro))));
      }
      await shareImages(files, caption: 'My $_year with SelfStacker');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = _data;
    final earliest = (d?['earliest'] as num?)?.toInt();
    final thisYear = (d?['thisYear'] as num?)?.toInt();
    return AreaPage(
      title: _year == null ? 'Year Wrapped' : '$_year Wrapped',
      actions: [
        if (d != null && earliest != null && _year! > earliest)
          IconButton(
            tooltip: 'Previous year',
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              _year = _year! - 1;
              _load();
            },
          ),
        if (d != null && thisYear != null && _year! < thisYear)
          IconButton(
            tooltip: 'Next year',
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              _year = _year! + 1;
              _load();
            },
          ),
      ],
      body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    const SizedBox(height: 12),
                    OutlinedButton(onPressed: _load, child: const Text('Try again')),
                  ]),
                ),
              )
            : d == null
            ? const Center(child: CircularProgressIndicator())
            : d['empty'] == true
            ? EmptyState(emoji: '🗓️', title: 'Nothing logged in $_year yet', hint: 'Check in, tick a habit or start a focus session, and your Wrapped fills itself in as the year goes on.')
            : _story(context, d),
    );
  }

  Widget _story(BuildContext context, Map<String, dynamic> d) {
    final p = context.pal;
    final slides = _slides;
    final i = _index.clamp(0, slides.length - 1);
    final s = slides[i];
    final shareCount = slides.where((s) => _withPrivate || !s.private).length;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
      Text(d['partial'] == true ? 'Your year so far, as a story. Tap through, then share the cards you like.' : 'Your year, as a story. Tap through, then share the cards you like.', style: TextStyle(color: p.muted, fontSize: 13)),
      const SizedBox(height: 12),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Stack(children: [
            AnimatedBuilder(
              animation: _anim,
              builder: (_, _) => CardCanvas(width: wrappedW, height: wrappedH, paint: (c) => paintSlide(c, s, _themeFor(i), year: _year!, name: _name, at: _anim.value, brand: !_pro)),
            ),
            // Story progress.
            Positioned(
              left: 12,
              right: 12,
              top: 10,
              child: Row(children: [
                for (var k = 0; k < slides.length; k++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: k <= i ? 0.9 : 0.3), borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
              ]),
            ),
            Positioned.fill(
              child: Row(children: [
                Expanded(child: Semantics(button: true, label: 'Previous card', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _go(-1)))),
                Expanded(flex: 2, child: Semantics(button: true, label: 'Next card', child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _go(1)))),
              ]),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Center(child: Text('Card ${i + 1} of ${slides.length}${s.private ? ' · private' : ''}', style: TextStyle(color: p.muted, fontSize: 12))),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(onPressed: _busy ? null : _shareOne, icon: const Icon(Icons.ios_share, size: 18), label: const Text('Share this card')),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(onPressed: _busy || shareCount == 0 ? null : _shareAll, icon: const Icon(Icons.collections_outlined, size: 18), label: Text('Share all $shareCount')),
        ),
      ]),
      const SizedBox(height: 14),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Style'),
          ThemePicker(value: _themeId, withMix: true, onChanged: (id) => setState(() => _themeId = id)),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          SwitchListTile(
            value: _withPrivate,
            onChanged: (v) => setState(() => _withPrivate = v),
            title: const Text('Mood, sleep and money in Share all'),
            subtitle: const Text('Off by default. You can still share one of those cards on its own'),
          ),
          if (d['hasHabits'] == true)
            SwitchListTile(
              value: _habitNames,
              onChanged: (v) => setState(() => _habitNames = v),
              title: const Text('Show habit names'),
              subtitle: const Text('Off: they show as Habit #1, #2, #3'),
            ),
          if (d['name'] != null) SwitchListTile(value: _showName, onChanged: (v) => setState(() => _showName = v), title: const Text('Show my name'), subtitle: Text('${d['name']}')),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('Cards'),
          for (final (k, c) in slides.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              selected: k == i,
              leading: Text('${k + 1}', style: TextStyle(color: p.muted, fontFeatures: const [FontFeature.tabularFigures()])),
              title: Text(c.kicker, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: c.title == null ? null : Text(c.title!, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: c.private ? Icon(Icons.lock_outline, size: 16, color: p.muted) : null,
              onTap: () {
                setState(() => _index = k);
                _anim.forward(from: 0);
              },
            ),
          if (_locked > 0)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.lock_outline, size: 18, color: p.accent),
              title: Text('$_locked more cards with Pro'),
              subtitle: const Text('Workouts, deep work, reading, mood, sleep, money and your year in pixels, without the SelfStacker mark'),
              onTap: () => openPro(context),
            ),
        ]),
      ),
    ]);
  }
}
