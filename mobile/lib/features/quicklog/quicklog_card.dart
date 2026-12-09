import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../habits/habits_store.dart';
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
  bool _busy = false;

  void _read() {
    final refs = [for (final h in widget.habits.habits) HabitRef(h.id, h.name, h.kind)];
    setState(() {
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
          onChanged: (_) => _parsed == null ? null : _read(),
          decoration: InputDecoration(
            hintText: 'ran 5k, felt great, spent 200 on lunch',
            counterText: '',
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
          if (parsed.unknown.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Not sure about: ${parsed.unknown.map((u) => '“$u”').join(', ')}', style: TextStyle(color: p.muted, fontSize: 12)),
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
