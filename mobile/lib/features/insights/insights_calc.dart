/// Average of the values that were actually logged; null when none were.
double? mean(Iterable<num> xs) {
  final l = xs.toList();
  return l.isEmpty ? null : l.fold<double>(0, (s, x) => s + x) / l.length;
}
