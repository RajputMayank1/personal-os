import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/fitness/exercises.dart';
import 'package:selfstacker/features/fitness/figure.dart';
import 'package:selfstacker/features/fitness/gym_exercises.dart';
import 'package:selfstacker/features/fitness/plan.dart';

FitnessGoal goal({String category = 'lose_weight', String level = 'beginner', int minutes = 20, String? place}) => FitnessGoal.fromRow({
      'place': place,
      'id': 'g',
      'goal_text': 'x',
      'category': category,
      'level': level,
      'days_per_week': 3,
      'minutes': minutes,
      'start_date': '2026-11-25',
      'end_date': '2026-12-08',
    });

void main() {
  test('infers the goal from what you type', () {
    const cases = {
      'I want to lose 5 kg': 'lose_weight',
      'reduce belly fat before the wedding': 'lose_weight',
      'wajan kam karna hai': 'lose_weight',
      'do 20 push-ups': 'strength',
      'build muscle': 'strength',
      'run 5k without stopping': 'stamina',
      'get abs': 'core',
      'touch my toes': 'flexibility',
      'fix my back pain from desk work': 'posture',
      'feel less stressed': 'calm',
    };
    cases.forEach((t, c) => expect(inferGoal(t), c, reason: t));
    expect(inferGoal('hello'), isNull);
  });

  test('spreads workout days evenly through the week', () {
    expect(weekPattern(3), [0, 2, 5]);
    expect(weekPattern(7), [0, 1, 2, 3, 4, 5, 6]);
    expect(workoutDates(goal()), ['2026-11-25', '2026-11-27', '2026-11-30', '2026-12-02', '2026-12-04', '2026-12-07']);
  });

  test('only suggests exercises for the goal and level', () {
    for (final s in buildPlan(goal())) {
      for (final it in [...s.warmup, ...s.main, ...s.cooldown]) {
        expect(it.exercise.levels, contains('beginner'));
        expect(it.exercise.goals, contains('lose_weight'));
      }
    }
    expect(mainPool('lose_weight', 'beginner').map((e) => e.id), isNot(contains('burpee')));
  });

  test('has a warm-up, main part and cool-down on every combination', () {
    for (final c in fitnessCategories) {
      for (final l in fitnessLevels) {
        for (final m in sessionMinutes) {
          final s = sessionFor(goal(category: c.id, level: l.id, minutes: m), '2026-11-25')!;
          expect(s.warmup, isNotEmpty);
          expect(s.main.length, greaterThanOrEqualTo(3));
          expect(s.cooldown, isNotEmpty);
          expect({for (final i in s.main) i.exercise.id}.length, s.main.length);
        }
      }
    }
  });

  test('varies the workout and finds rest days', () {
    final plan = buildPlan(goal(level: 'intermediate'));
    expect(plan[0].main.map((i) => i.exercise.id).toList(), isNot(plan[1].main.map((i) => i.exercise.id).toList()));
    expect(sessionFor(goal(), '2026-11-26'), isNull);
    expect(nextSession(goal(), '2026-11-26')?.date, '2026-11-27');
    expect(nextSession(goal(), '2026-12-08'), isNull);
  });

  test('formats doses and every exercise is complete', () {
    expect(formatDose(const Dose(sets: 3, reps: 12)), '3 × 12');
    expect(formatDose(const Dose(sets: 2, seconds: 30, perSide: true)), '2 × 30 s each side');
    for (final e in allExercises) {
      expect(e.steps.length, 3);
      for (final l in e.levels) {
        expect(e.dose[l]!.reps ?? e.dose[l]!.seconds, greaterThan(0));
      }
      final frames = layoutPoses(e.poses);
      for (final f in frames) {
        for (final q in f.points) {
          expect(q.$2, lessThanOrEqualTo(figureGround + 0.01), reason: e.id);
        }
      }
    }
  });

  test('reads where you work out, home by default', () {
    expect(goal().place, 'home');
    expect(goal(place: 'gym').place, 'gym');
    expect(goal(place: 'park').place, 'home');
  });

  test('gym plans use gym exercises, home plans need no equipment', () {
    for (final c in fitnessCategories) {
      for (final l in fitnessLevels) {
        for (final m in sessionMinutes) {
          final home = sessionFor(goal(category: c.id, level: l.id, minutes: m), '2026-11-25')!;
          expect([...home.warmup, ...home.main, ...home.cooldown].where((i) => i.exercise.place == 'gym'), isEmpty);
          final gym = sessionFor(goal(category: c.id, level: l.id, minutes: m, place: 'gym'), '2026-11-25')!;
          expect(gym.place, 'gym');
          expect(gym.warmup, isNotEmpty, reason: '${c.id} ${l.id} $m');
          expect(gym.main.length, greaterThanOrEqualTo(3), reason: '${c.id} ${l.id} $m');
          expect(gym.cooldown, isNotEmpty);
          expect(gym.rounds, 1);
          expect({for (final i in gym.main) i.exercise.id}.length, gym.main.length);
          for (final i in gym.main) {
            expect(i.exercise.levels, contains(l.id));
          }
          if (c.id == 'strength') expect(gym.main.every((i) => i.exercise.place == 'gym'), isTrue);
        }
      }
    }
    expect(sessionFor(goal(place: 'gym'), '2026-11-25')!.warmup.first.exercise.id, 'gym-treadmill-walk');
  });

  test('the gym library is complete and every move has its kit', () {
    final ids = {for (final e in allExercises) e.id};
    expect(ids.length, allExercises.length);
    expect(gymExercises.length, greaterThanOrEqualTo(20));
    for (final e in gymExercises) {
      expect(e.place, 'gym');
      expect(e.kit, isNotNull, reason: e.id);
      expect(e.prop, isNotNull, reason: e.id);
      expect(fitnessLevels.every((l) => e.dose.containsKey(l.id)), isTrue, reason: e.id);
      expect(bodyGroups, contains(bodyGroup(e)));
    }
    for (final g in ['Chest', 'Back', 'Shoulders', 'Arms', 'Legs and glutes', 'Core']) {
      expect(libraryFor('gym').where((e) => bodyGroup(e) == g), isNotEmpty, reason: g);
    }
    expect(libraryFor('home').every((e) => e.place == 'home'), isTrue);
  });
}
