import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/reminders.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import 'media.dart';
import 'memories_calc.dart';
import 'memories_data.dart';
import 'private_store.dart';

/// The motivation vault: the people, voices and dreams you're doing this for,
/// shown back to you when you start to drift. Everything stays on the phone.
class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});
  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  List<VaultItem> _items = [];
  MemorySettings? _s;
  List<Map<String, dynamic>> _goals = [];
  String _currency = 'INR';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Future.wait([Memories.vault(), MemorySettings.load()]);
    if (!mounted) return;
    setState(() {
      _items = r[0] as List<VaultItem>;
      _s = r[1] as MemorySettings;
      _loading = false;
    });
    try {
      final g = await Rows.instance.list('savings_goals', order: 'created_at');
      final prof = await Api.instance.profile();
      if (mounted) {
        setState(() {
          _goals = g;
          _currency = prof.currency;
        });
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    await Memories.saveVault(_items);
    await MemoryReminders.apply();
    if (mounted) setState(() {});
  }

  Future<void> _add() async {
    final kind = await showModalBottomSheet<VaultKind>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Add to your vault', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: context.pal.text)),
          ),
          for (final k in VaultKind.values)
            ListTile(
              leading: Text(k.emoji, style: const TextStyle(fontSize: 24)),
              title: Text(k.label),
              subtitle: Text(k.hint),
              onTap: () => Navigator.pop(context, k),
            ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (kind == null || !mounted) return;
    String? file, photo;
    switch (kind) {
      case VaultKind.person || VaultKind.dream:
        file = await pickPhoto(context, 'vault');
        if (file == null) return;
      case VaultKind.voice:
        final how = await _choose('Their voice note', [('record', Icons.mic_none_rounded, 'Record now'), ('file', Icons.audio_file_outlined, 'Choose an audio file')]);
        if (how == null || !mounted) return;
        file = how == 'record' ? await recordVoice(context, 'vault') : await pickAudioFile(context, 'vault');
        if (file == null || !mounted) return;
        photo = await _maybePhoto();
      case VaultKind.why:
        file = await pickVideo(context, 'vault');
        if (file == null) return;
      case VaultKind.promise:
        break;
    }
    if (!mounted) return;
    final item = VaultItem(id: PrivateStore.newId(), kind: kind, title: '', file: file, photo: photo, createdAt: todayIso());
    final ok = await _edit(item, isNew: true);
    if (ok) {
      _items.add(item);
      await _save();
    } else {
      await PrivateStore.remove(file);
      await PrivateStore.remove(photo);
    }
  }

  Future<String?> _maybePhoto() async {
    final yes = await _choose('Add their photo too?', [('yes', Icons.add_a_photo_outlined, 'Add a photo'), ('no', Icons.close, 'Not now')]);
    if (yes != 'yes' || !mounted) return null;
    return pickPhoto(context, 'vault');
  }

  Future<String?> _choose(String title, List<(String, IconData, String)> options) => showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: context.pal.text)),
            const SizedBox(height: 8),
            for (final (id, icon, label) in options) ListTile(leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(context, id)),
            const SizedBox(height: 8),
          ]),
        ),
      );

  /// Name and note (and a savings goal for a dream). Returns false when cancelled.
  Future<bool> _edit(VaultItem item, {bool isNew = false}) async {
    final title = TextEditingController(text: item.title);
    final note = TextEditingController(text: item.note);
    String? goal = item.goalId;
    final label = switch (item.kind) {
      VaultKind.person || VaultKind.voice => 'Their name (Maa, Papa, Riya…)',
      VaultKind.dream => 'The dream (Thar 4x4, own flat, Goa trip…)',
      VaultKind.why => 'Title (Day 1, why I started)',
      VaultKind.promise => 'The promise or line',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text('${item.kind.emoji} ${item.kind.label}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, autofocus: isNew, maxLength: item.kind == VaultKind.promise ? 200 : 60, maxLines: item.kind == VaultKind.promise ? 3 : 1, textCapitalization: TextCapitalization.sentences, decoration: InputDecoration(labelText: label)),
              if (item.kind != VaultKind.promise)
                TextField(controller: note, maxLength: 200, maxLines: 2, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Why it matters (optional)')),
              if (item.kind == VaultKind.dream && _goals.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: goal,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Saving for it in'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('No savings goal')),
                    for (final g in _goals) DropdownMenuItem(value: '${g['id']}', child: Text('${g['name']}', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => set(() => goal = v),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => title.text.trim().isEmpty ? null : Navigator.pop(context, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return false;
    item
      ..title = title.text.trim()
      ..note = note.text.trim()
      ..goalId = goal;
    return true;
  }

  Map<String, dynamic>? _goal(String? id) => id == null ? null : _goals.where((g) => '${g['id']}' == id).firstOrNull;

  Future<void> _open(VaultItem item) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => StatefulBuilder(builder: (context, set) => _detail(context, item, set)),
      );

  Widget _detail(BuildContext context, VaultItem item, StateSetter set) {
    final p = context.pal;
    final g = _goal(item.goalId);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (item.picture != null)
            ClipRRect(borderRadius: BorderRadius.circular(18), child: AspectRatio(aspectRatio: 4 / 3, child: PrivateImage(item.picture))),
          const SizedBox(height: 14),
          Text('${item.kind.emoji} ${item.title}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: p.text)),
          if (item.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(item.note, style: TextStyle(color: p.muted))),
          const SizedBox(height: 12),
          if (item.kind == VaultKind.voice) VoiceButton(item.file, label: 'Play their voice'),
          if (item.kind == VaultKind.why && item.file != null)
            FilledButton.tonalIcon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPage(rel: item.file!, title: item.title))),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Watch'),
            ),
          if (g != null) ...[const SizedBox(height: 8), _dreamMeter(p, g)],
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Remind me with this'),
            subtitle: const Text('Can come up on Today when you start to drift'),
            value: item.inNudges,
            onChanged: (v) {
              set(() => item.inNudges = v);
              _save();
            },
          ),
          Row(children: [
            TextButton.icon(
              onPressed: () async {
                if (await _edit(item)) {
                  set(() {});
                  _save();
                }
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit'),
            ),
            const Spacer(),
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: p.bad),
              onPressed: () async {
                final sure = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Remove from the vault?'),
                    content: const Text('The photo, voice note or video is deleted from this phone.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
                    ],
                  ),
                );
                if (sure != true) return;
                _items.remove(item);
                await PrivateStore.remove(item.file);
                await PrivateStore.remove(item.photo);
                await _save();
                if (context.mounted) Navigator.pop(context);
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove'),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _dreamMeter(Palette p, Map<String, dynamic> g) {
    final saved = asNum(g['saved_amount']), target = asNum(g['target_amount']);
    final (pct, _) = dreamProgress(saved, target);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${(pct * 100).round()}% saved · ${formatMoney(saved, _currency)} of ${formatMoney(target, _currency)}', style: TextStyle(color: p.text, fontWeight: FontWeight.w600, fontSize: 13)),
      const SizedBox(height: 6),
      Bar(pct),
    ]);
  }

  Future<void> _pickTime(String current, void Function(String) set) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(current.substring(0, 2)), minute: int.parse(current.substring(3, 5))));
    if (t == null) return;
    set('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
    await _s!.save();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final s = _s;
    final board = _items.where((i) => i.picture != null).toList();
    final others = _items.where((i) => i.picture == null).toList();
    return AreaPage(
      title: 'Motivation vault',
      fab: AddFab(onPressed: _add, label: 'Add'),
      body: _loading || s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 110), children: [
              Text(
                'Keep the people and dreams you\'re doing this for. When you skip logging or a habit slips, SelfStacker shows them back to you. Everything here stays on this phone.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              if (_items.isEmpty)
                EmptyState(
                  emoji: '💖',
                  title: 'Your vault is empty',
                  hint: 'Add a photo of someone you love, their voice note, or a photo of your dream car.',
                  action: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add the first one')),
                ),
              if (board.isNotEmpty) ...[
                const CardTitle('Vision board'),
                _board(board),
                const SizedBox(height: 14),
              ],
              for (final i in others)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    onTap: () => _open(i),
                    child: Row(children: [
                      GradientIcon(i.kind.emoji, size: 40),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(i.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                          Text(i.kind.label, style: TextStyle(color: p.muted, fontSize: 12)),
                        ]),
                      ),
                      if (i.kind == VaultKind.voice) VoiceButton(i.file),
                      if (i.kind == VaultKind.why) Icon(Icons.play_circle_outline, color: p.muted),
                    ]),
                  ),
                ),
              const SizedBox(height: 8),
              GlassCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('Reminders when you drift'),
                  Text(
                    'Day 1 without logging: a dream. Day 2: a loved one. Days 3 and 4: their voice. Day 5 on: your "why I started" video. On low-mood days it stays gentle, and coming back always gets a welcome, never a lecture.',
                    style: TextStyle(color: p.muted, fontSize: 12),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Evening reminders'),
                    subtitle: Text(Reminders.supported ? 'At ${s.nudgeTime} on days with nothing logged' : 'On the phone app'),
                    value: s.nudges,
                    onChanged: (v) async {
                      if (v) await Reminders.requestPermission();
                      s.nudges = v;
                      await s.save();
                      setState(() {});
                    },
                  ),
                  if (s.nudges) ...[
                    ListTile(contentPadding: EdgeInsets.zero, title: const Text('Time'), trailing: Text(s.nudgeTime), onTap: () => _pickTime(s.nudgeTime, (v) => s.nudgeTime = v)),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show names in notifications'),
                      subtitle: const Text('Off keeps your lock screen private'),
                      value: s.showNames,
                      onChanged: (v) async {
                        s.showNames = v;
                        await s.save();
                        setState(() {});
                      },
                    ),
                  ],
                  const SizedBox(height: 4),
                  _pause(p, s),
                ]),
              ),
            ]),
    );
  }

  Widget _pause(Palette p, MemorySettings s) {
    final t = todayIso();
    final paused = s.pausedUntil != null && t.compareTo(s.pausedUntil!) <= 0;
    if (paused) {
      return Row(children: [
        Expanded(child: Text('Paused until ${shortDate(s.pausedUntil!)}', style: TextStyle(color: p.text, fontSize: 13))),
        TextButton(
          onPressed: () async {
            s.pausedUntil = null;
            await s.save();
            setState(() {});
          },
          child: const Text('Resume'),
        ),
      ]);
    }
    return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('Sick, travelling or exams? Pause for', style: TextStyle(color: p.muted, fontSize: 12)),
      for (final d in [3, 7, 14])
        ActionChip(
          label: Text('$d days'),
          onPressed: () async {
            s.pausedUntil = addDays(t, d - 1);
            await s.save();
            setState(() {});
          },
        ),
    ]);
  }

  Widget _board(List<VaultItem> items) => LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < items.length; i++)
            GestureDetector(
              onTap: () => _open(items[i]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  width: items.length.isOdd && i == 0 ? c.maxWidth : w,
                  height: items.length.isOdd && i == 0 ? 200 : 150,
                  child: Stack(fit: StackFit.expand, children: [
                    PrivateImage(items[i].picture),
                    const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black54]))),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 8,
                      child: Text('${items[i].kind.emoji} ${items[i].title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            ),
        ]);
      });
}
