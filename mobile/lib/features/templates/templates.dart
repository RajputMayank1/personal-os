/// Starter kits: a few habits and, for bigger goals, a project with its first
/// steps, set up in one tap from the Templates gallery.
class TemplateHabit {
  const TemplateHabit(this.name, this.emoji, {this.kind = 'build', this.time = 'any', this.goalValue, this.goalUnit});
  final String name, emoji, kind, time;
  final num? goalValue;
  final String? goalUnit;
}

class TemplateProject {
  const TemplateProject(this.name, this.emoji, this.description, this.steps);
  final String name, emoji, description;
  final List<String> steps;
}

class StarterTemplate {
  const StarterTemplate({required this.id, required this.title, required this.emoji, required this.color, required this.blurb, required this.group, this.habits = const [], this.project});
  final String id, title, emoji, color, blurb, group;
  final List<TemplateHabit> habits;
  final TemplateProject? project;

  /// "3 habits · 1 project with 5 steps"
  String get contents {
    final parts = <String>[
      if (habits.isNotEmpty) '${habits.length} ${habits.length == 1 ? 'habit' : 'habits'}',
      if (project != null) '1 project with ${project!.steps.length} steps',
    ];
    return parts.join(' · ');
  }
}

const templateGroups = ['All', 'Routines', 'Health', 'Study and work', 'Money', 'Life'];

const starterTemplates = <StarterTemplate>[
  StarterTemplate(
    id: 'morning',
    title: 'Calm mornings',
    emoji: '🌅',
    color: 'orange',
    group: 'Routines',
    blurb: 'Wake at the same time, get daylight and plan the day before your phone.',
    habits: [
      TemplateHabit('Wake up at the same time', '⏰', time: 'morning'),
      TemplateHabit('Morning sunlight', '🌤️', time: 'morning', goalValue: 10, goalUnit: 'min'),
      TemplateHabit('Plan my top 3 for the day', '📝', time: 'morning'),
    ],
  ),
  StarterTemplate(
    id: 'sleep',
    title: 'Sleep reset',
    emoji: '🌙',
    color: 'purple',
    group: 'Health',
    blurb: 'A wind-down that makes falling asleep easier within a week or two.',
    habits: [
      TemplateHabit('No screens 30 min before bed', '📵', kind: 'quit', time: 'evening'),
      TemplateHabit('No caffeine after 2 pm', '☕', kind: 'quit', time: 'afternoon'),
      TemplateHabit('Lights out by 11', '🛏️', time: 'evening'),
    ],
  ),
  StarterTemplate(
    id: 'fit30',
    title: 'Fit in 30 days',
    emoji: '💪',
    color: 'green',
    group: 'Health',
    blurb: 'Walk daily, train three times a week and eat a little better.',
    habits: [
      TemplateHabit('8,000 steps', '👟', goalValue: 8000, goalUnit: 'steps'),
      TemplateHabit('Protein with every meal', '🥚'),
      TemplateHabit('Drink 8 glasses of water', '💧', goalValue: 8, goalUnit: 'glasses'),
    ],
    project: TemplateProject('Fit in 30 days', '💪', 'Three workouts a week for a month, and feel the difference.', [
      'Pick three workout days',
      'Weigh in and note a starting photo',
      'First home workout',
      'Plan meals for the week',
      'Check progress at day 15',
    ]),
  ),
  StarterTemplate(
    id: 'exam',
    title: 'Exam month',
    emoji: '🎓',
    color: 'blue',
    group: 'Study and work',
    blurb: 'Steady daily study, revision blocks and enough sleep to remember it.',
    habits: [
      TemplateHabit('Study', '📚', goalValue: 3, goalUnit: 'hours'),
      TemplateHabit('Revise yesterday\'s notes', '🔁', time: 'morning', goalValue: 20, goalUnit: 'min'),
      TemplateHabit('Phone in another room while studying', '📵', kind: 'quit'),
    ],
    project: TemplateProject('Exam prep', '🎓', 'Every chapter covered once and revised twice before the exam.', [
      'List every chapter',
      'Make a week-by-week plan',
      'Collect past papers',
      'First full mock test',
      'Second round of revision',
    ]),
  ),
  StarterTemplate(
    id: 'deepwork',
    title: 'Deep work weeks',
    emoji: '🧠',
    color: 'teal',
    group: 'Study and work',
    blurb: 'Protect two focused hours a day and end each day with a clean slate.',
    habits: [
      TemplateHabit('Deep work block', '🎯', time: 'morning', goalValue: 90, goalUnit: 'min'),
      TemplateHabit('Inbox zero by 6 pm', '📥', time: 'evening'),
      TemplateHabit('Shut down and plan tomorrow', '🌇', time: 'evening'),
    ],
  ),
  StarterTemplate(
    id: 'money',
    title: 'Money reset',
    emoji: '💰',
    color: 'yellow',
    group: 'Money',
    blurb: 'Know where it goes, cut what you don\'t use and save first.',
    habits: [
      TemplateHabit('Log every spend', '🧾', time: 'evening'),
      TemplateHabit('No-spend day', '🚫', kind: 'quit'),
    ],
    project: TemplateProject('Money reset', '💰', 'A budget you stick to and savings that grow every month.', [
      'Add every account and its balance',
      'Cancel subscriptions you don\'t use',
      'Set a budget for food and shopping',
      'Set up an automatic monthly saving',
      'Review the month on the 1st',
    ]),
  ),
  StarterTemplate(
    id: 'move',
    title: 'Moving home',
    emoji: '🏠',
    color: 'pink',
    group: 'Life',
    blurb: 'Every step from the first box to the new address on your bank account.',
    project: TemplateProject('Move to the new home', '🏠', 'Moved in, unpacked and every address updated.', [
      'Book the movers',
      'Give notice to the landlord',
      'Pack one room a day',
      'Transfer electricity and internet',
      'Update address at the bank and on IDs',
      'Unpack the kitchen first',
    ]),
  ),
  StarterTemplate(
    id: 'reader',
    title: 'Read more',
    emoji: '📖',
    color: 'red',
    group: 'Routines',
    blurb: 'Ten pages a night adds up to a book or two a month.',
    habits: [
      TemplateHabit('Read 10 pages', '📖', time: 'evening', goalValue: 10, goalUnit: 'pages'),
      TemplateHabit('No phone in bed', '📵', kind: 'quit', time: 'evening'),
    ],
  ),
];
