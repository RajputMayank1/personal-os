import 'package:flutter/material.dart';

import '../../core/glass.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../data/supabase_api.dart';
import '../habits/habits_store.dart';
import 'day_card.dart';
import 'day_hero.dart';
import 'lantern_screen.dart';
import 'rewards_calc.dart';
import 'rewards_store.dart';

/// Level, XP, today's goals, Lantern Lift and this week's badges.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key, this.habits});
  final HabitsStore? habits;

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  HabitsStore? _own;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final h = widget.habits ?? (_own ??= HabitsStore());
    try {
      await RewardsStore.instance.refresh(h);
    } catch (e) {
      if (mounted && RewardsStore.instance.last == null) toast(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: RewardsStore.instance,
        builder: (context, _) {
          final s = RewardsStore.instance.last;
          return AreaPage(
            title: 'Rewards',
            actions: [
              if (s != null) IconButton(tooltip: 'Share my day', icon: const Icon(Icons.ios_share), onPressed: () => shareDayCard(s)),
            ],
            body: s == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(onRefresh: _refresh, child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 60), children: _body(context, s))),
          );
        },
      );

  List<Widget> _body(BuildContext context, RewardsSnapshot s) {
    final p = context.pal;
    final l = s.level;
    return [
      GlassCard(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Text('Level ${l.level}', style: AppType.scriptHeading(54, p.text)),
          Text(l.title.toUpperCase(), style: TextStyle(color: p.accent2, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 12)),
          const SizedBox(height: 16),
          XpBar(l.progress, height: 10),
          const SizedBox(height: 8),
          Row(children: [
            Text('${l.xp} XP', style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${l.toNext} to level ${l.level + 1}', style: TextStyle(color: p.muted, fontSize: 13)),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      _game(context, s),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('Today\'s goals', trailing: Text('${s.goalsDone}/${s.goals.length}', style: TextStyle(color: p.muted))),
          for (final g in s.goals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Icon(g.done ? Icons.check_circle : Icons.radio_button_unchecked, color: g.done ? p.good : p.muted, size: 22),
                const SizedBox(width: 10),
                Text(g.emoji),
                const SizedBox(width: 8),
                Expanded(child: Text(g.label, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
                if (g.detail != null) Text(g.detail!, style: TextStyle(color: p.muted)),
              ]),
            ),
          const SizedBox(height: 4),
          Text('Finish them all for +${Xp.dayComplete} XP and a game of Lantern Lift.', style: TextStyle(color: p.muted, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CardTitle('This week\'s badges', trailing: Text('${s.badges.where((b) => b.earned).length}/${s.badges.length}', style: TextStyle(color: p.muted))),
          GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 40 + MediaQuery.textScalerOf(context).scale(86)),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (final b in s.badges) BadgeTile(b)],
          ),
          const SizedBox(height: 8),
          Text('Badges start fresh every Monday.', style: TextStyle(color: p.muted, fontSize: 12)),
        ]),
      ),
      const SizedBox(height: 12),
      GlassCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CardTitle('How to earn XP'),
          for (final (e, what, xp) in const [
            ('🌙', 'Evening check-in', Xp.checkin),
            ('✅', 'Each habit done', Xp.habit),
            ('☑️', 'Each top-3 task done', Xp.task),
            ('🏆', 'All of today\'s goals', Xp.dayComplete),
            ('🏮', 'First Lantern Lift of the day', Xp.gameMax),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Text(e),
                const SizedBox(width: 10),
                Expanded(child: Text(what, style: TextStyle(color: p.text))),
                Text(what.startsWith('First') ? 'up to +$xp' : '+$xp', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
              ]),
            ),
        ]),
      ),
    ];
  }

  Widget _game(BuildContext context, RewardsSnapshot s) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1E1550), Color(0xFF4A2A6B), Color(0xFF9C4A5A)])),
          child: InkWell(
            onTap: s.complete
                ? () async {
                    await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => const LanternScreen()));
                    _refresh();
                  }
                : () => toast(context, 'Finish today\'s goals to light the lanterns'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                const Text('🏮', style: TextStyle(fontSize: 38)),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Lantern Lift', style: AppType.scriptHeading(30, const Color(0xFFFFE7A3))),
                    Text(
                      s.complete
                          ? (s.playedToday ? 'Bonus XP collected. Play again for fun${s.gameBest > 0 ? ' · best ${s.gameBest}' : ''}' : 'Unlocked! Light the sky for up to ${Xp.gameMax} XP')
                          : 'Unlocks when today\'s goals are done (${s.goals.length - s.goalsDone} to go)',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ]),
                ),
                Icon(s.complete ? Icons.play_circle_fill : Icons.lock_outline, color: s.complete ? const Color(0xFFFFB347) : Colors.white54, size: 34),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class BadgeTile extends StatelessWidget {
  const BadgeTile(this.b, {super.key});
  final WeekBadge b;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: b.earned ? p.accentSoft : p.surface2.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: b.earned ? p.accent.withValues(alpha: 0.35) : p.border),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Opacity(opacity: b.earned ? 1 : 0.35, child: Text(b.emoji, style: const TextStyle(fontSize: 30))),
        const SizedBox(height: 4),
        Text(b.title, textAlign: TextAlign.center, maxLines: 2, style: TextStyle(color: b.earned ? p.text : p.muted, fontSize: 12, fontWeight: FontWeight.w700, height: 1.15)),
        const SizedBox(height: 6),
        b.earned
            ? Text('Earned', style: TextStyle(color: p.good, fontSize: 11, fontWeight: FontWeight.w700))
            : Tooltip(message: b.how, child: Bar(b.progress, height: 5)),
      ]),
    );
  }
}
