import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import 'memories_calc.dart';
import 'memories_data.dart';
import 'private_store.dart';

/// Letters to future you: sealed until the day you chose, then they open.
class LettersScreen extends StatefulWidget {
  const LettersScreen({super.key, this.openId});

  /// Opens this letter straight away (from the Today card).
  final String? openId;
  @override
  State<LettersScreen> createState() => _LettersScreenState();
}

class _LettersScreenState extends State<LettersScreen> {
  List<Letter> _all = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      final l = _all.where((l) => l.id == widget.openId).firstOrNull;
      if (l != null && mounted) _read(l);
    });
  }

  Future<void> _load() async {
    final l = await Memories.letters();
    l.sort((a, b) => a.opensOn.compareTo(b.opensOn));
    if (mounted) {
      setState(() {
        _all = l;
        _loading = false;
      });
    }
  }

  Future<void> _write() async {
    final title = TextEditingController();
    final body = TextEditingController();
    var days = 90;
    final t = todayIso();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Dear future me…', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: context.pal.text)),
              const SizedBox(height: 4),
              Text('Write about now: what you hope for, what you\'re scared of, what you\'re working on. You can\'t read it again until it opens.', style: TextStyle(color: context.pal.muted, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(controller: title, maxLength: 60, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Title (optional)')),
              TextField(controller: body, minLines: 6, maxLines: 14, maxLength: 5000, autofocus: true, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(hintText: 'Hey, it\'s me from today…')),
              const SizedBox(height: 8),
              Wrap(spacing: 6, children: [
                for (final (d, l) in letterChoices) ChoiceChip(label: Text(l), selected: days == d, onSelected: (_) => set(() => days = d)),
              ]),
              const SizedBox(height: 6),
              Text('Opens on ${longDate(addDays(t, days))}', style: TextStyle(color: context.pal.muted, fontSize: 12)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => body.text.trim().isEmpty ? null : Navigator.pop(context, true),
                  icon: const Icon(Icons.lock_outline),
                  label: const Text('Seal the letter'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    _all.add(Letter(id: PrivateStore.newId(), writtenOn: t, opensOn: addDays(t, days), title: title.text.trim().isEmpty ? 'Letter from ${shortDate(t)}' : title.text.trim(), body: body.text.trim()));
    await Memories.saveLetters(_all);
    await MemoryReminders.apply();
    if (mounted) toast(context, 'Sealed ✉️ See you on ${shortDate(addDays(t, days))}');
    _load();
  }

  Future<void> _read(Letter l) async {
    final t = todayIso();
    if (l.sealed(t)) {
      toast(context, '🔒 ${letterCountdown(l, t)}. No peeking.');
      return;
    }
    if (l.openedOn == null) {
      l.openedOn = t;
      await Memories.saveLetters(_all);
      setState(() {});
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AreaPage(
          title: l.title,
          actions: [
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                _all.remove(l);
                await Memories.saveLetters(_all);
                if (context.mounted) Navigator.pop(context);
                _load();
              },
            ),
          ],
          body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 40), children: [
            Text('Written on ${longDate(l.writtenOn)}', style: TextStyle(color: context.pal.muted, fontSize: 13)),
            const SizedBox(height: 16),
            Text(l.body, style: TextStyle(color: context.pal.text, fontSize: 17, height: 1.5)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = todayIso();
    final sealed = _all.where((l) => l.sealed(t)).toList();
    final open = _all.where((l) => !l.sealed(t)).toList().reversed.toList();
    return AreaPage(
      title: 'Letters to future you',
      fab: AddFab(onPressed: _write, label: 'Write'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 110), children: [
              if (_all.isEmpty)
                EmptyState(
                  emoji: '✉️',
                  title: 'Write to yourself',
                  hint: 'Seal a letter for 30 days, 3 months or a year from now. SelfStacker tells you when it opens.',
                  action: FilledButton.icon(onPressed: _write, icon: const Icon(Icons.edit_outlined), label: const Text('Write the first one')),
                ),
              if (open.isNotEmpty) ...[const CardTitle('Opened'), for (final l in open) _tile(p, l, t), const SizedBox(height: 12)],
              if (sealed.isNotEmpty) ...[const CardTitle('Sealed'), for (final l in sealed) _tile(p, l, t)],
            ]),
    );
  }

  Widget _tile(Palette p, Letter l, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GlassCard(
          onTap: () => _read(l),
          child: Row(children: [
            GradientIcon(l.sealed(t) ? '🔒' : (l.openedOn == null ? '💌' : '✉️'), size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                Text('Written ${shortDate(l.writtenOn)} · ${l.sealed(t) ? letterCountdown(l, t) : l.openedOn == null ? 'Ready to open' : 'Opened ${shortDate(l.openedOn!)}'}', style: TextStyle(color: p.muted, fontSize: 12)),
              ]),
            ),
            if (l.ready(t)) Pill('New', color: p.accent),
          ]),
        ),
      );
}
