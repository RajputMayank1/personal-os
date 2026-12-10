import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Study sounds, all made on the phone (nothing to download): slow ambient
/// music from soft chords and bells through a reverb, binaural beats for
/// focus, and a soft chime. Each sound is rendered once as a seamless loop.

const studyTracks = [(id: 'off', label: 'Silence'), (id: 'drift', label: 'Calm pads'), (id: 'night', label: 'Night'), (id: 'keys', label: 'Soft keys')];

/// The beat is the difference between the tone in each ear.
const studyBeats = [
  (id: 'off', label: 'Off', hint: '', hz: 0.0, carrier: 0.0),
  (id: 'alpha', label: 'Calm focus', hint: '10 Hz alpha · relaxed, steady reading', hz: 10.0, carrier: 200.0),
  (id: 'beta', label: 'Active focus', hint: '15 Hz beta · problem solving, practice', hz: 15.0, carrier: 220.0),
  (id: 'gamma', label: 'Deep focus', hint: '40 Hz gamma · hard concentration', hz: 40.0, carrier: 240.0),
];

/// Left and right ear frequencies for a beat of [hz] around [carrier].
(double, double) binauralPair(double hz, double carrier) => (carrier - hz / 2, carrier + hz / 2);

double midiHz(num m) => 440 * math.pow(2, (m - 69) / 12).toDouble();

class Song {
  const Song({required this.chords, required this.chordLen, required this.cutoff, required this.pad, this.bells, this.arp});
  final List<List<int>> chords;
  final double chordLen, cutoff, pad;
  final ({List<int> notes, double min, double max, double level})? bells;
  final ({double step, double rest, double level})? arp;
}

const songs = {
  // D major: Dmaj9, Bm9, Gmaj9, A6sus. Warm and open.
  'drift': Song(
    chords: [
      [50, 57, 61, 64, 66],
      [47, 54, 57, 61, 62],
      [43, 50, 54, 57, 59],
      [45, 52, 59, 62, 66],
    ],
    chordLen: 9,
    cutoff: 1700,
    pad: 0.22,
    bells: (notes: [74, 76, 78, 81, 83], min: 2.5, max: 6, level: 0.05),
  ),
  // A minor: Am9, Fmaj7, Cmaj7, Gadd9. Slower and darker, for late nights.
  'night': Song(
    chords: [
      [45, 52, 55, 59, 60],
      [41, 48, 52, 57],
      [48, 55, 59, 64],
      [43, 50, 57, 59],
    ],
    chordLen: 13,
    cutoff: 950,
    pad: 0.24,
    bells: (notes: [69, 72, 74, 76, 79], min: 5, max: 11, level: 0.035),
  ),
  // F major: Fmaj7, Dm9, Bbmaj7, C6, with a gentle broken-chord melody.
  'keys': Song(
    chords: [
      [53, 57, 60, 64],
      [50, 57, 60, 64, 65],
      [46, 53, 57, 62],
      [48, 55, 57, 64],
    ],
    chordLen: 8,
    cutoff: 2200,
    pad: 0.16,
    arp: (step: 0.75, rest: 0.4, level: 0.09),
  ),
};

const _rate = 22050;

/// 16-bit stereo WAV bytes from interleaved samples in -1..1.
Uint8List wav(Float32List lr) {
  final n = lr.length;
  final b = ByteData(44 + n * 2);
  void str(int o, String s) {
    for (var i = 0; i < s.length; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  str(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, Endian.little);
  str(8, 'WAVE');
  str(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 2, Endian.little);
  b.setUint32(24, _rate, Endian.little);
  b.setUint32(28, _rate * 4, Endian.little);
  b.setUint16(32, 4, Endian.little);
  b.setUint16(34, 16, Endian.little);
  str(36, 'data');
  b.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    b.setInt16(44 + i * 2, (lr[i].clamp(-1.0, 1.0) * 32767).round(), Endian.little);
  }
  return b.buffer.asUint8List();
}

/// Adds a struck note that rings out (a bell or a soft key) into [mono], wrapping round the loop.
void _pluck(Float32List mono, double hz, double t, double level, double ring) {
  final n = mono.length;
  final start = (t * _rate).round(), len = (ring * _rate).round();
  final attack = 0.015 * _rate;
  final k = math.log(0.0001 / level) / (len - attack);
  for (var i = 0; i < len; i++) {
    final g = i < attack ? level * i / attack : level * math.exp(k * (i - attack));
    final x = 2 * math.pi * i / _rate;
    mono[(start + i) % n] += g * (math.sin(x * hz) + 0.25 * math.sin(x * hz * 2.01));
  }
}

/// Renders one seamless loop of a song: chords, bells and keys, filtered and
/// sent through a soft stereo room.
Uint8List renderSong(String track) {
  final song = songs[track]!;
  final loopSec = song.chords.length * song.chordLen;
  final n = (loopSec * _rate).round();
  final mono = Float32List(n);
  final rnd = math.Random(track.hashCode);

  // Pads: a slow swell of two slightly detuned voices (sine and triangle).
  for (var c = 0; c < song.chords.length; c++) {
    final notes = song.chords[c];
    final start = (c * song.chordLen * _rate).round();
    final len = (song.chordLen * 1.5 * _rate).round();
    final attack = len * 0.35;
    final level = song.pad / notes.length;
    for (final m in notes) {
      final hz = midiHz(m);
      var ph1 = 0.0, ph2 = 0.0;
      final d1 = hz / _rate, d2 = hz * 1.004 / _rate;
      for (var i = 0; i < len; i++) {
        final g = i < attack ? level * i / attack : i > len - attack ? level * (len - i) / attack : level;
        final tri = 4 * (ph2 - (ph2 + 0.5).floorToDouble()).abs() - 1;
        mono[(start + i) % n] += g * (math.sin(2 * math.pi * ph1) + tri);
        ph1 += d1;
        ph2 += d2;
        if (ph1 > 1) ph1 -= 1;
        if (ph2 > 1) ph2 -= 1;
      }
    }
  }
  final bells = song.bells;
  if (bells != null) {
    for (var t = 3.0; t < loopSec; t += bells.min + rnd.nextDouble() * (bells.max - bells.min)) {
      _pluck(mono, midiHz(bells.notes[rnd.nextInt(bells.notes.length)]), t, bells.level, 4);
    }
  }
  final arp = song.arp;
  if (arp != null) {
    for (var t = 0.0; t < loopSec; t += arp.step) {
      final current = song.chords[(t / song.chordLen).floor() % song.chords.length];
      if (rnd.nextDouble() > arp.rest) _pluck(mono, midiHz(current[rnd.nextInt(current.length)] + 12), t, arp.level, 2.5);
    }
  }

  // A breathing low-pass (whole cycles per loop, so it joins up), then a
  // small stereo room. Run twice so the second pass starts warmed up.
  final lfoCycles = math.max(1, (0.05 * loopSec).round());
  final combL = [1116, 1188, 1277, 1356].map((x) => x ~/ 2).toList(), combR = [1139, 1211, 1300, 1379].map((x) => x ~/ 2).toList();
  final bufL = [for (final c in combL) Float32List(c)], bufR = [for (final c in combR) Float32List(c)];
  final idxL = List.filled(4, 0), idxR = List.filled(4, 0);
  final dampL = List.filled(4, 0.0), dampR = List.filled(4, 0.0);
  final apL = [Float32List(278), Float32List(110)], apR = [Float32List(301), Float32List(123)];
  final apIL = [0, 0], apIR = [0, 0];
  var lp1 = 0.0, lp2 = 0.0;
  final out = Float32List(n * 2);

  double comb(double x, List<Float32List> bufs, List<int> idx, List<double> damp) {
    var sum = 0.0;
    for (var j = 0; j < 4; j++) {
      final b = bufs[j];
      final y = b[idx[j]];
      damp[j] = y * 0.6 + damp[j] * 0.4;
      b[idx[j]] = x + damp[j] * 0.86;
      idx[j] = (idx[j] + 1) % b.length;
      sum += y;
    }
    return sum;
  }

  double allpass(double x, List<Float32List> bufs, List<int> idx) {
    for (var j = 0; j < 2; j++) {
      final b = bufs[j];
      final y = b[idx[j]];
      b[idx[j]] = x + y * 0.5;
      x = y - x;
      idx[j] = (idx[j] + 1) % b.length;
    }
    return x;
  }

  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < n; i++) {
      final cutoff = song.cutoff * (1 + 0.25 * math.sin(2 * math.pi * lfoCycles * i / n));
      final a = 1 - math.exp(-2 * math.pi * cutoff / _rate);
      lp1 += a * (mono[i] - lp1);
      lp2 += a * (lp1 - lp2);
      final dry = lp2;
      final x = dry * 0.015;
      final wl = allpass(comb(x, bufL, idxL, dampL), apL, apIL);
      final wr = allpass(comb(x, bufR, idxR, dampR), apR, apIR);
      if (pass == 1) {
        out[i * 2] = dry + wl * 1.2;
        out[i * 2 + 1] = dry + wr * 1.2;
      }
    }
  }
  var peak = 0.0;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  final gain = peak > 0 ? 0.8 / peak : 1.0;
  for (var i = 0; i < out.length; i++) {
    out[i] *= gain;
  }
  return wav(out);
}

/// Two pure tones, one in each ear, as a 2-second loop of whole cycles.
Uint8List renderBeats(String beat) {
  final b = studyBeats.firstWhere((x) => x.id == beat);
  final (l, r) = binauralPair(b.hz, b.carrier);
  final n = 2 * _rate;
  final out = Float32List(n * 2);
  for (var i = 0; i < n; i++) {
    final t = i / _rate;
    out[i * 2] = 0.3 * math.sin(2 * math.pi * l * t);
    out[i * 2 + 1] = 0.3 * math.sin(2 * math.pi * r * t);
  }
  return wav(out);
}

/// Two soft notes: rising for "back to focus", falling for "break" or "done".
Uint8List renderChime(bool up) {
  final notes = up ? [523.0, 784.0] : [784.0, 523.0];
  final n = (1.3 * _rate).round();
  final out = Float32List(n * 2);
  for (var k = 0; k < 2; k++) {
    final start = (k * 0.28 * _rate).round();
    final len = (0.9 * _rate).round(), attack = (0.02 * _rate).round();
    final decay = math.log(0.001 / 0.25) / (len - attack);
    for (var i = 0; i < len && start + i < n; i++) {
      final g = i < attack ? 0.25 * i / attack : 0.25 * math.exp(decay * (i - attack));
      final v = g * math.sin(2 * math.pi * notes[k] * i / _rate);
      out[(start + i) * 2] += v;
      out[(start + i) * 2 + 1] += v;
    }
  }
  return wav(out);
}

/// Plays the study sounds; one music track and one beat at a time.
class StudySound {
  StudySound._();
  static final _music = AudioPlayer(), _beats = AudioPlayer(), _chime = AudioPlayer();
  static final _cache = <String, Uint8List>{};
  static double _volume = 0.5;
  static bool _setUp = false;
  static Timer? _fadeMusic, _fadeBeats;

  static Future<void> _ready() async {
    if (_setUp) return;
    _setUp = true;
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build());
    } catch (_) {}
    await _music.setReleaseMode(ReleaseMode.loop);
    await _beats.setReleaseMode(ReleaseMode.loop);
  }

  static Future<Uint8List> _get(String key, Uint8List Function(String) make) async =>
      _cache[key] ??= await compute(make, key.substring(key.indexOf(':') + 1));

  static void _fadeIn(AudioPlayer p, double to, void Function(Timer) keep) {
    var step = 0;
    keep(Timer.periodic(const Duration(milliseconds: 150), (t) {
      step++;
      p.setVolume(to * math.min(1, step / 20));
      if (step >= 20) t.cancel();
    }));
  }

  static Future<void> playMusic(String track) async {
    _fadeMusic?.cancel();
    await _music.stop();
    if (track == 'off') return;
    try {
      await _ready();
      final bytes = await _get('song:$track', renderSong);
      await _music.setVolume(0);
      await _music.play(BytesSource(bytes, mimeType: 'audio/wav'));
      _fadeIn(_music, _volume, (t) => _fadeMusic = t);
    } catch (_) {}
  }

  static Future<void> playBeats(String beat) async {
    _fadeBeats?.cancel();
    await _beats.stop();
    if (beat == 'off') return;
    try {
      await _ready();
      final bytes = await _get('beat:$beat', renderBeats);
      await _beats.setVolume(0);
      await _beats.play(BytesSource(bytes, mimeType: 'audio/wav'));
      _fadeIn(_beats, _volume * 0.55, (t) => _fadeBeats = t);
    } catch (_) {}
  }

  static void setVolume(double v) {
    _volume = v;
    _fadeMusic?.cancel();
    _fadeBeats?.cancel();
    _music.setVolume(v);
    _beats.setVolume(v * 0.55);
  }

  static Future<void> stop() async {
    _fadeMusic?.cancel();
    _fadeBeats?.cancel();
    await Future.wait([_music.stop(), _beats.stop()]);
  }

  static Future<void> chime({bool up = false}) async {
    try {
      final bytes = _cache['chime:$up'] ??= renderChime(up);
      await _chime.stop();
      await _chime.play(BytesSource(bytes, mimeType: 'audio/wav'));
    } catch (_) {}
  }
}
