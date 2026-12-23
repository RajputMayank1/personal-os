import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'memories_calc.dart';
import 'memories_data.dart';

/// Every good thing you've written down: notes added here plus the
/// "grateful for" line from your check-ins. Shake it for a random memory.
Future<List<JarNote>> loadJar() async {
  final own = await Memories.jar();
  final t = todayIso();
  var fromCheckins = <JarNote>[];
  try {
    fromCheckins = [
      for (final e in await Api.instance.entries(addDays(t, -730), t))
        if ((e.text('grateful_for') ?? '').trim().isNotEmpty) JarNote(id: 'c${e.date}', date: e.date, text: e.text('grateful_for')!.trim(), fromCheckin: true),
    ];
  } catch (_) {}
  return [...own, ...fromCheckins]..sort((a, b) => b.date.compareTo(a.date));
}

class JarScreen extends StatefulWidget {
  const JarScreen({super.key});
  @override
  State<JarScreen> createState() => _JarScreenState();
}

class _JarScreenState extends State<JarScreen> with SingleTickerProviderStateMixin {
  List<JarNote> _all = [];
  JarNote? _shown;
  bool _loading = true;
  final _text = TextEditingController();
  late final AnimationController _shake;
  final _rand = Random();

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _shake.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final all = await loadJar();
    if (mounted) {
      setState(() {
        _all = all;
        _loading = false;
      });
    }
  }

  Future<void> _add() async {
    final v = _text.text.trim();
    if (v.isEmpty) return;
    await Memories.addJarNote(v.length > 300 ? v.substring(0, 300) : v);
    _text.clear();
    if (mounted) FocusScope.of(context).unfocus();
    await _load();
    if (mounted) toast(context, 'Into the jar 🫙');
  }

  Future<void> _doShake() async {
    HapticFeedback.mediumImpact();
    await _shake.forward(from: 0);
    if (!mounted) return;
    setState(() => _shown = shakeJar(_all, todayIso(), _rand.nextInt(1 << 30)));
  }

  Future<void> _remove(JarNote n) async {
    if (n.fromCheckin) return toast(context, 'This one is from a check-in. Edit it in that day\'s check-in.');
    final own = await Memories.jar();
    own.removeWhere((x) => x.id == n.id);
    await Memories.saveJar(own);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return AreaPage(
      title: 'Gratitude jar',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
              GlassCard(
                child: Column(children: [
                  AnimatedBuilder(
                    animation: _shake,
                    builder: (context, child) => Transform.rotate(angle: sin(_shake.value * pi * 6) * 0.12 * (1 - _shake.value), child: child),
                    child: GestureDetector(onTap: _all.isEmpty ? null : _doShake, child: const Text('🫙', style: TextStyle(fontSize: 84))),
                  ),
                  Text('${_all.length} good ${_all.length == 1 ? 'thing' : 'things'} in the jar', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (_all.isNotEmpty) FilledButton.icon(onPressed: _doShake, icon: const Icon(Icons.auto_awesome), label: const Text('Shake for a memory')),
                  if (_shown != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16)),
                      child: Column(children: [
                        Text('“${_shown!.text}”', textAlign: TextAlign.center, style: TextStyle(color: p.text, fontSize: 17, height: 1.4)),
                        const SizedBox(height: 6),
                        Text(longDate(_shown!.date), style: TextStyle(color: p.muted, fontSize: 12)),
                      ]),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(counterText: '', hintText: 'One good thing from today', suffixIcon: IconButton(icon: const Icon(Icons.add), onPressed: _add)),
              ),
              const SizedBox(height: 8),
              if (_all.isEmpty) const EmptyState(emoji: '🌼', title: 'Add one good thing a day', hint: 'On a hard day, shake the jar and something good falls out.'),
              if (_all.isNotEmpty)
                GlassCard(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: Column(children: [
              for (final n in _all.take(100))
                Dismissible(
                  key: ValueKey(n.id),
                  direction: n.fromCheckin ? DismissDirection.none : DismissDirection.endToStart,
                  onDismissed: (_) => _remove(n),
                  background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: Icon(Icons.delete_outline, color: p.bad)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    leading: Text(n.fromCheckin ? '🙏' : '🌼', style: const TextStyle(fontSize: 20)),
                    title: Text(n.text, style: TextStyle(color: p.text)),
                    subtitle: Text('${shortDate(n.date)}${n.fromCheckin ? ' · from your check-in' : ''}', style: TextStyle(color: p.muted, fontSize: 12)),
                  ),
                ),
                  ]),
                ),
            ]),
    );
  }
}
