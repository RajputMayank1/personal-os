import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../habits/habits_store.dart';
import '../streaks/streaks.dart';
import 'jar_screen.dart';
import 'letters_screen.dart';
import 'media.dart';
import 'memories_calc.dart';
import 'memories_data.dart';
import 'private_store.dart';
import 'selfie_screen.dart';
import 'vault_screen.dart';
import 'winddown_screen.dart';

/// The personal cards on Today: a vault reminder when you drift (or a
/// welcome back), a letter that just opened, a good memory on a low day,
/// the selfie of the moment and the wind-down. Each only when it applies.
class MemoriesCard extends StatefulWidget {
  const MemoriesCard({super.key, required this.habits, required this.moodToday, required this.moodYesterday, required this.onCheckin});
  final HabitsStore habits;
  final int? moodToday, moodYesterday;
  final VoidCallback onCheckin;

  @override
  State<MemoriesCard> createState() => _MemoriesCardState();
}

class _MemoriesCardState extends State<MemoriesCard> {
  Nudge? _nudge;
  bool _vaultEmpty = true;
  Letter? _letter;
  JarNote? _memory;
  List<Selfie> _selfies = [];
  MemorySettings? _s;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    widget.habits.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MemoriesCard old) {
    super.didUpdateWidget(old);
    if (old.moodToday != widget.moodToday || old.moodYesterday != widget.moodYesterday) _load();
  }

  @override
  void dispose() {
    widget.habits.removeListener(_load);
    super.dispose();
  }

  Future<Set<String>> _activeDays(String t) async {
    final active = <String>{};
    try {
      for (final e in await Rows.instance.list('daily_entries', gteColumn: 'entry_date', gteValue: addDays(t, -30))) {
        if (hasCheckin(e)) active.add('${e['entry_date']}');
      }
    } catch (_) {}
    for (final byDate in widget.habits.logs.values) {
      for (final l in byDate.values) {
        if (l.status == 'done' || l.status == 'partial') active.add(l.date);
      }
    }
    return active;
  }

  Future<void> _load() async {
    final t = todayIso();
    try {
      await PrivateStore.root();
      final r = await Future.wait([Memories.vault(), MemorySettings.load(), Memories.letters(), Memories.selfies(), _activeDays(t)]);
      final items = r[0] as List<VaultItem>;
      final s = r[1] as MemorySettings;
      final active = r[4] as Set<String>;
      final last = lastActiveDay(active, t);
      if (last != null) await MemorySettings.setLastActive(last);
      final low = lowMoodNow(widget.moodToday, widget.moodYesterday);
      final nudge = nudgeFor(items: items, active: active, today: t, evening: DateTime.now().hour >= 18, lowMood: low, pausedUntil: s.pausedUntil);
      JarNote? memory;
      if (low) memory = shakeJar(await loadJar(), t, dayIndex(t));
      if (!mounted) return;
      setState(() {
        _s = s;
        _vaultEmpty = items.isEmpty;
        _nudge = nudge;
        _letter = (r[2] as List<Letter>).where((l) => l.ready(t)).firstOrNull;
        _selfies = r[3] as List<Selfie>;
        _memory = memory;
      });
    } catch (_) {}
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page)).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = todayIso();
    final now = DateTime.now();
    final cards = <Widget>[];
    final n = _nudge;
    if (n != null && n.show && !_dismissed) {
      cards.add(n.item == null ? (_vaultEmpty && n.missed >= 2 ? _emptyVault(p) : const SizedBox.shrink()) : _nudgeCard(p, n));
    }
    if (_letter != null) {
      cards.add(_row(p, '💌', 'A letter from past you is ready', 'Written on ${shortDate(_letter!.writtenOn)}', () => _open(LettersScreen(openId: _letter!.id))));
    }
    if (_memory != null) {
      cards.add(_row(p, '🫙', 'From your gratitude jar', '“${_memory!.text}” · ${shortDate(_memory!.date)}', () => _open(const JarScreen())));
    }
    // Selfie prompts only for people who've started a selfie journal.
    if (_selfies.isNotEmpty) {
      final has = {for (final s in _selfies.where((s) => s.date == t)) s.slot};
      if (now.hour >= 5 && now.hour < 12 && !has.contains('morning')) {
        cards.add(_row(p, '☀️', 'Morning selfie', 'One photo to start the day', () async {
          if (await takeSelfie(context, slot: 'morning')) _load();
        }));
      } else if ((now.hour >= 20 || now.hour < 3) && !has.contains('night')) {
        cards.add(_row(p, '🌙', 'Night selfie', 'One photo before bed', () async {
          if (await takeSelfie(context, slot: 'night')) _load();
        }));
      }
    }
    final s = _s;
    if (s != null && s.windDown && windDownHour(now, s.windDownTime)) {
      cards.add(_row(p, '🛏️', 'Time to wind down', 'Tomorrow\'s top 3, a calm sound, lights off', () => _open(const WindDownScreen())));
    }
    if (cards.isEmpty) return const SizedBox.shrink();
    return Column(children: [for (final c in cards) Padding(padding: const EdgeInsets.only(top: 12), child: c)]);
  }

  Widget _row(Palette p, String emoji, String title, String sub, VoidCallback onTap) => GlassCard(
        onTap: onTap,
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
            ]),
          ),
          Icon(Icons.chevron_right, color: p.muted),
        ]),
      );

  Widget _emptyVault(Palette p) => _row(p, '💖', 'Who are you doing this for?', 'Add a loved one\'s photo or voice, or your dream, to your motivation vault', () => _open(const VaultScreen()));

  Widget _nudgeCard(Palette p, Nudge n) {
    final item = n.item!;
    final pic = item.picture;
    return GlassCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (pic != null)
            SizedBox(
              height: 170,
              child: Stack(fit: StackFit.expand, children: [
                PrivateImage(pic),
                const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black54]))),
                Positioned(left: 14, bottom: 10, right: 40, child: Text('${item.kind.emoji} ${item.title}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16))),
                Positioned(right: 2, top: 2, child: IconButton(tooltip: 'Hide for now', onPressed: () => setState(() => _dismissed = true), icon: const Icon(Icons.close, color: Colors.white70, size: 20))),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (pic == null && item.kind == VaultKind.promise) Text('“${item.title}”', style: TextStyle(color: p.text, fontSize: 16, fontStyle: FontStyle.italic)),
              Text(n.headline, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
              if (item.note.isNotEmpty) Text(item.note, style: TextStyle(color: p.muted, fontSize: 12)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                FilledButton(onPressed: widget.onCheckin, child: Text(n.comeback ? 'Check in' : 'Log one thing')),
                if (item.kind == VaultKind.voice) VoiceButton(item.file, label: 'Listen'),
                if (item.kind == VaultKind.why && item.file != null)
                  FilledButton.tonalIcon(
                    onPressed: () => _open(VideoPage(rel: item.file!, title: item.title)),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Watch'),
                  ),
                if (pic == null) TextButton(onPressed: () => setState(() => _dismissed = true), child: const Text('Not now')),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
