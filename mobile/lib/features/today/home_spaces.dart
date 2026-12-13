import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/glass.dart';
import '../../core/money.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../habits/habits_store.dart';
import '../money/money_store.dart';
import '../onboarding/focus_screen.dart';
import '../shell/me_screen.dart';

/// "Your spaces" on Today: every space you switched on, one tap from its page.
/// The more spaces you pick, the more shows here.
class HomeSpacesGrid extends StatefulWidget {
  const HomeSpacesGrid({super.key, required this.money});
  final MoneyStore money;

  @override
  State<HomeSpacesGrid> createState() => _HomeSpacesGridState();
}

class _HomeSpacesGridState extends State<HomeSpacesGrid> {
  static const _collapsed = 12;
  bool _all = false;

  Future<void> _edit() => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheet) => SpacesSheet(onRefocus: () {
          Navigator.pop(sheet);
          Navigator.push(context, MaterialPageRoute(builder: (page) => FocusPickScreen(onDone: () => Navigator.pop(page))));
        }),
      );

  @override
  Widget build(BuildContext context) {
    final list = homeSpaces(widget.money);
    final off = Prefs.hidden.value.length;
    final cut = !_all && list.length > _collapsed;
    final shown = cut ? list.take(_collapsed - 1).toList() : list;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionKicker('Your spaces · ${list.length}', action: 'Edit', onAction: _edit),
      LayoutBuilder(builder: (context, c) {
        const gap = 10.0;
        final w = (c.maxWidth - gap * 3) / 4;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final s in shown) SizedBox(width: w, child: _SpaceButton(space: s)),
          if (cut)
            SizedBox(width: w, child: _MoreButton(emoji: '⋯', label: '${list.length - shown.length} more', onTap: () => setState(() => _all = true))),
          if (!cut && off > 0) SizedBox(width: w, child: _MoreButton(emoji: '＋', label: 'Add', onTap: _edit)),
        ]);
      }),
      if (_all && list.length > _collapsed)
        Align(
          alignment: Alignment.center,
          child: TextButton(onPressed: () => setState(() => _all = false), child: const Text('Show fewer')),
        ),
      if (off > 0 && list.length <= 8)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text('Add more spaces and your home page grows with them.', style: TextStyle(color: context.pal.faint, fontSize: 12)),
        ),
    ]);
  }
}

class _SpaceButton extends StatelessWidget {
  const _SpaceButton({required this.space});
  final Space space;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      label: '${space.title}: ${space.sub}',
      excludeSemantics: true,
      child: GlassCard(
        radius: 18,
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
        onTap: () => space.open(context),
        borderColor: space.featured ? space.colors.first.withValues(alpha: 0.6) : null,
        tint: space.featured ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [space.colors.first.withValues(alpha: 0.14), space.colors.last.withValues(alpha: 0.04)]) : null,
        child: Column(children: [
          EmojiIconBox(space.emoji, color: space.colors.first, size: 40),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: Center(
              child: Text(space.title,
                  maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: p.text, fontSize: 12, height: 1.2, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.emoji, required this.label, required this.onTap});
  final String emoji;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return GlassCard(
      radius: 18,
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
      onTap: onTap,
      borderColor: p.accent.withValues(alpha: 0.25),
      child: Column(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)),
          child: Text(emoji, style: TextStyle(fontSize: 18, color: p.accent, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 30,
          child: Center(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: p.accent, fontSize: 12, fontWeight: FontWeight.w600))),
        ),
      ]),
    );
  }
}

/// Today at a glance: one small tile per number, only for the spaces you track.
class TodayGlance extends StatelessWidget {
  const TodayGlance({super.key, required this.habits, required this.money, required this.today});
  final HabitsStore habits;
  final MoneyStore money;
  final DailyEntry? today;

  static const _faces = ['😞', '🙁', '😐', '🙂', '😄'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([habits, money]),
        builder: (context, _) {
          final p = context.pal;
          final t = todayIso();
          final tiles = <Widget>[
            if (Prefs.shows('money'))
              BentoMiniCard(
                emoji: '💸',
                value: money.month == monthStart(t) ? formatMoney(money.spentOn(t), money.currency) : '—',
                label: 'Spent today',
                color: p.good,
              ),
            if (Prefs.shows('habits'))
              () {
                final due = habits.dueOn(habits.today);
                final done = due.where((h) => habits.logFor(h.id, habits.today)?.status == 'done').length;
                return BentoMiniCard(emoji: '✅', value: due.isEmpty ? '—' : '$done/${due.length}', label: 'Habits done');
              }(),
            if (Prefs.shows('health')) ...[
              () {
                final w = today?.waterMl ?? 0;
                return BentoMiniCard(emoji: '💧', value: '${(w / 1000).toStringAsFixed(w % 1000 == 0 ? 0 : 1)} L', label: 'Water');
              }(),
              BentoMiniCard(emoji: '👟', value: _steps(today?.steps), label: 'Steps'),
            ],
            if (Prefs.shows('journal'))
              () {
                final m = today?.rating('mood');
                return BentoMiniCard(emoji: m == null ? '🌤️' : _faces[m - 1], value: m == null ? '—' : '$m/5', label: 'Mood', color: p.warn);
              }(),
          ];
          if (tiles.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SectionKicker('Today at a glance'),
            // Rows of up to three that share out evenly: 4 tiles make 2 + 2, 5 make 3 + 2.
            for (final (i, row) in _rows(tiles).indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (j, x) in row.indexed) ...[if (j > 0) const SizedBox(width: 10), Expanded(child: x)],
                ]),
              ),
            ],
          ]);
        },
      );

  static List<List<Widget>> _rows(List<Widget> tiles) {
    final rows = (tiles.length + 2) ~/ 3;
    final out = <List<Widget>>[];
    var at = 0;
    for (var r = 0; r < rows; r++) {
      final n = ((tiles.length - at) / (rows - r)).ceil();
      out.add(tiles.sublist(at, at + n));
      at += n;
    }
    return out;
  }

  static String _steps(int? s) {
    if (s == null) return '—';
    if (s >= 1000) return '${(s / 1000).toStringAsFixed(1)}k';
    return '$s';
  }
}
