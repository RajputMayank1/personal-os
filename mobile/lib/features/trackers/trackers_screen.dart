import 'package:flutter/material.dart';

import '../../core/bar_chart.dart';
import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';
import '../pro/pro_gate.dart';

const _fieldTypes = {'number': 'Number', 'checkbox': 'Yes / no', 'scale': '1 to 5', 'timer': 'Minutes', 'text': 'Note'};
const _ideas = [
  ('Coffee', '☕', [('Cups', 'number', 'cups'), ('After 4pm', 'checkbox', null)]),
  ('Screen time', '📱', [('Minutes', 'timer', null)]),
  ('Headache', '🤕', [('Had one', 'checkbox', null), ('How bad', 'scale', null)]),
  ('Meditation', '🧘', [('Minutes', 'timer', null)]),
  ('Gratitude', '🙏', [('Three good things', 'text', null)]),
];

/// Your own daily trackers: up to 6 fields each, logged on any day, with 30-day charts.
class TrackersScreen extends StatefulWidget {
  const TrackersScreen({super.key});
  @override
  State<TrackersScreen> createState() => _TrackersScreenState();
}

class _TrackersScreenState extends State<TrackersScreen> with Loader {
  List<Map<String, dynamic>> _trackers = [], _entries = [];
  String _date = todayIso();

  @override
  Future<void> fetch() async {
    final r = await Future.wait([
      Rows.instance.list('trackers', eq: {'archived': false}, order: 'sort_order'),
      Rows.instance.list('tracker_entries', gteColumn: 'entry_date', gteValue: addDays(todayIso(), -29)),
    ]);
    _trackers = r[0];
    _entries = r[1];
  }

  Map<String, dynamic> _data(String trackerId, String date) =>
      Map<String, dynamic>.from(_entries.where((e) => e['tracker_id'] == trackerId && e['entry_date'] == date).firstOrNull?['data'] as Map? ?? {});

  Future<void> _set(Map<String, dynamic> t, String fieldId, dynamic value) async {
    final data = _data(t['id'], _date);
    if (value == null || value == '') {
      data.remove(fieldId);
    } else {
      data[fieldId] = value;
    }
    final existing = _entries.where((e) => e['tracker_id'] == t['id'] && e['entry_date'] == _date).firstOrNull;
    setState(() {
      if (existing != null) {
        existing['data'] = data;
      } else {
        _entries.add({'tracker_id': t['id'], 'entry_date': _date, 'data': data});
      }
    });
    await attempt(context, () async {
      if (existing != null) {
        await Rows.instance.update('tracker_entries', {'tracker_id': t['id'], 'entry_date': _date}, {'data': data, 'updated_at': DateTime.now().toUtc().toIso8601String()});
      } else {
        await Rows.instance.insert('tracker_entries', {'tracker_id': t['id'], 'entry_date': _date, 'data': data});
      }
    });
  }

  Future<void> _create([(String, String, List<(String, String, String?)>)? idea]) async {
    if (_trackers.length >= freeTrackers && !requirePro(context, 'trackers')) return;
    final fields = <Map<String, dynamic>>[
      if (idea != null) for (final (i, f) in idea.$3.indexed) {'id': 'f${i + 1}', 'label': f.$1, 'type': f.$2, 'unit': ?f.$3},
    ];
    final name = TextEditingController(text: idea?.$1 ?? ''), emoji = TextEditingController(text: idea?.$2 ?? '📊');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final p = ctx.pal;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text('New tracker', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: p.text)),
              const SizedBox(height: 12),
              Row(children: [
                SizedBox(width: 70, child: TextField(controller: emoji, textAlign: TextAlign.center, decoration: const InputDecoration(labelText: 'Icon'))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: name, decoration: const InputDecoration(labelText: 'Name', hintText: 'Coffee'))),
              ]),
              const SizedBox(height: 12),
              for (final f in fields)
                ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(f['label']), subtitle: Text(_fieldTypes[f['type']]!), trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => set(() => fields.remove(f)))),
              if (fields.length < 6)
                OutlinedButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add a field'),
                  onPressed: () async {
                    final v = await showFormSheet(ctx, title: 'Field', initial: {'type': 'number'}, fields: const [
                      FormFieldSpec('label', 'Label', required: true, hint: 'Cups'),
                      FormFieldSpec('type', 'Type', kind: FieldKind.choice, options: _fieldTypes, required: true),
                      FormFieldSpec('unit', 'Unit (numbers)', hint: 'cups'),
                    ]);
                    if (v != null) set(() => fields.add({'id': 'f${DateTime.now().microsecondsSinceEpoch % 100000}', 'label': v['label'], 'type': v['type'], 'unit': ?v['unit']}));
                  },
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  if (name.text.trim().isEmpty || fields.isEmpty) return toast(ctx, 'Give it a name and at least one field');
                  Navigator.pop(ctx, true);
                },
                child: const Text('Create tracker'),
              ),
            ]),
          ),
        );
      }),
    );
    if (saved != true || !mounted) return;
    final n = name.text.trim();
    if (await attempt(context, () => Rows.instance.insert('trackers', {'name': n.length > 40 ? n.substring(0, 40) : n, 'emoji': emoji.text.trim().isEmpty ? null : emoji.text.trim(), 'fields': fields, 'archived': false, 'sort_order': _trackers.length}))) reload();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final today = todayIso();
    return AreaPage(
      title: 'Trackers',
      fab: AddFab(onPressed: _create),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                SizedBox(
                  height: 40,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (var i = 0; i < 7; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(i == 0 ? 'Today' : i == 1 ? 'Yesterday' : weekdayShort[weekdayBit(addDays(today, -i))]),
                          selected: _date == addDays(today, -i),
                          onSelected: (_) => setState(() => _date = addDays(today, -i)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 12),
                if (_trackers.isEmpty) ...[
                  const EmptyState(emoji: '📊', title: 'Track anything', hint: 'Build your own tracker from up to 6 fields, or start from an idea.'),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (final i in _ideas) ActionChip(avatar: Text(i.$2), label: Text(i.$1), onPressed: () => _create(i))]),
                ],
                for (final t in _trackers) _trackerCard(p, t),
              ]),
            ),
    );
  }

  Widget _trackerCard(Palette p, Map<String, dynamic> t) {
    final fields = (t['fields'] as List).cast<Map>();
    final data = _data(t['id'], _date);
    final firstNum = fields.where((f) => f['type'] == 'number' || f['type'] == 'timer' || f['type'] == 'scale').firstOrNull;
    final days = [for (var i = 29; i >= 0; i--) addDays(todayIso(), -i)];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('${t['emoji'] ?? '📊'}  ${t['name']}', trailing: PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: p.muted),
            onSelected: (_) async {
              if (await attempt(context, () => Rows.instance.update('trackers', {'id': t['id']}, {'archived': true}), done: 'Archived')) reload();
            },
            itemBuilder: (_) => const [PopupMenuItem(value: 'archive', child: Text('Archive'))],
          )),
          for (final f in fields) _fieldInput(p, t, f, data[f['id']]),
          if (firstNum != null) ...[
            const SizedBox(height: 8),
            BarChart(height: 70, values: [for (final d in days) asNumOrNull(_data(t['id'], d)[firstNum['id']])], color: p.accent2),
            Text('${firstNum['label']}, last 30 days', style: TextStyle(color: p.muted, fontSize: 11)),
          ],
        ]),
      ),
    );
  }

  Widget _fieldInput(Palette p, Map<String, dynamic> t, Map f, dynamic v) {
    final label = Text(f['label'], style: TextStyle(color: p.text));
    switch (f['type']) {
      case 'checkbox':
        return SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: label, value: v == true, onChanged: (x) => _set(t, f['id'], x));
      case 'scale':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: label),
            for (var i = 1; i <= 5; i++)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: ChoiceChip(visualDensity: VisualDensity.compact, label: Text('$i'), selected: v == i, onSelected: (on) => _set(t, f['id'], on ? i : null)),
              ),
          ]),
        );
      case 'text':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TextFormField(key: ValueKey('${t['id']}$_date${f['id']}'), initialValue: v as String? ?? '', decoration: InputDecoration(labelText: f['label']), onFieldSubmitted: (x) => _set(t, f['id'], x.trim())),
        );
      default:
        final n = asNumOrNull(v);
        final step = f['type'] == 'timer' ? 5 : 1;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: label),
            IconButton(onPressed: n == null || n <= 0 ? null : () => _set(t, f['id'], n - step <= 0 ? null : n - step), icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 64, child: Text(n == null ? '—' : '${n == n.roundToDouble() ? n.toInt() : n} ${f['type'] == 'timer' ? 'min' : f['unit'] ?? ''}'.trim(), textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
            IconButton(onPressed: () => _set(t, f['id'], (n ?? 0) + step), icon: Icon(Icons.add_circle_outline, color: p.accent)),
          ]),
        );
    }
  }
}
