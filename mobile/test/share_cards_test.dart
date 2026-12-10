import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/data/demo_server.dart';
import 'package:selfstacker/features/share/card_paint.dart';

void main() {
  test('numbers are grouped and formatted as on the website', () {
    expect(groupIn(1234567), '12,34,567');
    expect(groupIn(999), '999');
    expect(groupIn(5120), '5,120');
    expect(fmtValue(21840, 'mins'), '364h');
    expect(fmtValue(442, 'sleep'), '7h 22m');
    expect(fmtValue(3.84, 'mood'), '3.8');
    expect(fmtValue(78.4, 'pct'), '78%');
  });

  test('day strength and the hero ring follow the website', () {
    expect(const ShareDay('2026-01-01', null, true, false).strength, 0.6);
    expect(const ShareDay('2026-01-01', 0.4, false, false).strength, 0.4);
    expect(const ShareDay('2026-01-01', 0.4, false, true).strength, isNull);
    expect(heroOf({'habitRate': 82, 'checkins': 10, 'daysSoFar': 12}, ['habits'])?.text, '82%');
    expect(heroOf({'habitRate': 82, 'checkins': 10, 'daysSoFar': 12}, ['checkins'])?.label, 'of 12 days checked in');
    expect(heroOf({'habitRate': null, 'checkins': 0, 'daysSoFar': 12}, ['habits']), isNull);
  });

  testWidgets('every Wrapped card and share format draws to a PNG', (tester) async {
    await tester.runAsync(() async {
      final dir = Platform.environment['CARD_OUT'];
      if (dir != null) {
        for (final f in ['Bold', 'Regular', 'Medium', 'Black']) {
          final loader = FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(File('/opt/flutter/bin/cache/artifacts/material_fonts/Roboto-$f.ttf').readAsBytesSync())));
          await loader.load();
        }
        cardFont = 'Roboto';
      }
      final w = await demoServer('wrapped', {});
      final slides = [for (final s in w['slides'] as List) Slide.fromJson(Map<String, dynamic>.from(s as Map))];
      expect(slides.length, greaterThan(8));
      for (final (i, s) in slides.indexed) {
        final png = await renderPng(1080, 1920, (c) => paintSlide(c, s, shareThemes[i % 4], year: 2026, name: 'Alex'));
        expect(png.length, greaterThan(1000));
        if (dir != null) File('$dir/wrapped-$i-${s.id}.png').writeAsBytesSync(png);
      }
      final sh = await demoServer('share', {});
      final metrics = [for (final m in sh['metrics'] as List) ShareMetric.fromJson(Map<String, dynamic>.from(m as Map))].where((m) => !m.private).take(6).toList();
      final days = [for (final d in sh['daily'] as List) ShareDay.fromJson(Map<String, dynamic>.from(d as Map))];
      for (final f in cardFormats) {
        final png = await renderPng(f.w.toInt(), f.h.toInt(), (c) => paintShareCard(c, f, shareThemes[3], title: '${sh['period']}', subtitle: 'My month so far', name: 'Alex', hero: heroOf(Map<String, dynamic>.from(sh['input'] as Map), metrics.map((m) => m.id).toList()), metrics: metrics, days: days));
        expect(png.length, greaterThan(1000));
        if (dir != null) File('$dir/share-${f.id}.png').writeAsBytesSync(png);
      }
    });
  });
}
