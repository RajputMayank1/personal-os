import '../../core/dates.dart';

/// Models and rules for the vault, selfies, letters and the gratitude jar.
/// No Flutter here, so it can all be tested without a phone.

// ---------------------------------------------------------------- Vault

enum VaultKind { person, voice, dream, why, promise }

extension VaultKindInfo on VaultKind {
  String get emoji => const ['❤️', '🎙️', '🚗', '🎬', '✍️'][index];
  String get label => const ['Loved one', 'Voice note', 'Dream goal', 'Why I started', 'Promise'][index];
  String get hint => const [
        'A photo of someone you do this for',
        'Their voice, saying they believe in you',
        'The car, home, place or body you are working towards',
        'A short video of you on day 1, saying why',
        'A line you wrote, or a promise you made to someone',
      ][index];
}

class VaultItem {
  VaultItem({
    required this.id,
    required this.kind,
    required this.title,
    this.note = '',
    this.file,
    this.photo,
    this.goalId,
    this.inNudges = true,
    required this.createdAt,
  });

  final String id;
  final VaultKind kind;

  /// The person's name ("Maa"), the dream ("Thar 4x4") or the promise itself.
  String title;
  String note;

  /// The main file: photo, voice note or video (relative to the private folder).
  String? file;

  /// A photo to show with a voice note (their face while their voice plays).
  String? photo;

  /// A savings goal this dream is paid for from, for the progress meter.
  String? goalId;

  /// Whether this can come up as a reminder when you drift.
  bool inNudges;
  final String createdAt;

  String? get picture => kind == VaultKind.voice ? photo : (kind == VaultKind.why ? null : file);

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'note': note,
        'file': file,
        'photo': photo,
        'goal_id': goalId,
        'in_nudges': inNudges,
        'created_at': createdAt,
      };

  factory VaultItem.fromJson(Map<String, dynamic> j) => VaultItem(
        id: '${j['id']}',
        kind: VaultKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => VaultKind.promise),
        title: '${j['title'] ?? ''}',
        note: '${j['note'] ?? ''}',
        file: j['file'] as String?,
        photo: j['photo'] as String?,
        goalId: j['goal_id'] as String?,
        inNudges: j['in_nudges'] != false,
        createdAt: '${j['created_at'] ?? ''}',
      );
}

/// How far someone has drifted, and what to show them.
enum NudgeLevel { none, gentle, loved, voice, why, soft }

class Nudge {
  const Nudge(this.level, this.missed, this.item, {this.comeback = false});
  final NudgeLevel level;
  final int missed;
  final VaultItem? item;

  /// Back after a gap: welcome them instead of warning about a streak.
  final bool comeback;

  bool get show => comeback || level != NudgeLevel.none;

  String get headline {
    final who = item?.kind == VaultKind.person || item?.kind == VaultKind.voice ? item!.title : null;
    if (comeback) return 'Welcome back. Look who\'s still cheering for you.';
    return switch (level) {
      NudgeLevel.none => '',
      NudgeLevel.soft => 'Go easy on yourself today. ${who != null ? '$who loves you either way.' : 'One small thing is enough.'}',
      NudgeLevel.gentle => item?.kind == VaultKind.dream ? 'Remember what you\'re working towards: ${item!.title}.' : 'Nothing logged yet today. One minute keeps you on track.',
      NudgeLevel.loved => who != null ? 'Do it for $who today.' : 'Two quiet days. Someone is counting on you.',
      NudgeLevel.voice => who != null ? '$who has something to tell you.' : 'Listen to why you started.',
      NudgeLevel.why => 'It\'s been $missed days. Watch why you started, then do just one tiny thing.',
    };
  }
}

/// Days without any logging, up to today. Before the evening, today isn't
/// counted as missed yet.
int missedDays(String today, String? lastActive, {required bool evening}) {
  if (lastActive == null) return 0; // brand new: nothing to remind about
  final gap = parseIso(today).difference(parseIso(lastActive)).inDays;
  if (gap <= 0) return 0;
  return evening ? gap : gap - 1;
}

/// The most recent active day before [today], or today itself.
String? lastActiveDay(Iterable<String> active, String today) {
  String? best;
  for (final d in active) {
    if (d.compareTo(today) <= 0 && (best == null || d.compareTo(best) > 0)) best = d;
  }
  return best;
}

/// Active today after a gap of [minGap] or more quiet days.
bool isComeback(Set<String> active, String today, {int minGap = 2}) {
  if (!active.contains(today)) return false;
  final before = lastActiveDay(active.where((d) => d.compareTo(today) < 0), today);
  if (before == null) return false;
  return parseIso(today).difference(parseIso(before)).inDays - 1 >= minGap;
}

/// Day 1 missed → a dream; day 2 → a loved one; days 3–4 → their voice;
/// day 5 or more → your "why I started" video. On a low-mood day it stays soft.
NudgeLevel levelFor(int missed, {bool lowMood = false}) {
  if (missed <= 0) return NudgeLevel.none;
  if (lowMood) return NudgeLevel.soft;
  if (missed == 1) return NudgeLevel.gentle;
  if (missed == 2) return NudgeLevel.loved;
  if (missed <= 4) return NudgeLevel.voice;
  return NudgeLevel.why;
}

const _prefer = {
  NudgeLevel.gentle: [VaultKind.dream, VaultKind.promise, VaultKind.person],
  NudgeLevel.loved: [VaultKind.person, VaultKind.voice, VaultKind.dream],
  NudgeLevel.voice: [VaultKind.voice, VaultKind.person, VaultKind.why],
  NudgeLevel.why: [VaultKind.why, VaultKind.voice, VaultKind.person],
  NudgeLevel.soft: [VaultKind.person, VaultKind.promise, VaultKind.dream],
};

/// The item for a level, picking a different one each day when there are several.
VaultItem? pickItem(List<VaultItem> items, NudgeLevel level, String today) {
  final pool = items.where((i) => i.inNudges).toList();
  if (pool.isEmpty) return null;
  for (final kind in _prefer[level] ?? VaultKind.values) {
    final of = pool.where((i) => i.kind == kind).toList();
    if (of.isNotEmpty) return of[dayIndex(today) % of.length];
  }
  return pool[dayIndex(today) % pool.length];
}

int dayIndex(String date) => parseIso(date).difference(DateTime.utc(2020)).inDays;

Nudge nudgeFor({
  required List<VaultItem> items,
  required Set<String> active,
  required String today,
  required bool evening,
  bool lowMood = false,
  String? pausedUntil,
}) {
  if (pausedUntil != null && today.compareTo(pausedUntil) <= 0) return const Nudge(NudgeLevel.none, 0, null);
  if (isComeback(active, today)) {
    return Nudge(NudgeLevel.none, 0, pickItem(items, NudgeLevel.loved, today), comeback: true);
  }
  final missed = missedDays(today, lastActiveDay(active, today), evening: evening);
  final level = levelFor(missed, lowMood: lowMood);
  return Nudge(level, missed, level == NudgeLevel.none ? null : pickItem(items, level, today));
}

/// Notification text for the next few evenings if nothing gets logged.
/// [names] are shown only when the person allowed names on the lock screen.
List<(String date, String title, String body)> nudgePlan({
  required String today,
  required String? lastActive,
  required List<VaultItem> items,
  required bool showNames,
  int days = 5,
}) {
  final out = <(String, String, String)>[];
  final activeToday = lastActive == today;
  for (var i = activeToday ? 1 : 0; i < days + (activeToday ? 1 : 0); i++) {
    final date = addDays(today, i);
    final missed = missedDays(date, lastActive ?? today, evening: true);
    final level = levelFor(missed);
    if (level == NudgeLevel.none) continue;
    final item = pickItem(items, level, date);
    final name = showNames && item != null && (item.kind == VaultKind.person || item.kind == VaultKind.voice) ? item.title : null;
    final dream = showNames && item?.kind == VaultKind.dream ? item!.title : null;
    final (title, body) = switch (level) {
      NudgeLevel.gentle => ('Nothing logged today', dream != null ? 'One minute closer to $dream.' : 'One minute keeps you on track.'),
      NudgeLevel.loved => (name != null ? 'Do it for $name today ❤️' : 'Someone is counting on you ❤️', 'Two quiet days. Open SelfStacker and log one thing.'),
      NudgeLevel.voice => (name != null ? '$name has something to tell you 🎙️' : 'A message is waiting for you 🎙️', 'Open SelfStacker to listen.'),
      _ => ('Remember why you started', '$missed quiet days. One tiny thing today is enough.'),
    };
    out.add((date, title, body));
  }
  return out;
}

/// Progress towards a dream from its savings goal: 0..1, and years left at
/// [perMonth] (null when there's no pace to go by).
(double, double?) dreamProgress(num saved, num target, {num perMonth = 0}) {
  if (target <= 0) return (0, null);
  final p = (saved / target).clamp(0, 1).toDouble();
  final left = target - saved;
  if (left <= 0) return (1, 0);
  if (perMonth <= 0) return (p, null);
  return (p, left / perMonth / 12);
}

// ---------------------------------------------------------------- Selfies

class Selfie {
  Selfie({required this.date, required this.slot, required this.file, this.mood, this.energy, required this.takenAt});
  final String date;

  /// 'morning' or 'night'.
  final String slot;
  final String file;
  int? mood, energy;
  final String takenAt;

  Map<String, dynamic> toJson() => {'date': date, 'slot': slot, 'file': file, 'mood': mood, 'energy': energy, 'taken_at': takenAt};
  factory Selfie.fromJson(Map<String, dynamic> j) => Selfie(
        date: '${j['date']}',
        slot: j['slot'] == 'night' ? 'night' : 'morning',
        file: '${j['file']}',
        mood: (j['mood'] as num?)?.toInt(),
        energy: (j['energy'] as num?)?.toInt(),
        takenAt: '${j['taken_at'] ?? ''}',
      );
}

/// Which slot a selfie taken at [hour] belongs to: before 3 pm is morning.
String slotForHour(int hour) => hour >= 4 && hour < 15 ? 'morning' : 'night';

/// Frames for a timelapse, oldest first: one slot, or both in day order.
List<Selfie> timelapseFrames(List<Selfie> all, {String? slot, String? from, String? to}) {
  final out = all.where((s) => (slot == null || s.slot == slot) && (from == null || s.date.compareTo(from) >= 0) && (to == null || s.date.compareTo(to) <= 0)).toList()
    ..sort((a, b) {
      final c = a.date.compareTo(b.date);
      return c != 0 ? c : (a.slot == b.slot ? 0 : (a.slot == 'morning' ? -1 : 1));
    });
  return out;
}

/// Days in a row (ending today or yesterday) with at least one selfie.
int selfieStreak(Iterable<Selfie> all, String today) {
  final days = {for (final s in all) s.date};
  var d = days.contains(today) ? today : addDays(today, -1);
  var n = 0;
  while (days.contains(d)) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}

// ---------------------------------------------------------------- Letters

class Letter {
  Letter({required this.id, required this.writtenOn, required this.opensOn, required this.title, required this.body, this.openedOn});
  final String id, writtenOn, opensOn;
  String title, body;
  String? openedOn;

  bool sealed(String today) => today.compareTo(opensOn) < 0;
  bool ready(String today) => !sealed(today) && openedOn == null;
  int daysLeft(String today) => parseIso(opensOn).difference(parseIso(today)).inDays;

  Map<String, dynamic> toJson() => {'id': id, 'written_on': writtenOn, 'opens_on': opensOn, 'title': title, 'body': body, 'opened_on': openedOn};
  factory Letter.fromJson(Map<String, dynamic> j) => Letter(
        id: '${j['id']}',
        writtenOn: '${j['written_on']}',
        opensOn: '${j['opens_on']}',
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        openedOn: j['opened_on'] as String?,
      );
}

const letterChoices = [(30, 'In 30 days'), (90, 'In 3 months'), (182, 'In 6 months'), (365, 'In a year')];

/// "Opens in 12 days", "Opens tomorrow", "Ready to open".
String letterCountdown(Letter l, String today) {
  final d = l.daysLeft(today);
  if (d <= 0) return 'Ready to open';
  if (d == 1) return 'Opens tomorrow';
  if (d < 60) return 'Opens in $d days';
  return 'Opens in ${(d / 30).round()} months';
}

// ---------------------------------------------------------------- Gratitude jar

class JarNote {
  JarNote({required this.id, required this.date, required this.text, this.fromCheckin = false});
  final String id, date, text;
  final bool fromCheckin;

  Map<String, dynamic> toJson() => {'id': id, 'date': date, 'text': text};
  factory JarNote.fromJson(Map<String, dynamic> j) => JarNote(id: '${j['id']}', date: '${j['date']}', text: '${j['text'] ?? ''}');
}

/// A memory from the jar, not from the last week (so it's a real throwback when there are older ones).
JarNote? shakeJar(List<JarNote> notes, String today, int seed) {
  if (notes.isEmpty) return null;
  final older = notes.where((n) => n.date.compareTo(addDays(today, -7)) < 0).toList();
  final pool = older.isNotEmpty ? older : notes;
  return pool[seed.abs() % pool.length];
}

/// Mood at or below 2 today, or yesterday when today has none yet.
bool lowMoodNow(int? today, int? yesterday) => (today ?? yesterday) != null && (today ?? yesterday)! <= 2;
