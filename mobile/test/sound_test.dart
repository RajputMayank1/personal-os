import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/study/sound.dart';

void main() {
  test('binaural pairs and notes', () {
    expect(binauralPair(10, 200), (195, 205));
    expect(midiHz(69), 440);
    expect(midiHz(81), closeTo(880, 1e-9));
  });

  test('renders every song as a clean, seamless loop', () {
    for (final t in songs.keys) {
      final sw = Stopwatch()..start();
      final b = renderSong(t);
      sw.stop();
      final d = ByteData.sublistView(b);
      expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
      final samples = (b.length - 44) ~/ 2;
      final song = songs[t]!;
      expect(samples, (song.chords.length * song.chordLen * 22050).round() * 2);
      var peak = 0;
      for (var i = 44; i < b.length; i += 2) {
        final v = d.getInt16(i, Endian.little).abs();
        if (v > peak) peak = v;
      }
      expect(peak, inInclusiveRange(20000, 27000), reason: t);
      // The end flows into the start: no big jump at the seam.
      final first = d.getInt16(44, Endian.little), last = d.getInt16(b.length - 4, Endian.little);
      expect((first - last).abs(), lessThan(3000), reason: t);
      // ignore: avoid_print
      print('$t rendered in ${sw.elapsedMilliseconds} ms');
    }
  });

  test('beats and chimes', () {
    expect(renderBeats('alpha').length, 44 + 2 * 22050 * 2 * 2);
    expect(renderChime(true).length, greaterThan(44));
  });
}
