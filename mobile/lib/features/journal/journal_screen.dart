import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../checkin/checkin_screen.dart';

const _sections = {'went_well': '🏆 Wins', 'grateful_for': '🙏 Grateful for', 'could_improve': "🔁 I'd do differently", 'note': '📝 Note'};

/// Wins, gratitude and reflections from every check-in, searchable.
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});
  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> with Loader {
  List<DailyEntry> _entries = [];
  String _q = '';
  String? _only;

  @override
  Future<void> fetch() async {
    final t = todayIso();
    _entries = (await Api.instance.entries(addDays(t, -730), t)).where((e) => _sections.keys.any((k) => (e.text(k) ?? '').isNotEmpty)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final q = _q.toLowerCase();
    final shown = _entries.where((e) => _sections.keys.any((k) => (_only == null || _only == k) && (e.text(k) ?? '').toLowerCase().contains(q) && (e.text(k) ?? '').isNotEmpty)).toList();
    final wins = _entries.where((e) => (e.text('went_well') ?? '').isNotEmpty).length;
    return AreaPage(
      title: 'Journal',
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              TextField(
                onChanged: (v) => setState(() => _q = v.trim()),
                decoration: const InputDecoration(hintText: 'Search your journal', prefixIcon: Icon(Icons.search)),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  ChoiceChip(label: const Text('All'), selected: _only == null, onSelected: (_) => setState(() => _only = null)),
                  for (final s in _sections.entries) ...[const SizedBox(width: 6), ChoiceChip(label: Text(s.value), selected: _only == s.key, onSelected: (_) => setState(() => _only = s.key))],
                ]),
              ),
              const SizedBox(height: 8),
              Text('${_entries.length} days written · $wins with wins', style: TextStyle(color: p.muted, fontSize: 12)),
              const SizedBox(height: 10),
              if (_entries.isEmpty) const EmptyState(emoji: '📔', title: 'Your journal fills up from check-ins', hint: 'Write a win, something you’re grateful for, or a note in tonight’s check-in.'),
              if (_entries.isNotEmpty && shown.isEmpty) Text('Nothing matches “$_q”.', style: TextStyle(color: p.muted)),
              for (final e in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckinScreen(date: e.date))).then((_) => reload()),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(longDate(e.date), style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w600)),
                      for (final s in _sections.entries)
                        if ((e.text(s.key) ?? '').isNotEmpty && (_only == null || _only == s.key))
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s.value, style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13)),
                              const SizedBox(height: 2),
                              _Highlight(text: e.text(s.key)!, q: q),
                            ]),
                          ),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight({required this.text, required this.q});
  final String text;
  final String q;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final style = TextStyle(color: p.text, height: 1.4);
    if (q.isEmpty) return Text(text, style: style);
    final spans = <TextSpan>[];
    final lower = text.toLowerCase();
    var i = 0;
    while (true) {
      final j = lower.indexOf(q, i);
      if (j < 0) break;
      spans.add(TextSpan(text: text.substring(i, j)));
      spans.add(TextSpan(text: text.substring(j, j + q.length), style: TextStyle(backgroundColor: p.accent.withValues(alpha: 0.25), fontWeight: FontWeight.w600)));
      i = j + q.length;
    }
    spans.add(TextSpan(text: text.substring(i)));
    return Text.rich(TextSpan(style: style, children: spans));
  }
}
