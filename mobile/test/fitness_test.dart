import 'package:flutter_test/flutter_test.dart';
import 'package:selfstacker/features/fitness/exercises.dart';
import 'package:selfstacker/features/fitness/figure.dart';
import 'package:selfstacker/features/fitness/plan.dart';

FitnessGoal goal({String category = 'lose_weight', String level = 'beginner', int minutes = 20}) => FitnessGoal.fromRow({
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
    for (final e in exercises) {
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
}
