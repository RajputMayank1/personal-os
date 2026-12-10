import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/server.dart';
import '../../core/theme.dart';
import '../../data/api.dart';

/// The Monday the coach's plan is for: this week's, or next week's on a Sunday.
String planWeek(String today) {
  final wd = weekdayBit(today);
  return wd == 0 ? addDays(today, 1) : addDays(today, 1 - wd);
}

class CoachPlan {
  CoachPlan.fromJson(Map<String, dynamic> j)
    : summary = '${j['summary'] ?? ''}',
      focus = '${j['focus'] ?? ''}',
      steps = [
        for (final s in (j['plan'] as List? ?? const []))
          if (s is Map) (when: '${s['when'] ?? ''}', area: '${s['area'] ?? ''}', action: '${s['action'] ?? ''}', why: '${s['why'] ?? ''}'),
      ],
      insights = [
        for (final s in (j['insights'] as List? ?? const []))
          if (s is Map) (title: '${s['title'] ?? ''}', body: '${s['body'] ?? ''}'),
      ];
  final String summary, focus;
  final List<({String when, String area, String action, String why})> steps;
  final List<({String title, String body})> insights;
}

/// The AI coach's plan for the week, when it has written one, with steps you
/// can tick off (ticks stay on this phone). Asks for one when there isn't.
class CoachPlanCard extends StatefulWidget {
  const CoachPlanCard({super.key});

  @override
  State<CoachPlanCard> createState() => _CoachPlanCardState();
}

class _CoachPlanCardState extends State<CoachPlanCard> {
  late final String _week = planWeek(todayIso());
  CoachPlan? _plan;
  String? _at;
  bool _loading = true, _busy = false;
  Set<int> _done = {};

  String get _key => 'coach-done:$_week:${_at ?? 'none'}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Rows.instance.list('coach_plans', eq: {'week_start': _week}, limit: 1);
      if (r.isNotEmpty && r.first['plan'] is Map) {
        _plan = CoachPlan.fromJson(Map<String, dynamic>.from(r.first['plan'] as Map));
        _at = '${r.first['created_at']}';
      }
    } catch (_) {}
    await _loadTicks();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadTicks() async {
    final prefs = await SharedPreferences.getInstance();
    _done = {for (final s in prefs.getStringList(_key) ?? const <String>[]) ?int.tryParse(s)};
  }

  Future<void> _toggle(int i) async {
    setState(() => _done.contains(i) ? _done.remove(i) : _done.add(i));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [for (final d in _done) '$d']);
  }

  Future<void> _ask() async {
    setState(() => _busy = true);
    final r = await Server.call('coach');
    if (!mounted) return;
    if (r['ok'] == true && r['plan'] is Map) {
      _plan = CoachPlan.fromJson(Map<String, dynamic>.from(r['plan'] as Map));
      _at = '${r['at']}';
      await _loadTicks();
    } else {
      toast(context, '${r['error'] ?? "Couldn't reach the coach. Please try again."}');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (_loading) return const SizedBox.shrink();
    final plan = _plan;
    if (plan == null) {
      if (!Pro.ai) return const SizedBox.shrink();
      return GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('✨ Your plan for the week of ${shortDate(_week)}'),
          Text('The AI coach can read all your logs together and write a personal plan for the week.', style: TextStyle(color: p.muted, fontSize: 13)),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: _busy ? null : _ask, icon: const Icon(Icons.auto_awesome, size: 18), label: Text(_busy ? 'Writing your plan…' : 'Ask the AI coach')),
          const SizedBox(height: 8),
          Text('Your journal, notes and descriptions are never sent to the AI.', style: TextStyle(color: p.muted, fontSize: 12)),
        ]),
      );
    }
    return Column(children: [
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle(
            '✨ Your plan for the week of ${shortDate(_week)}',
            trailing: Pro.ai ? TextButton(onPressed: _busy ? null : _ask, child: Text(_busy ? 'Writing…' : 'Rewrite')) : null,
          ),
          Text(plan.summary, style: TextStyle(color: p.text, height: 1.4)),
          if (plan.focus.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Text.rich(TextSpan(children: [
                const TextSpan(text: "This week's focus: ", style: TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: plan.focus),
              ]), style: TextStyle(color: p.text, fontSize: 13)),
            ),
          ],
          const SizedBox(height: 6),
          for (final (i, s) in plan.steps.indexed)
            InkWell(
              onTap: () => _toggle(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 22,
                    height: 22,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: _done.contains(i) ? p.good : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: _done.contains(i) ? p.good : p.border, width: 1.5),
                    ),
                    child: _done.contains(i) ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.action, style: TextStyle(color: _done.contains(i) ? p.muted : p.text, decoration: _done.contains(i) ? TextDecoration.lineThrough : null)),
                      const SizedBox(height: 3),
                      Text.rich(
                        TextSpan(children: [
                          if (s.when.isNotEmpty) TextSpan(text: '${s.when} · ', style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                          if (s.area.isNotEmpty) TextSpan(text: '${s.area} · ', style: const TextStyle(fontWeight: FontWeight.w600)),
                          TextSpan(text: s.why),
                        ]),
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 4),
          Text('Written by AI from your numbers. Your journal, notes and descriptions are never sent to the AI. Ticks are saved on this phone.', style: TextStyle(color: p.muted, fontSize: 12)),
        ]),
      ),
      if (plan.insights.isNotEmpty) ...[
        const SizedBox(height: 12),
        GlassCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CardTitle('Insights'),
            for (final x in plan.insights)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(x.title, style: TextStyle(color: p.text, fontWeight: FontWeight.w600)),
                  Text(x.body, style: TextStyle(color: p.muted, fontSize: 13)),
                ]),
              ),
          ]),
        ),
      ],
    ]);
  }
}
