import '../../core/dates.dart';

/// Days until the next birthday (0 = today) and the age they turn, if known.
(int, int?)? nextBirthday(Map<String, dynamic> p, String today) {
  final m = p['birthday_month'] as int?, d = p['birthday_day'] as int?;
  if (m == null || d == null) return null;
  final t = parseIso(today);
  var next = DateTime.utc(t.year, m, d.clamp(1, DateTime.utc(t.year, m + 1, 0).day));
  if (next.isBefore(t)) next = DateTime.utc(t.year + 1, m, d.clamp(1, DateTime.utc(t.year + 1, m + 1, 0).day));
  final y = p['birth_year'] as int?;
  return (next.difference(t).inDays, y == null ? null : next.year - y);
}

/// Days until (negative: past) they're due a catch-up, or null without a cadence.
int? contactDueIn(Map<String, dynamic> p, String today) {
  final every = p['contact_every_days'] as int?;
  if (every == null) return null;
  final last = p['last_contacted'] as String?;
  if (last == null) return 0;
  return parseIso(addDays(last, every)).difference(parseIso(today)).inDays;
}

/// The next due date after a renewal, [months] on.
String rollForward(String due, int months) {
  final d = parseIso(due);
  final target = DateTime.utc(d.year, d.month + months, 1);
  final lastDay = DateTime.utc(target.year, target.month + 1, 0).day;
  return isoDate(DateTime.utc(target.year, target.month, d.day.clamp(1, lastDay)));
}
