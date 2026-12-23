import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/glass.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../../data/supabase_api.dart' show friendlyError;
import '../memories/memories_calc.dart';
import '../memories/memories_data.dart';
import '../memories/private_store.dart';
import 'futures_calc.dart';
import 'futures_data.dart';

/// Choosing a future: the habits that get you there, and a letter that opens
/// on the last day. Returns true once it's chosen.
Future<bool?> showChooseSheet(BuildContext context, {required FuturesData d, required Targets targets, required String until}) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ChooseSheet(d: d, targets: targets, until: until),
    );

class _ChooseSheet extends StatefulWidget {
  const _ChooseSheet({required this.d, required this.targets, required this.until});
  final FuturesData d;
  final Targets targets;
  final String until;

  @override
  State<_ChooseSheet> createState() => _ChooseSheetState();
}

class _ChooseSheetState extends State<_ChooseSheet> {
  late final List<(Habit, Habit?)> _habits;
  final _on = <String>{};
  final _added = <String>{};
  late final _letter = TextEditingController(text: letterDraft(widget.d, widget.targets, widget.until));
  bool _seal = true, _busy = false;

  @override
  void initState() {
    super.initState();
    final d = widget.d;
    _habits = [
      for (final l in changed(d, widget.targets, betterOnly: true))
        if (habitFor(d, l, widget.targets[l.id]!, d.today) case final h?)
          (h, d.habits.where((x) => x.name.toLowerCase() == h.name.toLowerCase() || (h.autoFrom != null && x.autoFrom == h.autoFrom)).firstOrNull),
    ];
    // One you already have starts unticked, so nothing is added twice.
    _on.addAll([for (final (h, have) in _habits) if (have == null) h.name]);
  }

  @override
  void dispose() {
    _letter.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    setState(() => _busy = true);
    final d = widget.d;
    try {
      for (final (h, _) in _habits) {
        if (!_on.contains(h.name) || _added.contains(h.name)) continue;
        await Api.instance.addHabit(h);
        _added.add(h.name); // so a retry doesn't add it again
      }
      final ls = changed(d, widget.targets, betterOnly: true);
      await FutureStore.save(ChosenFuture(on: d.today, until: widget.until, from: {for (final l in ls) l.id: l.now}, to: {for (final l in ls) l.id: widget.targets[l.id]!}));
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, friendlyError(e));
      return;
    }
    if (_seal && _letter.text.trim().isNotEmpty) {
      try {
        final all = await Memories.letters();
        all.add(Letter(id: PrivateStore.newId(), writtenOn: d.today, opensOn: widget.until, title: 'From the day you chose', body: _letter.text.trim()));
        await Memories.saveLetters(all);
        await MemoryReminders.apply();
      } catch (_) {
        if (mounted) toast(context, 'Your future is set, but the letter couldn\'t be saved on this device.');
      }
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.86),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Flexible(
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), children: [
                Text('Choose this future', style: TextStyle(color: p.text, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
                const SizedBox(height: 4),
                Text('These habits get you there by ${dayMonthYear(widget.until)}. You\'ll see which road you\'re on as you go.${_habits.length > 3 ? ' If that\'s a lot at once, untick a few and add them later.' : ''}', style: TextStyle(color: p.muted)),
                const SizedBox(height: 14),
                for (final (h, have) in _habits)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _on.contains(h.name),
                    onChanged: _busy ? null : (v) => setState(() => v! ? _on.add(h.name) : _on.remove(h.name)),
                    secondary: Text(h.emoji ?? '✅', style: const TextStyle(fontSize: 22)),
                    title: Text(h.name, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                    subtitle: have != null
                        ? Text('You already have “${have.name}”', style: TextStyle(color: p.muted, fontSize: 12.5))
                        : h.autoFrom != null
                            ? Text('Ticks itself when you log it', style: TextStyle(color: p.muted, fontSize: 12.5))
                            : null,
                  ),
                const Divider(height: 24),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _seal,
                  onChanged: _busy ? null : (v) => setState(() => _seal = v),
                  secondary: const Text('💌', style: TextStyle(fontSize: 22)),
                  title: Text('Seal a letter to that you', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  subtitle: Text('Opens on ${dayMonthYear(widget.until)}, in Future letters. Change anything you like.', style: TextStyle(color: p.muted, fontSize: 12.5)),
                ),
                if (_seal) ...[
                  const SizedBox(height: 8),
                  TextField(controller: _letter, minLines: 5, maxLines: 12, maxLength: 5000, textCapitalization: TextCapitalization.sentences, style: AppType.serif(size: 16, weight: FontWeight.w400, color: p.text).copyWith(height: 1.45, letterSpacing: 0)),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: FilledButton(onPressed: _busy ? null : _go, child: Text(_busy ? 'Setting it up…' : 'Start from today')),
            ),
          ]),
        ),
      ),
    );
  }
}
