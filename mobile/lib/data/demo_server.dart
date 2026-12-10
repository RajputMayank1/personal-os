import '../core/dates.dart';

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
    'name': 'Alex',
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
    'name': 'Alex',
  };
}
