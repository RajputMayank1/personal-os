import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/form_sheet.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/api.dart';

const goalAreas = {'health': 'Health', 'money': 'Money', 'career': 'Career', 'learning': 'Learning', 'relationships': 'Relationships', 'personal': 'Personal'};
const _areaEmoji = {'health': '💪', 'money': '💰', 'career': '💼', 'learning': '📚', 'relationships': '❤️', 'personal': '🌱'};

/// Progress of one key result, 0–1, counting up or down.
double krProgress(Map<String, dynamic> k) {
  final s = asNum(k['start_value']), t = asNum(k['target_value']), c = asNum(k['current_value']);
  if (t == s) return 0;
  return ((c - s) / (t - s)).clamp(0, 1).toDouble();
}

/// Goals by area with a date and why, and measurable key results.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});
  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> with Loader {
  List<Map<String, dynamic>> _goals = [], _krs = [];
  bool _showDone = false;

  @override
  Future<void> fetch() async {
    final r = await Future.wait([Rows.instance.list('goals', order: 'created_at'), Rows.instance.list('key_results', order: 'created_at')]);
    _goals = r[0];
    _krs = r[1];
  }

  double _progress(Map<String, dynamic> g) {
    if (g['status'] == 'done') return 1;
    final ks = _krs.where((k) => k['goal_id'] == g['id']).toList();
    if (ks.isEmpty) return 0;
    return ks.fold<double>(0, (s, k) => s + krProgress(k)) / ks.length;
  }

  /// Ahead or behind: progress against time gone since it was set.
  String? _pace(Map<String, dynamic> g) {
    final date = g['target_date'] as String?;
    if (date == null || g['status'] != 'active') return null;
    final start = DateTime.parse(g['created_at'] as String);
    final end = parseIso(date);
    final total = end.difference(start).inDays;
    if (total <= 0) return null;
    final gone = (DateTime.now().difference(start).inDays / total).clamp(0, 1);
    final p = _progress(g);
    final left = end.difference(parseIso(todayIso())).inDays;
    final when = left < 0 ? '${-left} days past the date' : left == 0 ? 'due today' : '$left days left';
    if (_krs.every((k) => k['goal_id'] != g['id'])) return when;
    return p + 0.05 >= gone ? 'On track · $when' : 'Behind · $when';
  }

  Future<void> _edit([Map<String, dynamic>? g]) async {
    final v = await showFormSheet(context, title: g == null ? 'New goal' : 'Edit goal', initial: g ?? {'area': 'personal'}, fields: [
      const FormFieldSpec('title', 'Goal', required: true, hint: 'Run a half marathon'),
      const FormFieldSpec('area', 'Area', kind: FieldKind.choice, options: goalAreas, required: true),
      const FormFieldSpec('why', 'Why it matters', kind: FieldKind.longText),
      const FormFieldSpec('target_date', 'By when', kind: FieldKind.date),
    ], onDelete: g == null ? null : () => Rows.instance.delete('goals', {'id': g['id']}));
    if (v == null || !mounted) return reload();
    if (await attempt(context, () => g == null ? Rows.instance.insert('goals', v) : Rows.instance.update('goals', {'id': g['id']}, v))) reload();
  }

  Future<void> _editKr(String goalId, [Map<String, dynamic>? k]) async {
    final v = await showFormSheet(context, title: k == null ? 'New key result' : k['title'], initial: k ?? {'start_value': 0}, fields: [
      const FormFieldSpec('title', 'Measure', required: true, hint: 'Longest run'),
      const FormFieldSpec('start_value', 'From', kind: FieldKind.number, required: true),
      const FormFieldSpec('target_value', 'To', kind: FieldKind.number, required: true),
      const FormFieldSpec('current_value', 'Now', kind: FieldKind.number),
      const FormFieldSpec('unit', 'Unit', hint: 'km'),
    ], onDelete: k == null ? null : () => Rows.instance.delete('key_results', {'id': k['id']}));
    if (v == null || !mounted) return reload();
    if (v['target_value'] == v['start_value']) return toast(context, 'From and To must be different');
    v['current_value'] ??= v['start_value'];
    if (await attempt(context, () => k == null ? Rows.instance.insert('key_results', {...v, 'goal_id': goalId}) : Rows.instance.update('key_results', {'id': k['id']}, v))) reload();
  }

  Future<void> _setStatus(Map<String, dynamic> g, String status) async {
    if (await attempt(context, () => Rows.instance.update('goals', {'id': g['id']}, {'status': status, 'done_at': status == 'done' ? DateTime.now().toUtc().toIso8601String() : null}),
        done: status == 'done' ? '🏆 Goal achieved!' : null)) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final active = _goals.where((g) => g['status'] == 'active').toList();
    final closed = _goals.where((g) => g['status'] != 'active').toList();
    return AreaPage(
      title: 'Goals',
      fab: AddFab(onPressed: _edit, label: 'Goal'),
      body: loading
          ? waiting
          : RefreshIndicator(
              onRefresh: reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 100), children: [
                if (active.isEmpty) const EmptyState(emoji: '🎯', title: 'What do you want to achieve?', hint: 'Add a goal, then the numbers that show you’re getting there.'),
                for (final g in active) _goalCard(p, g),
                if (closed.isNotEmpty)
                  TextButton(onPressed: () => setState(() => _showDone = !_showDone), child: Text(_showDone ? 'Hide finished goals' : 'Finished and dropped (${closed.length})')),
                if (_showDone) for (final g in closed) _goalCard(p, g),
              ]),
            ),
    );
  }

  Widget _goalCard(Palette p, Map<String, dynamic> g) {
    final ks = _krs.where((k) => k['goal_id'] == g['id']).toList();
    final prog = _progress(g);
    final pace = _pace(g);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GradientIcon(_areaEmoji[g['area']] ?? '🎯'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g['title'], style: TextStyle(color: p.text, fontWeight: FontWeight.w700, fontSize: 16, decoration: g['status'] == 'dropped' ? TextDecoration.lineThrough : null)),
                const SizedBox(height: 2),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  Pill(goalAreas[g['area']] ?? ''),
                  if (g['status'] == 'done') Pill('Achieved', color: p.good),
                  if (pace != null) Pill(pace, color: pace.startsWith('Behind') ? p.warn : pace.startsWith('On track') ? p.good : p.muted),
                ]),
              ]),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: p.muted),
              onSelected: (v) => v == 'edit' ? _edit(g) : _setStatus(g, v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                if (g['status'] != 'done') const PopupMenuItem(value: 'done', child: Text('Mark achieved')),
                if (g['status'] == 'active') const PopupMenuItem(value: 'dropped', child: Text('Drop it')),
                if (g['status'] != 'active') const PopupMenuItem(value: 'active', child: Text('Make active again')),
              ],
            ),
          ]),
          if (g['why'] != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('“${g['why']}”', style: TextStyle(color: p.muted, fontStyle: FontStyle.italic, fontSize: 13))),
          const SizedBox(height: 10),
          Row(children: [Expanded(child: Bar(prog, height: 10)), const SizedBox(width: 10), Text('${(prog * 100).round()}%', style: TextStyle(color: p.text, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 6),
          for (final k in ks)
            InkWell(
              onTap: () => _editKr(g['id'], k),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(k['title'], style: TextStyle(color: p.text, fontSize: 13))),
                    Text(_span(k), style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 4),
                  Bar(krProgress(k), height: 5, color: p.accent2),
                ]),
              ),
            ),
          if (g['status'] == 'active')
            Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => _editKr(g['id']), icon: const Icon(Icons.add, size: 16), label: const Text('Key result'))),
        ]),
      ),
    );
  }
}

/// "14 → 21 km", or "₹1,85,000 → ₹3,00,000" when the unit is money.
String _span(Map<String, dynamic> k) {
  final unit = '${k['unit'] ?? ''}'.trim();
  final now = asNum(k['current_value']), target = asNum(k['target_value']);
  if (unit == '₹') return '${formatMoney(now, 'INR')} → ${formatMoney(target, 'INR')}';
  return '${formatCount(now)} → ${formatCount(target)} $unit'.trim();
}

