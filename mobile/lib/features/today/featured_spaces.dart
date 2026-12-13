import 'package:flutter/material.dart';

import '../../core/dates.dart';
import '../../core/prefs.dart';
import '../../core/theme.dart';
import '../../data/api.dart';
import '../fitness/fitness_screen.dart';
import '../fitness/plan.dart';
import '../study/study_screen.dart';

/// Fitness and Exam prep, lifted out of the spaces grid: two bright cards with
/// what's next in each, on Today and at the top of Me.
class FeaturedSpaces extends StatefulWidget {
  const FeaturedSpaces({super.key, this.kicker = 'Train and study'});
  final String kicker;

  @override
  State<FeaturedSpaces> createState() => _FeaturedSpacesState();
}

class _FeaturedSpacesState extends State<FeaturedSpaces> {
  ({FitnessGoal goal, Set<String> done})? _fit;
  ({String name, int? days, double progress})? _exam;
  bool _loaded = false;

  static const fitnessColors = [Color(0xFFF76707), Color(0xFFF59F00)];
  static const examColors = [Color(0xFF7048E8), Color(0xFF3B5BDB)];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final today = todayIso();
    final r = await Future.wait<Object?>([
      Prefs.shows('health') ? loadFitness().catchError((_) => null) : Future.value(null),
      Prefs.shows('study')
          ? () async {
              final exams = await Rows.instance.list('exams', eq: {'archived': false}, order: 'exam_date');
              final next = exams.where((e) => e['exam_date'] == null || '${e['exam_date']}'.compareTo(today) >= 0).firstOrNull;
              if (next == null) return null;
              final chapters = await Rows.instance.list('exam_chapters', eq: {'exam_id': next['id']});
              final date = next['exam_date'] as String?;
              return (name: '${next['name']}', days: date == null ? null : parseIso(date).difference(parseIso(today)).inDays, progress: studyProgress(chapters));
            }()
              .catchError((_) => null)
          : Future.value(null),
    ]);
    if (!mounted) return;
    setState(() {
      _fit = r[0] as ({FitnessGoal goal, Set<String> done})?;
      _exam = r[1] as ({String name, int? days, double progress})?;
      _loaded = true;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final fitness = Prefs.shows('health');
    final study = Prefs.shows('study');
    if (!fitness && !study) return const SizedBox.shrink();
    final cards = [
      if (fitness) _fitnessCard(),
      if (study) _examCard(),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
        child: Row(children: [
          Text('★ ', style: TextStyle(color: context.pal.warn, fontSize: 12)),
          Text(widget.kicker.toUpperCase(), style: AppType.kicker(context.pal.faint)),
        ]),
      ),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: c)],
        ]),
      ),
    ]);
  }

  Widget _fitnessCard() {
    final f = _fit;
    final today = todayIso();
    String line, pill, emoji = '🏋️';
    if (!_loaded) {
      line = ' ';
      pill = 'Fitness';
    } else if (f == null) {
      line = 'Pick home or gym and get a plan';
      pill = 'Start';
    } else {
      final place = workoutPlaces.firstWhere((x) => x.id == f.goal.place);
      emoji = place.emoji;
      pill = place.short;
      final s = sessionFor(f.goal, today);
      if (today.compareTo(f.goal.endDate) > 0) {
        line = 'Plan finished. Set a new goal';
      } else if (s == null) {
        final n = nextSession(f.goal, today);
        line = 'Rest day${n == null ? '' : ' · next ${n.date == addDays(today, 1) ? 'tomorrow' : shortDate(n.date)}'}';
      } else if (f.done.contains(today)) {
        line = "Today's workout done ✓";
      } else {
        line = '${s.main.length} exercises · ${f.goal.minutes} min today';
      }
    }
    return _Featured(
      colors: fitnessColors,
      emoji: emoji,
      title: 'Fitness',
      line: line,
      pill: pill,
      onTap: () => _open(const FitnessScreen()),
    );
  }

  Widget _examCard() {
    final e = _exam;
    final String line, pill;
    double? progress;
    if (!_loaded) {
      line = ' ';
      pill = 'Exams';
    } else if (e == null) {
      line = 'Add your exam and track every chapter';
      pill = 'Start';
    } else {
      progress = e.progress;
      line = e.name;
      pill = e.days == null ? '${(e.progress * 100).round()}%' : e.days == 0 ? 'Today' : '${e.days} days';
    }
    return _Featured(
      colors: examColors,
      emoji: '🎓',
      title: 'Exam prep',
      line: line,
      pill: pill,
      progress: progress,
      onTap: () => _open(const StudyScreen()),
    );
  }
}

class _Featured extends StatelessWidget {
  const _Featured({required this.colors, required this.emoji, required this.title, required this.line, required this.pill, required this.onTap, this.progress});
  final List<Color> colors;
  final String emoji, title, line, pill;
  final double? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(22);
    return Semantics(
      button: true,
      label: '$title: $line',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: colors.first.withValues(alpha: 0.32), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: Stack(children: [
              // A big faint emoji in the corner, like a watermark.
              Positioned(right: -6, bottom: -10, child: Opacity(opacity: 0.13, child: Text(emoji, style: const TextStyle(fontSize: 58)))),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.22), borderRadius: BorderRadius.circular(12)),
                      child: Text(emoji, style: const TextStyle(fontSize: 19)),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.24), borderRadius: BorderRadius.circular(20)),
                      child: Text(pill, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700, fontFeatures: AppType.tabular)),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Text(title, style: AppType.serif(size: 19, color: Colors.white, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(line, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 12.5, height: 1.3)),
                  if (progress != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: progress!.clamp(0, 1).toDouble(), minHeight: 5, backgroundColor: Colors.white24, color: Colors.white),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
