import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/share_file.dart';
import '../../core/theme.dart';
import '../share/card_paint.dart';
import 'rewards_store.dart';

/// "My day" as a 1080×1350 share card: goals, XP, level, streak and mood.
void paintDayCard(Canvas c, RewardsSnapshot s, {required String date, int? streak, int? mood, int? lifeScore, String themeId = 'aurora'}) {
  const w = 1080.0, h = 1350.0;
  final t = shareTheme(themeId);
  paintBackground(c, t, w, h);

  final title = TextPainter(
    text: TextSpan(text: s.complete ? 'What a day' : 'My day', style: AppType.scriptHeading(150, t.text, shadows: [Shadow(color: t.glows[1].withValues(alpha: 0.6), blurRadius: 40)])),
    textDirection: TextDirection.ltr,
  )..layout();
  title.paint(c, Offset((w - title.width) / 2, 110));
  text(c, longDate(date), w / 2, 350, 36, 600, color: t.muted, align: TextAlign.center);

  // XP and level.
  text(c, '+${s.todayXp} XP', w / 2, 520, 130, 800, paint: inkPaint(t, const Offset(260, 0), const Offset(820, 0)), align: TextAlign.center);
  text(c, 'Level ${s.level.level} · ${s.level.title}', w / 2, 600, 40, 700, color: t.text, align: TextAlign.center);
  final bar = RRect.fromRectAndRadius(const Rect.fromLTWH(240, 636, 600, 16), const Radius.circular(8));
  c.drawRRect(bar, Paint()..color = t.dark ? Colors.white.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.8));
  c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(240, 636, 600 * s.level.progress.clamp(0.04, 1.0), 16), const Radius.circular(8)),
    inkPaint(t, const Offset(240, 0), const Offset(840, 0)),
  );

  // Tiles.
  const faces = ['😞', '🙁', '😐', '🙂', '😄'];
  final tiles = <(String, String)>[
    ('${s.goalsDone}/${s.goals.length}', 'goals done'),
    if (streak != null && streak > 0) ('🔥 $streak', 'day streak'),
    if (mood != null && mood >= 1 && mood <= 5) (faces[mood - 1], 'mood'),
    if (lifeScore != null) ('$lifeScore', 'life score'),
  ].take(4).toList();
  const top = 730.0, th = 220.0, gap = 28.0, side = 90.0;
  final tw = (w - side * 2 - gap * (tiles.length - 1)) / tiles.length;
  for (var i = 0; i < tiles.length; i++) {
    final x = side + i * (tw + gap);
    glass(c, t, x, top, tw, th, 36);
    text(c, tiles[i].$1, x + tw / 2, top + 118, fitText(tiles[i].$1, 800, 76, tw - 30), 800, color: t.text, align: TextAlign.center);
    text(c, tiles[i].$2, x + tw / 2, top + 178, 28, 600, color: t.muted, align: TextAlign.center);
  }

  // Goals.
  var y = 1060.0;
  final line = s.goals.map((g) => '${g.done ? '✓' : '○'} ${g.label}').join('     ');
  text(c, line, w / 2, y, fitText(line, 700, 40, w - 160), 700, color: t.text, align: TextAlign.center);
  y += 70;
  final earned = s.badges.where((b) => b.earned).map((b) => '${b.emoji} ${b.title}').take(3).join('   ');
  if (earned.isNotEmpty) text(c, earned, w / 2, y, fitText(earned, 600, 32, w - 160), 600, color: t.muted, align: TextAlign.center);

  drawBrand(c, t, w, h - 70);
}

Future<void> shareDayCard(RewardsSnapshot s, {int? streak, int? mood, int? lifeScore}) async {
  final d = todayIso();
  final png = await renderPng(1080, 1350, (c) => paintDayCard(c, s, date: d, streak: streak, mood: mood, lifeScore: lifeScore));
  await shareImages([('selfstacker-day-$d.png', png)], caption: s.complete ? 'Every goal done today ✨ #SelfStacker' : 'My day with SelfStacker');
}
