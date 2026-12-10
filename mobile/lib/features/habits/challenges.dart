// Generated from the web app's src/lib/habits/templates.ts. Keep the two in step.

class ChallengeHabit {
  const ChallengeHabit(this.startDay, this.name, this.emoji, this.kind, this.days, this.time, this.goalValue, this.goalUnit, this.moneyPerDay);
  final int startDay;
  final String name, emoji, kind, time;
  final int? days;
  final num? goalValue, moneyPerDay;
  final String? goalUnit;
}

class ChallengePhase {
  const ChallengePhase(this.title, this.from, this.to, this.tip);
  final String title, tip;
  final int from, to;
}

class HabitChallenge {
  const HabitChallenge({required this.slug, required this.title, required this.tagline, required this.emoji, required this.color, required this.days, required this.pro, required this.outcomes, required this.phases, required this.habits});
  final String slug, title, tagline, emoji, color;
  final int days;
  final bool pro;
  final List<(String, String)> outcomes;
  final List<ChallengePhase> phases;
  final List<ChallengeHabit> habits;
}

const challenges = [
  HabitChallenge(
    slug: 'sleep-reset',
    title: 'Sleep reset',
    tagline: 'A calm bedtime routine in 30 days',
    emoji: '🌙',
    color: 'sky',
    days: 30,
    pro: false,
    outcomes: [('😌', 'Fall asleep faster'), ('⚡', 'More energy'), ('🧠', 'Clearer mornings'), ('🗓️', 'A steady rhythm')],
    phases: [
      ChallengePhase('Find your rhythm', 1, 7, 'Wake at the same time every day, even if you slept badly. Log your sleep in the evening check-in so you can see the change.'),
      ChallengePhase('Build the wind-down', 8, 21, 'Protect the last half hour of the day: no screens, no late caffeine, a few pages of a book instead.'),
      ChallengePhase('Lock it in', 22, 30, 'Set a fixed lights-out time. By now the routine should start to feel automatic.'),
    ],
    habits: [
      ChallengeHabit(1, 'Wake up at the same time', '⏰', 'build', null, 'morning', null, null, null),
      ChallengeHabit(1, 'Morning sunlight', '🌤️', 'build', null, 'morning', 10, 'min', null),
      ChallengeHabit(8, 'No screens 30 min before bed', '📵', 'quit', null, 'evening', null, null, null),
      ChallengeHabit(8, 'No caffeine after 2 pm', '☕', 'quit', null, 'afternoon', null, null, null),
      ChallengeHabit(8, 'Read before bed', '📖', 'build', null, 'evening', 10, 'pages', null),
      ChallengeHabit(22, 'Lights out by 11 pm', '🌙', 'build', null, 'evening', null, null, null),
    ],
  ),
  HabitChallenge(
    slug: 'walk-daily',
    title: 'Walk every day',
    tagline: 'From 15 minutes to 8,000 steps',
    emoji: '🚶',
    color: 'green',
    days: 30,
    pro: false,
    outcomes: [('❤️', 'A stronger heart'), ('😊', 'Better mood'), ('🔥', 'Easy calories'), ('💡', 'Fresh ideas')],
    phases: [
      ChallengePhase('Just get out', 1, 10, 'Any walk counts. After a meal is the easiest time to fit one in.'),
      ChallengePhase('Add steps', 11, 20, 'Aim for 8,000 steps. Walk while on calls and take the stairs.'),
      ChallengePhase('Make it yours', 21, 30, 'Add a stretch in the morning so your body loosens up for the day.'),
    ],
    habits: [
      ChallengeHabit(1, 'Walk', '🚶', 'build', null, 'any', 30, 'min', null),
      ChallengeHabit(11, '8,000 steps', '👟', 'build', null, 'any', 8000, 'steps', null),
      ChallengeHabit(21, 'Stretch', '🤸', 'build', null, 'morning', 5, 'min', null),
    ],
  ),
  HabitChallenge(
    slug: 'morning-energy',
    title: 'Energising mornings',
    tagline: 'Start every day on your own terms',
    emoji: '🌅',
    color: 'amber',
    days: 21,
    pro: false,
    outcomes: [('⚡', 'More energy'), ('🎯', 'Sharper focus'), ('😌', 'Calmer starts')],
    phases: [
      ChallengePhase('First wins', 1, 7, 'Water before chai, then make your bed. Two easy wins before your phone.'),
      ChallengePhase('Move and plan', 8, 14, 'Five minutes of stretching, then write today\'s top 3.'),
      ChallengePhase('Light and calm', 15, 21, 'Step into daylight and sit quietly for five minutes.'),
    ],
    habits: [
      ChallengeHabit(1, 'Drink 8 glasses of water', '💧', 'build', null, 'any', 8, 'glasses', null),
      ChallengeHabit(1, 'Make my bed', '🛏️', 'build', null, 'morning', null, null, null),
      ChallengeHabit(8, 'Stretch', '🤸', 'build', null, 'morning', 5, 'min', null),
      ChallengeHabit(8, 'Plan my top 3 for the day', '📝', 'build', null, 'morning', null, null, null),
      ChallengeHabit(15, 'Morning sunlight', '🌤️', 'build', null, 'morning', 10, 'min', null),
      ChallengeHabit(15, 'Meditate', '🧘', 'build', null, 'morning', 5, 'min', null),
    ],
  ),
  HabitChallenge(
    slug: 'calm-mind',
    title: 'Calm mind',
    tagline: 'Less stress in 21 days',
    emoji: '🪷',
    color: 'violet',
    days: 21,
    pro: true,
    outcomes: [('🌬️', 'Breathe easier'), ('😴', 'Sleep better'), ('🙂', 'Kinder self-talk')],
    phases: [
      ChallengePhase('Notice', 1, 7, 'Box breathing whenever you feel tense, and three good things each night.'),
      ChallengePhase('Practise', 8, 14, 'Add five minutes of meditation each morning.'),
      ChallengePhase('Protect', 15, 21, 'Time outside and a break from the feed.'),
    ],
    habits: [
      ChallengeHabit(1, 'Box breathing', '🌬️', 'build', null, 'any', 4, 'rounds', null),
      ChallengeHabit(1, 'Write 3 things I\'m grateful for', '🙏', 'build', null, 'evening', null, null, null),
      ChallengeHabit(8, 'Meditate', '🧘', 'build', null, 'morning', 5, 'min', null),
      ChallengeHabit(15, 'Time outside', '🌳', 'build', null, 'any', 15, 'min', null),
      ChallengeHabit(15, 'No doomscrolling', '📱', 'quit', null, 'any', null, null, null),
    ],
  ),
  HabitChallenge(
    slug: 'confidence',
    title: 'Confidence booster',
    tagline: 'Small brave steps, every day',
    emoji: '🌟',
    color: 'pink',
    days: 30,
    pro: true,
    outcomes: [('💪', 'Self-belief'), ('🗣️', 'Speak up'), ('🧭', 'Know your wins')],
    phases: [
      ChallengePhase('See your wins', 1, 10, 'Each evening write three things you did well, however small. Your check-in has a wins box.'),
      ChallengePhase('Stand tall', 11, 20, 'Move your body every day. Confidence follows energy.'),
      ChallengePhase('Grow', 21, 30, 'Learn something small each day. Skill builds confidence.'),
    ],
    habits: [
      ChallengeHabit(1, 'Write 3 things I\'m grateful for', '🙏', 'build', null, 'evening', null, null, null),
      ChallengeHabit(11, 'Walk', '🚶', 'build', null, 'any', 30, 'min', null),
      ChallengeHabit(11, 'Push-ups', '💪', 'build', null, 'any', 20, 'reps', null),
      ChallengeHabit(21, 'Read 10 pages', '📚', 'build', null, 'evening', 10, 'pages', null),
    ],
  ),
  HabitChallenge(
    slug: 'money-reset',
    title: 'Money reset',
    tagline: '30 days to know where it all goes',
    emoji: '💰',
    color: 'teal',
    days: 30,
    pro: true,
    outcomes: [('🧾', 'See every rupee'), ('🐷', 'Save more'), ('😌', 'Less money stress')],
    phases: [
      ChallengePhase('Track', 1, 10, 'Log every spend, every day. No judging yet, just notice.'),
      ChallengePhase('Cut', 11, 20, 'Two no-spend days a week, and a 24-hour pause before buying anything you want but don\'t need.'),
      ChallengePhase('Save', 21, 30, 'Move a little into savings each morning. Set up a savings goal in Money to give it a home.'),
    ],
    habits: [
      ChallengeHabit(1, 'Log what I spent today', '🧾', 'build', null, 'evening', null, null, null),
      ChallengeHabit(11, 'No-spend day', '🛑', 'build', 20, 'any', null, null, null),
      ChallengeHabit(11, 'Wait 24 hours before buying', '⏳', 'build', null, 'any', null, null, null),
      ChallengeHabit(21, 'Put money aside', '🐷', 'build', null, 'morning', 100, '₹', null),
    ],
  ),
  HabitChallenge(
    slug: 'exam-sprint',
    title: 'Exam focus sprint',
    tagline: '30 days of steady, calm study',
    emoji: '🎯',
    color: 'blue',
    days: 30,
    pro: true,
    outcomes: [('📚', 'Cover more'), ('🧠', 'Remember more'), ('😴', 'Rested, not burnt out')],
    phases: [
      ChallengePhase('Show up', 1, 10, 'One deep work block a day, phone in another room. Use Study or Focus to time it.'),
      ChallengePhase('Remember', 11, 20, 'Start each day by revising yesterday\'s notes. It locks in what you learned.'),
      ChallengePhase('Recover', 21, 30, 'Sleep is when memory sets. Lights out on time, and a walk to clear your head.'),
    ],
    habits: [
      ChallengeHabit(1, 'Deep work block', '🎯', 'build', 62, 'morning', 50, 'min', null),
      ChallengeHabit(11, 'Revise yesterday\'s notes', '🔁', 'build', null, 'morning', 15, 'min', null),
      ChallengeHabit(21, 'Lights out by 11 pm', '🌙', 'build', null, 'evening', null, null, null),
      ChallengeHabit(21, 'Walk', '🚶', 'build', null, 'any', 30, 'min', null),
    ],
  ),
  HabitChallenge(
    slug: 'digital-detox',
    title: 'Digital detox',
    tagline: 'Take back your time from your phone',
    emoji: '📵',
    color: 'orange',
    days: 21,
    pro: true,
    outcomes: [('⏳', 'Hours back'), ('🎯', 'Better focus'), ('😴', 'Deeper sleep')],
    phases: [
      ChallengePhase('Bedroom first', 1, 7, 'No phone in bed. Charge it outside the room.'),
      ChallengePhase('Less feed', 8, 14, 'No doomscrolling. Move social apps off your home screen.'),
      ChallengePhase('Fill the space', 15, 21, 'Use the time you got back: read, go outside.'),
    ],
    habits: [
      ChallengeHabit(1, 'No phone in bed', '📵', 'quit', null, 'evening', null, null, null),
      ChallengeHabit(8, 'No doomscrolling', '📱', 'quit', null, 'any', null, null, null),
      ChallengeHabit(15, 'Read 10 pages', '📚', 'build', null, 'evening', 10, 'pages', null),
      ChallengeHabit(15, 'Time outside', '🌳', 'build', null, 'any', 15, 'min', null),
    ],
  ),
];
