/// A plain-language pattern: "Mood is 0.8 higher on days you walk".
class Pattern {
  Pattern(this.label, this.metric, this.diff, this.withN, this.withoutN);
  final String label; // "on days you Morning walk"
  final String metric; // "mood"
  final double diff;
  final int withN, withoutN;

  String get sentence {
    final word = diff > 0 ? 'higher' : 'lower';
    return 'Your $metric is ${diff.abs().toStringAsFixed(1)} $word $label';
  }

  String get strength => withN >= 10 && withoutN >= 10 && diff.abs() >= 0.6 ? 'Strong pattern' : withN >= 7 && withoutN >= 7 ? 'Likely pattern' : 'Early hint';
}

double? mean(Iterable<num> xs) {
  final l = xs.toList();
  return l.isEmpty ? null : l.fold<double>(0, (s, x) => s + x) / l.length;
}

/// Compares [metric] on days where [flag] is true vs false. Needs 5+ days on
/// each side and a gap of at least 0.3, like the web app's early hints.
Pattern? compare(String label, String metric, Map<String, num> values, Map<String, bool> flag) {
  final yes = <num>[], no = <num>[];
  values.forEach((d, v) {
    final f = flag[d];
    if (f == null) return;
    (f ? yes : no).add(v);
  });
  if (yes.length < 5 || no.length < 5) return null;
  final diff = mean(yes)! - mean(no)!;
  if (diff.abs() < 0.3) return null;
  return Pattern(label, metric, diff, yes.length, no.length);
}
