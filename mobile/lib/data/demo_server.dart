import '../core/dates.dart';
import '../features/coach/coach_plan_card.dart';
import '../features/quicklog/parse.dart';
import '../features/voice/voice_text.dart';
import 'api.dart';

/// Sample answers for the server's helpers, so the demo build can show every
/// screen (Wrapped, share cards, the AI helpers) without a backend.
Future<Map<String, dynamic>> demoServer(String action, Map<String, dynamic> body) async {
  await Future<void>.delayed(const Duration(milliseconds: 500));
  final today = todayIso();
  switch (action) {
    case 'me':
      return {'ok': true, 'pro': true, 'source': 'demo', 'gating': false, 'ai': true};
    case 'wrapped':
      return _wrapped(int.parse(today.substring(0, 4)), today);
    case 'share':
      return _share(today, body['month'] as String?);
    case 'parse' || 'voice':
      final text = '${body['text'] ?? ''}';
      final read = parseLog(action == 'voice' ? spokenForReader(text) : text, habits: [for (final h in (body['habits'] as List? ?? const [])) HabitRef('${h['id']}', '${h['name']}', '${h['kind']}')]);
      final parsed = action == 'voice' ? markTomorrow(read) : read;
      return {
        'ok': true,
        'parsed': {
          'items': [
            for (final i in parsed.items) _itemJson(i),
            for (final u in parsed.unknown) {'kind': 'note', 'text': u, 'source': u},
          ],
          'unknown': <String>[],
        },
      };
    case 'coach':
      final plan = {
        'summary': 'A steady week: you checked in most days and kept your top habits going. Sleep slipped midweek, and that is the one thing pulling your score down.',
        'focus': 'Be in bed by 11 on work nights.',
        'plan': [
          {'when': 'Mon to Thu', 'area': 'Sleep', 'action': 'Phone on the charger outside the bedroom by 10:30 pm.', 'why': 'Your mood is a point higher after nights with 7+ hours.'},
          {'when': 'Tue and Thu', 'area': 'Focus', 'action': 'Book one 90-minute deep work block before lunch.', 'why': 'Your best focus days start before noon.'},
          {'when': 'Weekend', 'area': 'Body', 'action': 'One longer walk or run, 40 minutes or more.', 'why': 'Weeks with a weekend workout have your highest energy.'},
        ],
        'insights': [
          {'title': 'Spending follows short nights', 'body': 'On days after less than 6 hours of sleep you spent about 40% more, mostly on food delivery.'},
          {'title': 'Reading is sticking', 'body': 'You read on 6 of the last 7 days, your longest run this year.'},
        ],
      };
      final at = DateTime.now().toUtc().toIso8601String();
      final week = planWeek(today);
      await Rows.instance.delete('coach_plans', {'week_start': week});
      await Rows.instance.insert('coach_plans', {'week_start': week, 'plan': plan, 'created_at': at});
      return {'ok': true, 'plan': plan, 'at': at};
    case 'chat':
      final msgs = body['messages'] as List? ?? const [];
      final q = msgs.isEmpty ? '' : '${(msgs.last as Map)['text']}'.toLowerCase();
      if (q.contains('sleep')) {
        return {
          'ok': true,
          'reply': 'Your sleep has averaged 6.4 hours over the last two weeks, down from 7.1 the two weeks before. The short nights are mostly Tuesday and Wednesday, and they line up with late focus sessions after 10 pm. On the mornings after, your mood check-in is about a point lower.',
          'suggestions': ['How do I wind down faster?', 'Does caffeine affect my sleep?', 'Set a bedtime goal for me'],
        };
      }
      if (q.contains('spend') || q.contains('money')) {
        return {
          'ok': true,
          'reply': 'You spent about 18% more this month than last, and most of the jump is food delivery on weeknights. Those orders cluster on days after a short night, so sleep and spending are moving together.',
          'suggestions': ['Where else can I cut back?', 'How am I doing on my budget?', 'Show my biggest expenses'],
        };
      }
      return {
        'ok': true,
        'reply': 'This week, put sleep first. It is your weakest area at 58, and your mood and focus both dip after short nights. Your habits are strong at 82, so keep the morning routine as it is and add a 10:30 pm phone cut-off on work nights.',
        'suggestions': ['Why is my sleep off lately?', 'Which habit helps my mood most?', 'Make me a plan for tomorrow'],
      };
    case 'coach-adjust':
      final tasks = [for (final t in (body['tasks'] as List? ?? const [])) if (t is Map && t['repeats'] != true) t]
        ..sort((a, b) => (a['priority'] as num).compareTo(b['priority'] as num));
      final habits = [for (final h in (body['habits'] as List? ?? const [])) if (h is Map) h]..sort((a, b) => (a['streak'] as num).compareTo(b['streak'] as num));
      return {
        'ok': true,
        'adjust': {
          'headline': "A heavy week. Let's go easy ${body['which']}",
          'message': 'Your sleep has been about an hour short and stress has stayed high. I kept the one thing that matters most and moved the rest to later in the week.',
          'moves': [for (final (i, t) in tasks.skip(1).indexed) {'task_id': t['id'], 'days_later': 1 + i ~/ 2, 'why': 'Can wait a day or two'}],
          'rests': [for (final h in habits.take(habits.length > 2 ? habits.length - 2 : 0)) {'habit_id': h['id'], 'why': 'Shortest streak, easy to restart'}],
          'add_task': 'Go to bed by 10:30 tonight',
          'add_why': 'Sleep is what is hurting most',
        },
      };
    case 'review':
      final end = '${body['end']}';
      const text = 'You showed up for most of the week and it shows. Habits held at 80%, with reading and water the most reliable, and you fit in three workouts.\n\nSleep was the weak spot: two short nights midweek, and your mood dipped the day after each. Spending was calm apart from one food delivery splurge.\n\nNext week, protect your sleep on work nights and keep the morning focus blocks. They were your best hours.';
      await Rows.instance.delete('weekly_reviews', {'week_end': end});
      await Rows.instance.insert('weekly_reviews', {'week_end': end, 'body': text});
      return {'ok': true, 'message': 'Written'};
    case 'food':
      final photo = body['image'] != null;
      return {
        'ok': true,
        'estimate': {
          'description': photo ? 'Dal, rice, 2 rotis and salad' : '${body['text']}',
          'items': [
            {'name': 'Dal', 'portion': '1 bowl', 'grams': 200, 'calories': 210, 'protein_g': 12, 'carbs_g': 30, 'fat_g': 5, 'qty': 1},
            {'name': 'Rice', 'portion': '1 cup', 'grams': 160, 'calories': 210, 'protein_g': 4, 'carbs_g': 46, 'fat_g': 0.5, 'qty': 1},
            {'name': 'Roti', 'portion': '2 medium', 'grams': 80, 'calories': 240, 'protein_g': 8, 'carbs_g': 44, 'fat_g': 4, 'qty': 1},
          ],
          'calories': 660,
          'protein_g': 24,
          'carbs_g': 120,
          'fat_g': 9.5,
          'confidence': 'medium',
          'note': 'A typical home thali with a medium bowl of dal.',
        },
      };
    case 'barcode':
      return {
        'ok': true,
        'product': {
          'code': '${body['code']}',
          'name': 'Masala oats',
          'brand': 'Sample Foods',
          'unit': 'g',
          'per100': {'calories': 380, 'protein_g': 11.2, 'carbs_g': 64, 'fat_g': 8.4},
          'serving': {'label': '1 pack, 39 g', 'grams': 39},
        },
      };
    case 'sync-app':
      return {'ok': true, 'message': 'Synced: 1 workout'};
    case 'disconnect-app':
      return {'ok': true, 'message': 'Disconnected'};
    case 'freeze':
    case 'auto-freeze':
      return {'ok': true};
    default:
      return {'ok': false, 'error': 'Not available in the demo'};
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

Map<String, dynamic> _wrapped(int year, String today) {
  final month = int.parse(today.substring(5, 7));
  List<double?> curve(List<double> v) => [for (var i = 0; i < 12; i++) i < month ? v[i] : null];
  final pixels = [
    for (var m = 0; m < 12; m++)
      [
        for (var d = 0; d < DateTime.utc(year, m + 2, 0).day; d++)
          if (m + 1 > month || (m + 1 == month && d + 1 > int.parse(today.substring(8, 10)))) null else ((m * 31 + d) * 37 % 100 < 12 ? 0.0 : ((m * 31 + d) * 53 % 100) / 100),
      ],
  ];
  Map<String, dynamic> habits(bool named) => {
        'id': 'habits',
        'private': false,
        'layout': 'stat',
        'kicker': 'Your habits',
        'title': '1,846 ticks across 6 habits',
        'hero': {'n': 78, 'fmt': 'pct', 'label': 'of your habits done', 'ring': 0.78},
        'list': [
          {'emoji': named ? '💧' : null, 'name': named ? 'Drink water' : 'Habit #1', 'value': '312 days'},
          {'emoji': named ? '📖' : null, 'name': named ? 'Read 20 pages' : 'Habit #2', 'value': '268 days'},
          {'emoji': named ? '🧘' : null, 'name': named ? 'Meditate' : 'Habit #3', 'value': '241 days'},
        ],
      };
  List<Map<String, dynamic>> slides(bool named) => [
        {
          'id': 'intro',
          'private': false,
          'layout': 'intro',
          'kicker': '$year so far',
          'title': 'Wrapped',
          'lines': ['You showed up 287 days this year.', 'Here is what you built, one day at a time.'],
        },
        {
          'id': 'showed-up',
          'private': false,
          'layout': 'stat',
          'kicker': 'You kept showing up',
          'title': 'Longest check-in run: 64 days',
          'hero': {'n': 287, 'fmt': 'int', 'label': 'of 340 days checked in', 'ring': 287 / 340},
          'bars': {'values': curve([24, 22, 27, 26, 29, 25, 28, 30, 26, 27, 23, 20]), 'labels': _months, 'caption': 'Check-ins by month'},
        },
        habits(named),
        {
          'id': 'move',
          'private': false,
          'layout': 'stat',
          'kicker': 'You moved',
          'title': 'Best month: August',
          'hero': {'n': 164, 'fmt': 'int', 'label': 'workouts'},
          'tiles': [
            {'value': '2.4M', 'label': 'steps in total'},
            {'value': '7,980', 'label': 'steps a day'},
          ],
          'bars': {'values': curve([10, 12, 15, 14, 16, 13, 15, 19, 14, 13, 12, 11]), 'labels': _months, 'caption': 'Workouts by month'},
        },
        {
          'id': 'focus',
          'private': false,
          'layout': 'stat',
          'kicker': 'You went deep',
          'title': 'Your best day for focus: Tuesdays',
          'hero': {'n': 21840, 'fmt': 'mins', 'label': 'of deep work'},
          'tiles': [
            {'value': '412', 'label': 'focus sessions'},
            {'value': '186', 'label': 'top tasks done'},
            {'value': '4', 'label': 'goals achieved'},
            {'value': '96h', 'label': 'studied'},
          ],
        },
        {
          'id': 'learn',
          'private': false,
          'layout': 'stat',
          'kicker': 'You kept learning',
          'hero': {'n': 5120, 'fmt': 'int', 'label': 'pages read'},
          'list': [
            {'emoji': '📗', 'name': 'Atomic Habits', 'value': '★ 5'},
            {'emoji': '📘', 'name': 'Deep Work', 'value': '★ 4'},
            {'emoji': '📙', 'name': 'The Psychology of Money', 'value': '★ 5'},
          ],
        },
        {
          'id': 'mood',
          'private': true,
          'layout': 'stat',
          'kicker': 'How you felt',
          'title': 'Your happiest month was May',
          'hero': {'n': 3.8, 'fmt': 'mood', 'label': 'average mood out of 5'},
          'bars': {'values': curve([3.4, 3.5, 3.7, 3.9, 4.2, 3.9, 3.8, 4.0, 3.7, 3.6, 3.7, 3.8]), 'labels': _months, 'caption': 'Mood by month'},
        },
        {
          'id': 'sleep',
          'private': true,
          'layout': 'stat',
          'kicker': 'You rested',
          'hero': {'n': 442, 'fmt': 'sleep', 'label': 'of sleep a night'},
          'lines': ['You slept best on Saturdays.', 'Most nights you were in bed by 11:20 pm.'],
        },
        {
          'id': 'money',
          'private': true,
          'layout': 'stat',
          'kicker': 'Your money',
          'hero': {'n': 31, 'fmt': 'pct', 'label': 'of income saved', 'ring': 0.31},
          'tiles': [
            {'value': 'Food', 'label': 'top spend'},
            {'value': '9 of 11', 'label': 'months in the green'},
          ],
        },
        {'id': 'pixels', 'private': false, 'layout': 'pixels', 'kicker': 'Your year in pixels', 'title': 'Every square is a day', 'pixels': pixels, 'lines': ['Brighter squares are days you kept more habits.']},
        {'id': 'persona', 'private': false, 'layout': 'persona', 'kicker': 'Your $year title', 'title': 'The Steady Builder', 'lines': ['You turned small daily wins into a year that adds up.']},
        {
          'id': 'summary',
          'private': false,
          'layout': 'summary',
          'kicker': 'My $year so far',
          'title': 'The Steady Builder',
          'tiles': [
            {'value': '287', 'label': 'days showed up'},
            {'value': '78%', 'label': 'habits kept'},
            {'value': '164', 'label': 'workouts'},
            {'value': '364h', 'label': 'deep work'},
            {'value': '5,120', 'label': 'pages read'},
            {'value': '64', 'label': 'day best streak'},
          ],
        },
      ];
  return {
    'ok': true,
    'year': year,
    'earliest': year,
    'thisYear': year,
    'partial': true,
    'empty': false,
    'hasHabits': true,
    'slides': slides(false),
    'named': slides(true),
    'name': 'Mayank',
  };
}

Map<String, dynamic> _share(String today, String? month) {
  final cur = today.substring(0, 7);
  final ym = month != null && RegExp(r'^\d{4}-\d{2}$').hasMatch(month) && month.compareTo(cur) <= 0 ? month : cur;
  final partial = ym == cur;
  final start = '$ym-01';
  final next = nextMonthStart(start);
  final days = parseIso(addDays(next, -1)).day;
  final soFar = partial ? int.parse(today.substring(8, 10)) : days;
  final daily = [
    for (var d = 1; d <= days; d++)
      {
        'date': '$ym-${d.toString().padLeft(2, '0')}',
        'habits': d > soFar ? null : ((d * 37) % 100 < 10 ? 0.0 : ((d * 53) % 60 + 40) / 100),
        'checkin': d <= soFar && d % 9 != 0,
        'future': d > soFar,
      },
  ];
  final checkins = daily.where((d) => d['checkin'] == true).length;
  final input = {'days': days, 'daysSoFar': soFar, 'checkins': checkins, 'habitRate': 82, 'topStreak': 19};
  return {
    'ok': true,
    'month': ym,
    'prev': addDays(start, -1).substring(0, 7),
    'next': partial ? null : next.substring(0, 7),
    'period': monthLabel(start),
    'partial': partial,
    'input': input,
    'metrics': [
      {'id': 'habits', 'value': '82%', 'label': 'habits kept', 'private': false},
      {'id': 'streak', 'value': '19', 'label': 'day habit streak', 'private': false},
      {'id': 'checkins', 'value': '$checkins/$soFar', 'label': 'days checked in', 'private': false},
      {'id': 'deep', 'value': '31h 20m', 'label': 'deep work', 'private': false},
      {'id': 'workouts', 'value': '14', 'label': 'workouts', 'private': false},
      {'id': 'steps', 'value': '8,240', 'label': 'steps a day', 'private': false},
      {'id': 'pages', 'value': '412', 'label': 'pages read', 'private': false},
      {'id': 'books', 'value': '2', 'label': 'books finished', 'private': false},
      {'id': 'sleep', 'value': '7h 22m', 'label': 'sleep a night', 'private': true},
      {'id': 'mood', 'value': '3.9/5', 'label': 'average mood', 'private': true},
      {'id': 'savings', 'value': '34%', 'label': 'of income saved', 'private': true},
    ],
    'daily': daily,
    'name': 'Mayank',
  };
}

Map<String, dynamic> _itemJson(LogItem i) => {
  'kind': i.kind,
  'source': i.source,
  ...switch (i.kind) {
    'expense' || 'income' => {'amount': i.amount, 'category': i.category, 'description': i.text ?? ''},
    'water' => {'ml': i.value},
    'steps' => {'steps': i.value},
    'weight' => {'kg': i.value},
    'sleep' => {'bedtime': i.bedtime, 'wake_time': i.wakeTime},
    'mood' || 'energy' || 'stress' => {'value': i.value},
    'habit' => {'habitId': i.habitId, 'name': i.text},
    'task' => {'title': i.text, 'tomorrow': i.tomorrow},
    _ => {'text': i.text},
  },
};
