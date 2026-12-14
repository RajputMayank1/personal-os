import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../habits/habits_store.dart';
import '../voice/voice_note_screen.dart';
import 'parse.dart';
import 'quicklog_save.dart';

/// "ran 5k, felt great, spent 200 on lunch": shows what was understood,
/// lets you untick anything, then files each piece in its place.
class QuickLogCard extends StatefulWidget {
  const QuickLogCard({super.key, required this.habits, required this.onSaved});
  final HabitsStore habits;
  final VoidCallback onSaved;

  @override
  State<QuickLogCard> createState() => _QuickLogCardState();
}

class _QuickLogCardState extends State<QuickLogCard> {
  final _c = TextEditingController();
  Parsed? _parsed;
  final _off = <int>{};
  bool _busy = false, _thinking = false;
  String? _aiText; // the text the AI read, while it's unchanged

  Future<void> _askAi() async {
    // Free gets a few AI reads a day; the server counts them and says when they're used up.
    setState(() => _thinking = true);
    final text = _c.text;
    final r = await Server.call('parse', {
      'text': text,
      'habits': [for (final h in widget.habits.habits) {'id': h.id, 'name': h.name, 'kind': h.kind}],
    });
    if (!mounted) return;
    setState(() {
      _thinking = false;
      if (r['ok'] == true && r['parsed'] is Map) {
        _parsed = parsedFromJson(Map<String, dynamic>.from(r['parsed'] as Map));
        _aiText = text;
        _off.clear();
      }
    });
    if (r['ok'] != true) toast(context, '${r['error'] ?? "Couldn't reach the AI."}');
  }

  Future<void> _talk() async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => VoiceNoteScreen(habits: widget.habits)));
    if (saved == true) widget.onSaved();
  }

  void _read() {
    final refs = [for (final h in widget.habits.habits) HabitRef(h.id, h.name, h.kind)];
    setState(() {
      _aiText = null;
      _parsed = _c.text.trim().isEmpty ? null : parseLog(_c.text, habits: refs);
      _off.clear();
    });
  }

  Future<void> _save() async {
    final items = [for (var i = 0; i < _parsed!.items.length; i++) if (!_off.contains(i)) _parsed!.items[i]];
    if (items.isEmpty) return;
    setState(() => _busy = true);
    try {
      final msg = await saveQuickLog(items);
      if (!mounted) return;
      toast(context, msg);
      _c.clear();
      setState(() => _parsed = null);
      widget.onSaved();
    } catch (e) {
      if (mounted) toast(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final parsed = _parsed;
    return GlassCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const CardTitle('Quick log'),
        TextField(
          controller: _c,
          minLines: 1,
          maxLines: 4,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) {
            if (_aiText != null && _c.text != _aiText) _aiText = null;
            if (_parsed != null) _read();
          },
          decoration: InputDecoration(
            hintText: 'ran 5k, felt great, spent 200 on lunch',
            counterText: '',
            prefixIcon: IconButton(icon: const Icon(Icons.mic_none), tooltip: 'Talk about your day', onPressed: _talk),
            suffixIcon: IconButton(icon: const Icon(Icons.auto_awesome), tooltip: 'Read it', onPressed: _read),
          ),
          onSubmitted: (_) => _read(),
        ),
        if (parsed != null) ...[
          const SizedBox(height: 10),
          if (parsed.items.isEmpty) Text("Couldn't find anything to log in that. Try “spent 200 on lunch” or “slept 11 to 7”.", style: TextStyle(color: p.muted, fontSize: 13)),
          for (var i = 0; i < parsed.items.length; i++)
            CheckboxListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: !_off.contains(i),
              onChanged: (v) => setState(() => v == true ? _off.remove(i) : _off.add(i)),
              title: Text('${parsed.items[i].icon}  ${parsed.items[i].label}', style: TextStyle(color: p.text)),
              subtitle: Text('“${parsed.items[i].source}”', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          if (_aiText != null) Text('The AI read this. Untick anything that\'s wrong.', style: TextStyle(color: p.muted, fontSize: 12)),
          if (parsed.unknown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Not sure about: ${parsed.unknown.map((u) => '“$u”').join(', ')}', style: TextStyle(color: p.muted, fontSize: 12)),
            ),
          if (Pro.ai && parsed.unknown.isNotEmpty && _aiText == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(onPressed: _thinking ? null : _askAi, icon: const Icon(Icons.auto_awesome, size: 18), label: Text(_thinking ? 'Reading…' : 'Ask AI to read it')),
            ),
          if (parsed.items.isNotEmpty) ...[
            const SizedBox(height: 8),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save ${parsed.items.length - _off.length}')),
          ],
        ],
      ]),
    );
  }
}
