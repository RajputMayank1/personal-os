import 'package:flutter/material.dart';

import '../../core/share_file.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../share/card_paint.dart' show CardCanvas, renderPng;
import 'fork_chart.dart';
import 'futures_calc.dart';

const _w = 1080.0, _h = 1920.0;

/// The story-size card: one change, its fork and what it adds up to. Money is
/// only ever a percentage.
void paintFutureCard(Canvas canvas, {required FuturesData d, required Lever l, required double to, required String until, required ForkStrand strand}) {
  final rect = const Rect.fromLTWH(0, 0, _w, _h);
  canvas.drawRect(rect, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [ForkColors.top, ForkColors.bottom]).createShader(rect));
  const x = 84.0;
  double say(String s, double y, TextStyle style, {double width = _w - 2 * x}) {
    final tp = TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr)..layout(maxWidth: width);
    tp.paint(canvas, Offset(x, y));
    return y + tp.height;
  }

  final days = daysBetween(d.origin, until);
  final gain = l.gainPerDay(to);
  final money = l.id == LeverId.spend;
  final pct = l.now == 0 ? 0 : ((to - l.now).abs() / l.now * 100).round();
  final head = money ? '$pct% ${to < l.now ? 'less' : 'more'} spent on extras' : gainText(d, l, to, days);
  final change = money ? 'One small change, every day until ${dayMonthYear(until)}.' : 'From ${paceText(d, l.id, l.now)} to ${paceText(d, l.id, to)}, until ${dayMonthYear(until)}.';
  var y = say('TWO FUTURES', 210, const TextStyle(color: ForkColors.muted, fontSize: 32, fontWeight: FontWeight.w600, letterSpacing: 3));
  y = say('Same me, two roads.', y + 18, const TextStyle(color: ForkColors.text, fontSize: 76, fontWeight: FontWeight.w700, letterSpacing: -2, height: 1.1));

  canvas.save();
  canvas.translate(0, 500);
  ForkPainter(main: strand, others: const [], days: days, draw: 1, showLabels: false, scale: 3).paint(canvas, const Size(_w, 740));
  canvas.restore();

  y = say(head, 1300, AppType.serif(size: 104, color: gain < 0 ? ForkColors.worse : ForkColors.next).copyWith(height: 1.08, letterSpacing: -2));
  final picture = pictureText(d, l, to, days);
  if (picture != null) y = say('That\'s $picture.', y + 20, const TextStyle(color: ForkColors.text, fontSize: 46, fontWeight: FontWeight.w500, height: 1.25));
  say(change, y + 20, const TextStyle(color: ForkColors.muted, fontSize: 38, height: 1.35));
  say('Made with SelfStacker', _h - 130, const TextStyle(color: ForkColors.muted, fontSize: 30, fontWeight: FontWeight.w600));
}

Future<void> showFutureShare(BuildContext context, {required FuturesData d, required Targets targets, required LeverId focus, required String until, required ForkStrand strand}) {
  final l = d.lever(focus)!;
  // The road ahead only: your past days and progress aren't on the card.
  final s = ForkStrand(gain: strand.gain, sd: strand.sd, strength: strand.strength, past: strand.past, marks: strand.marks);
  void paint(Canvas c) => paintFutureCard(c, d: d, l: l, to: targets[focus]!, until: until, strand: s);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
            child: CardCanvas(width: _w, height: _h, paint: paint),
          ),
          const SizedBox(height: 12),
          Text('Only this one change is on the card. Amounts of money never are.', textAlign: TextAlign.center, style: TextStyle(color: context.pal.muted, fontSize: 12.5)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => attempt(context, () async => shareFile('two-futures.png', 'image/png', bytes: await renderPng(_w.toInt(), _h.toInt(), paint))),
              icon: const Icon(Icons.ios_share),
              label: const Text('Share image'),
            ),
          ),
        ]),
      ),
    ),
  );
}
