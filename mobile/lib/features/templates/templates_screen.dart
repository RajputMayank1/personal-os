import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../../data/models.dart';
import '../habits/habits_store.dart';
import '../projects/projects_screen.dart';
import 'templates.dart';

/// Turns a template into real habits and a project. Habits you already have
/// (same name) are skipped. Returns what was added, for the toast.
Future<String> applyTemplate(StarterTemplate t, HabitsStore habits) async {
  final have = {for (final h in habits.habits) h.name.toLowerCase()};
  var added = 0;
  for (final h in t.habits) {
    if (have.contains(h.name.toLowerCase())) continue;
    await Api.instance.addHabit(Habit(
      id: '',
      name: h.name,
      emoji: h.emoji,
      kind: h.kind,
      startDate: todayIso(),
      color: _habitColor[t.color],
      timeOfDay: h.time,
      goalValue: h.goalValue,
      goalUnit: h.goalUnit,
    ));
    added++;
  }
  if (added > 0) await habits.load();
  final pr = t.project;
  if (pr != null) {
    final row = await Rows.instance.insert('projects', {'name': pr.name, 'emoji': pr.emoji, 'description': pr.description, 'color': t.color, 'status': 'active', 'start_date': todayIso()});
    for (final (i, s) in pr.steps.indexed) {
      await Rows.instance.insert('tasks', {'title': s, 'project_id': row['id'], 'status': 'not_started', 'priority': 2, 'sort_order': i});
    }
  }
  final parts = [if (added > 0) '$added ${added == 1 ? 'habit' : 'habits'}', if (pr != null) 'the ${pr.name} project'];
  return parts.isEmpty ? 'You already have these habits' : 'Added ${parts.join(' and ')}';
}

/// Project colours to the nearest habit colour.
const _habitColor = {'orange': 'amber', 'purple': 'violet', 'green': 'green', 'blue': 'sky', 'teal': 'teal', 'yellow': 'amber', 'pink': 'rose', 'red': 'rose'};

/// The Templates gallery: starter kits by group, each with a cover, what's
/// inside, and "Use template".
class TemplatesScreen extends StatefulWidget {
  const TemplatesScreen({super.key, this.habits});

  /// The app's habits; a fresh copy is loaded when opened from elsewhere.
  final HabitsStore? habits;

  @override
  State<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends State<TemplatesScreen> {
  late final HabitsStore _store = widget.habits ?? (HabitsStore()..load());
  String _group = 'All';
  final _used = <String>{};
  String? _busy;

  Future<void> _use(StarterTemplate t) async {
    setState(() => _busy = t.id);
    try {
      final msg = await applyTemplate(t, _store);
      if (!mounted) return;
      setState(() => _used.add(t.id));
      toast(context, msg);
    } catch (e) {
      if (mounted) toast(context, '$e'.replaceFirst('ApiError: ', ''));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _preview(StarterTemplate t) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          final p = context.pal;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t.emoji} ${t.title}', style: TextStyle(color: p.text, fontSize: 22, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(t.blurb, style: TextStyle(color: p.muted)),
                if (t.habits.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('HABITS', style: AppType.kicker(p.muted)),
                  for (final h in t.habits)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('${h.emoji}  ${h.name}${h.goalValue != null && !h.name.contains(h.goalUnit ?? '') ? ' · ${h.goalValue} ${h.goalUnit}' : ''}${h.kind == 'quit' ? ' (quit)' : ''}', style: TextStyle(color: p.text)),
                    ),
                ],
                if (t.project != null) ...[
                  const SizedBox(height: 16),
                  Text('PROJECT: ${t.project!.name.toUpperCase()}', style: AppType.kicker(p.muted)),
                  for (final s in t.project!.steps)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(children: [Icon(Icons.radio_button_unchecked, size: 16, color: p.muted), const SizedBox(width: 8), Expanded(child: Text(s, style: TextStyle(color: p.text)))]),
                    ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _use(t);
                    },
                    icon: const Icon(Icons.north_east, size: 18),
                    label: const Text('Use template'),
                  ),
                ),
              ]),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final shown = starterTemplates.where((t) => _group == 'All' || t.group == _group).toList();
    return AreaPage(
      title: '',
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: [
        PageHeader(kicker: 'START FASTER', title: 'Templates', subtitle: 'Ready-made routines and projects. Use one, then change anything.'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(children: [
            for (final g in templateGroups)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(g),
                  selected: _group == g,
                  showCheckmark: false,
                  selectedColor: p.accent,
                  labelStyle: TextStyle(color: _group == g ? p.onAccent : p.text, fontWeight: FontWeight.w600, fontSize: 13),
                  onSelected: (_) => setState(() => _group = g),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, c) {
          final cols = c.maxWidth >= 900 ? 3 : c.maxWidth >= 560 ? 2 : 1;
          final w = (c.maxWidth - 12 * (cols - 1)) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final t in shown)
              SizedBox(
                width: w,
                child: GlassCard(
                  padding: const EdgeInsets.all(8),
                  onTap: () => _preview(t),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ProjectCover(seed: t.id, color: projectColors[t.color] ?? p.accent, emoji: t.emoji, done: 0.5, height: 104),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(t.blurb, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 13)),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(child: Text(t.contents, style: TextStyle(color: p.faint, fontSize: 12))),
                          _used.contains(t.id)
                              ? Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.check_circle, size: 16, color: p.good), const SizedBox(width: 4), Text('Added', style: TextStyle(color: p.good, fontWeight: FontWeight.w600))])
                              : FilledButton(
                                  onPressed: _busy == null ? () => _use(t) : null,
                                  style: FilledButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 14)),
                                  child: Text(_busy == t.id ? 'Adding…' : 'Use template'),
                                ),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}
