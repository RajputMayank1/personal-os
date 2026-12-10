import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/share_file.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'card_paint.dart';
import 'share_widgets.dart';
import 'wrapped_screen.dart';

const _max = 6;

/// Share your progress: a card for the month with the numbers you pick, in
/// story, post or square size. Mood, sleep and money start switched off, and
/// money only ever shows as a savings rate.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, this.month});
  final String? month;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  String? _month;
  List<ShareMetric> _metrics = [];
  List<ShareDay> _days = [];
  List<String> _selected = [];
  CardFormat _format = cardFormats.first;
  String _themeId = shareThemes.first.id;
  bool _showName = false, _showDays = true, _busy = false;

  @override
  void initState() {
    super.initState();
    _month = widget.month;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = null;
    });
    final r = await Server.call('share', {if (_month != null) 'month': _month});
    if (!mounted) return;
    setState(() {
      if (r['ok'] != true) {
        _error = '${r['error'] ?? 'Something went wrong'}';
        return;
      }
      _data = r;
      _month = '${r['month']}';
      _metrics = [for (final m in r['metrics'] as List) ShareMetric.fromJson(Map<String, dynamic>.from(m as Map))];
      _days = [for (final d in r['daily'] as List) ShareDay.fromJson(Map<String, dynamic>.from(d as Map))];
      _selected = _metrics.where((m) => !m.private).take(_max).map((m) => m.id).toList();
    });
  }

  void _paint(Canvas c) {
    final d = _data!;
    final input = Map<String, dynamic>.from(d['input'] as Map);
    final partial = d['partial'] == true;
    paintShareCard(
      c,
      _format,
      shareTheme(_themeId),
      title: '${d['period']}',
      subtitle: partial ? 'My month so far' : 'My month',
      name: _showName ? d['name'] as String? : null,
      hero: heroOf(input, _selected),
      metrics: _metrics.where((m) => _selected.contains(m.id)).toList(),
      days: _showDays ? _days : null,
    );
  }

  void _toggle(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else if (_selected.length >= _max) {
        toast(context, 'Up to $_max on one card. Switch one off first.');
      } else {
        // Keep the card's order, not the order they were tapped.
        _selected = [for (final m in _metrics) if (m.id == id || _selected.contains(m.id)) m.id];
      }
    });
  }

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final png = await renderPng(_format.w.toInt(), _format.h.toInt(), _paint);
      await shareImages([('selfstacker-$_month-${_format.id}.png', png)], caption: 'My ${_data!['period']} with SelfStacker');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final d = _data;
    return AreaPage(
      title: 'Share your progress',
      actions: [
        IconButton(tooltip: 'Year Wrapped', icon: const Icon(Icons.auto_awesome_outlined), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WrappedScreen()))),
        if (d != null)
          IconButton(
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              _month = '${d['prev']}';
              _load();
            },
          ),
        if (d != null && d['next'] != null)
          IconButton(
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              _month = '${d['next']}';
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
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              Text('${d['period']}${d['partial'] == true ? ' so far' : ''}. Pick what to show, then post it anywhere.', style: TextStyle(color: p.muted, fontSize: 13)),
              const SizedBox(height: 12),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: _format.id == 'story' ? 340 : 420),
                  child: Semantics(label: 'Preview of your ${d['period']} progress card', child: CardCanvas(width: _format.w, height: _format.h, paint: _paint)),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: _busy ? null : _share, icon: const Icon(Icons.ios_share, size: 18), label: const Text('Share card')),
              const SizedBox(height: 14),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('Size'),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: [for (final f in cardFormats) ButtonSegment(value: f.id, label: Text(f.label), tooltip: f.hint)],
                    selected: {_format.id},
                    onSelectionChanged: (s) => setState(() => _format = cardFormats.firstWhere((f) => f.id == s.first)),
                  ),
                  const SizedBox(height: 6),
                  Text(_format.hint, style: TextStyle(color: p.muted, fontSize: 12)),
                  const SizedBox(height: 14),
                  const CardTitle('Style'),
                  ThemePicker(value: _themeId, onChanged: (id) => setState(() => _themeId = id)),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CardTitle('What to show', trailing: Text('${_selected.length} of $_max', style: TextStyle(color: p.muted, fontSize: 12))),
                  if (_metrics.isEmpty) Text('Nothing logged this month yet.', style: TextStyle(color: p.muted)),
                  for (final m in _metrics)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _selected.contains(m.id),
                      onChanged: (_) => _toggle(m.id),
                      title: Row(children: [
                        Text(m.value, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(width: 8),
                        Flexible(child: Text(m.label, style: TextStyle(color: p.muted), overflow: TextOverflow.ellipsis)),
                        if (m.private) ...[const SizedBox(width: 6), Icon(Icons.lock_outline, size: 14, color: p.muted, semanticLabel: 'Private, off unless you switch it on')],
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              GlassCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  SwitchListTile(value: _showDays, onChanged: (v) => setState(() => _showDays = v), title: const Text('Day-by-day strip'), subtitle: const Text('One bar per day, brighter when you kept more habits')),
                  if (d['name'] != null) SwitchListTile(value: _showName, onChanged: (v) => setState(() => _showName = v), title: const Text('Show my name'), subtitle: Text('${d['name']}')),
                ]),
              ),
            ]),
    );
  }
}
