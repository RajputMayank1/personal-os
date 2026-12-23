import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/core/dates.dart';
import 'package:selfstacker/features/futures/futures_calc.dart';

const today = '2026-12-23';

Map<String, num> days(num Function(int i) f, {int n = 56}) => {for (var i = 1; i <= n; i++) addDays(today, -i): f(i)};

FuturesData data({Map<LeverId, Map<String, num>> of = const {}, Map<String, num> mood = const {}, ReadingBook? book, List<SavingsTarget> savings = const [], int? wake}) => FuturesData(
      origin: today,
      today: today,
      levers: [for (final e in of.entries) Lever.from(e.key, e.value)!],
      mood: mood,
      book: book,
      savings: savings,
      wakeMin: wake,
    );

void main() {
  test('a lever needs a week of days', () {
    expect(Lever.from(LeverId.steps, days((_) => 5000, n: 6)), isNull);
    expect(Lever.from(LeverId.steps, days((_) => 5000, n: 7))!.now, 5000);
    expect(Lever.from(LeverId.pages, days((_) => 0)), isNull);
  });

  test('days without an entry count as zero from the first one', () {
    final m = withZeros({'2026-12-18': 20, '2026-12-20': 10}, '2026-12-22');
    expect(m.length, 5);
    expect(m['2026-12-19'], 0);
    expect(m['2026-12-17'], isNull);
  });

  test('workouts are counted by the week', () {
    final l = Lever.from(LeverId.workouts, days((i) => i % 7 == 0 || i % 7 == 3 ? 1 : 0))!;
    expect(l.now, closeTo(2, 1e-9));
    final d = data(of: {LeverId.workouts: l.daily});
    expect(totalText(d, d.levers.first, 3, 70), '30');
    expect(gainText(d, d.levers.first, 3, 70), '+10 workouts');
  });

  test('spending less is the better direction', () {
    final d = data(of: {LeverId.spend: days((_) => 500)});
    final l = d.levers.first;
    expect(l.gainPerDay(400), 100);
    expect(gainText(d, l, 400, 365), '₹36,500 kept');
    expect(gainText(d, l, 600, 365), '₹36,500 more spent');
  });

  test('the slider leaves "now" exact and snaps the rest', () {
    final l = Lever.from(LeverId.steps, days((_) => 7240))!;
    expect(l.snap(7300), 7240);
    expect(l.snap(8590), 8500);
  });

  test('a change shows once it beats the usual swing', () {
    final l = Lever.from(LeverId.steps, days((i) => i.isEven ? 6000 : 8000))!;
    expect(l.now, 7000);
    // sd is about 1009, so a 1,000 step change needs about four days: a week at least.
    expect(daysToShow(l, 8000), 7);
    expect(daysToShow(l, 7200), greaterThan(90));
    expect(daysToShow(l, 7000), isNull);
  });

  test('a book is finished sooner, and savings are paid by the difference alone', () {
    final d = data(
      of: {LeverId.pages: days((_) => 10), LeverId.spend: days((_) => 500)},
      book: const ReadingBook('Dune', 200),
      savings: const [SavingsTarget('Laptop', '💻', 20000), SavingsTarget('Goa', '🏖️', 5000)],
    );
    final ms = milestones(d, {LeverId.pages: 20, LeverId.spend: 400}, 365);
    final dune = ms.firstWhere((m) => m.text.contains('Dune'));
    expect((dune.day, dune.nowDay, dune.sooner), (10, 20, 10));
    // ₹100 a day: Goa after 50 days, then the laptop after 250.
    expect(ms.where((m) => m.onlyHere).map((m) => m.day), [50, 250]);
    expect(ms.map((m) => m.day).toList(), [...ms.map((m) => m.day)]..sort());
    expect(highlights(ms, perLever: 1).length, 2);
  });

  test('nothing changed has no milestones', () {
    final d = data(of: {LeverId.pages: days((_) => 10)});
    expect(milestones(d, {LeverId.pages: 10}, 365), isEmpty);
    expect(changed(d, {LeverId.pages: 5}), hasLength(1));
    expect(changed(d, {LeverId.pages: 5}, betterOnly: true), isEmpty);
  });

  test('finds days already like the future, and compares mood on them', () {
    final d = data(
      of: {LeverId.sleep: days((i) => i % 4 == 0 ? 480 : 400), LeverId.steps: days((i) => i % 2 == 0 ? 9000 : 5000)},
      mood: days((i) => i % 4 == 0 ? (i % 8 == 0 ? 5 : 4) : (i % 3 == 0 ? 2 : 3)),
    );
    final l = livedDays(d, {LeverId.sleep: 480, LeverId.steps: 9000});
    expect((l.days.length, l.of), (14, 56));
    expect(l.days.last, addDays(today, -4));
    expect(l.moodSays, 'up');
    // Out of reach together: the nearest day had one of the two.
    final far = livedDays(d, {LeverId.sleep: 540, LeverId.steps: 9000});
    expect(far.days, isEmpty);
    expect((far.closest, far.closestMet, far.wanted), (addDays(today, -2), 1, 2));
  });

  test('progress places you between the two roads', () {
    const c = ChosenFuture(on: '2026-12-13', until: '2027-12-31', from: {LeverId.steps: 6000, LeverId.workouts: 1}, to: {LeverId.steps: 8000, LeverId.workouts: 3});
    final p = progressOf(c, {
      LeverId.steps: {for (var i = 0; i < 10; i++) addDays(c.on, i): 7500},
      LeverId.workouts: {c.on: 1, addDays(c.on, 1): 0}, // two days isn't enough
    }, today);
    expect(p.day, 11);
    expect(p.share, 0.75);
    expect(p.parts.last.share, isNull);
    expect(progressOf(c, const {}, c.on).share, isNull);
    expect(progressOf(c, const {}, '2028-01-01').arrived, isTrue);
  });

  test('a chosen future survives being saved', () {
    const c = ChosenFuture(on: today, until: '2027-12-31', from: {LeverId.sleep: 418.5}, to: {LeverId.sleep: 465});
    final r = ChosenFuture.fromJson(c.toJson())!;
    expect((r.on, r.until), (c.on, c.until));
    expect(r.from, c.from);
    expect(r.to, c.to);
    expect(ChosenFuture.fromJson({'on': today}), isNull);
  });

  test('habits fit what the app accepts', () {
    final d = data(of: {for (final id in LeverId.values) id: days((i) => id == LeverId.workouts ? (i % 3 == 0 ? 1 : 0) : id == LeverId.pages ? 10 : 300)}, wake: 6 * 60 + 45);
    final t = futurePresets.first.apply(d);
    for (final l in d.levers) {
      final h = habitFor(d, l, t[l.id]!, today)!;
      expect(h.name.length, lessThanOrEqualTo(60));
      expect(h.goalValue == null, h.goalUnit == null);
      if (h.perWeek != null) expect(h.perWeek, inInclusiveRange(1, 6));
    }
    final sleep = d.lever(LeverId.sleep)!;
    expect(habitFor(d, sleep, 465, today)!.name, 'In bed by 11:00 pm');
    expect(habitFor(d, sleep, 300, today), isNull);
  });

  test('presets move things the right way', () {
    final d = data(of: {LeverId.sleep: days((_) => 420), LeverId.spend: days((_) => 500), LeverId.steps: days((_) => 6000)});
    for (final p in futurePresets) {
      for (final l in changed(d, p.apply(d))) {
        expect(l.gainPerDay(p.apply(d)[l.id]!) > 0, p.id != 'slide', reason: '${p.id} ${l.id}');
      }
    }
    // Sleep is never pushed past eight and a half hours.
    final long = data(of: {LeverId.sleep: days((_) => 530)});
    expect(changed(long, futurePresets.first.apply(long)), isEmpty);
  });

  test('looks ahead to the end of next year once it is July', () {
    expect(horizons(today)[2], ('End of 2027', '2027-12-31'));
    expect(horizons('2027-02-01')[2], ('End of 2027', '2027-12-31'));
  });

  test('the letter says what changed and what it adds up to', () {
    final d = data(of: {LeverId.pages: days((_) => 10), LeverId.spend: days((_) => 500)});
    final s = letterDraft(d, {LeverId.pages: 20, LeverId.spend: 400}, '2027-12-31');
    expect(s, contains('reading 20 pages a day instead of 10 and spending ₹400 a day on extras instead of ₹500'));
    expect(s, contains('3,730 pages and ₹37,300 kept'));
  });
}
