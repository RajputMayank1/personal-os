// Generated from src/lib/habits/templates.ts (the web app's habit ideas).
// ignore_for_file: lines_longer_than_80_chars

class HabitIdea {
  const HabitIdea(this.name, this.emoji, this.kind, this.days, this.time, this.goalValue, this.goalUnit, this.tip);
  final String name, emoji, kind, time, tip;
  final int days;
  final num? goalValue;
  final String? goalUnit;
}

class IdeaCategory {
  const IdeaCategory(this.title, this.tagline, this.emoji, this.color, this.ideas);
  final String title, tagline, emoji, color;
  final List<HabitIdea> ideas;
}

const ideaCategories = <IdeaCategory>[
  IdeaCategory('Essentials', 'Small acts that make every day better', '💛', 'rose', [
    HabitIdea('Drink 8 glasses of water', '💧', 'build', 127, 'any', 8, 'glasses', 'Keep a bottle on your desk. One glass with each meal is half the job.'),
    HabitIdea('Make my bed', '🛏️', 'build', 127, 'morning', null, null, 'A first win within a minute of waking up.'),
    HabitIdea('Morning sunlight', '🌤️', 'build', 127, 'morning', 10, 'min', 'Daylight soon after waking sets your body clock for better sleep tonight.'),
    HabitIdea('Plan my top 3 for the day', '📝', 'build', 127, 'morning', null, null, 'Pick three things. Anything more is a bonus.'),
    HabitIdea('Brush and floss at night', '🦷', 'build', 127, 'evening', null, null, 'Tie it to something you already do, like switching off the lights.'),
    HabitIdea('Take my vitamins', '💊', 'build', 127, 'morning', null, null, 'Leave them next to your breakfast plate.'),
  ]),
  IdeaCategory('Get active', 'Move a little, every day', '🏃', 'blue', [
    HabitIdea('Walk', '🚶', 'build', 127, 'any', 30, 'min', 'A walk after dinner counts, and helps your blood sugar too.'),
    HabitIdea('8,000 steps', '👟', 'build', 127, 'any', 8000, 'steps', 'Take calls on your feet and use the stairs.'),
    HabitIdea('Stretch', '🤸', 'build', 127, 'morning', 5, 'min', 'Five minutes before your phone. Your back will thank you.'),
    HabitIdea('Work out', '🏋️', 'build', 42, 'evening', 30, 'min', 'Three days a week is plenty to start. Rest days are part of the plan.'),
    HabitIdea('Yoga or surya namaskar', '🧘', 'build', 127, 'morning', 12, 'rounds', 'Start with 3 rounds and add one every few days.'),
    HabitIdea('Push-ups', '💪', 'build', 127, 'any', 20, 'reps', 'Knee push-ups are fine. Do them in sets while the kettle boils.'),
  ]),
  IdeaCategory('Eat and drink well', 'Better fuel, one meal at a time', '🥗', 'green', [
    HabitIdea('Eat a fruit', '🍎', 'build', 127, 'afternoon', null, null, 'Swap the 4 pm biscuit for a fruit.'),
    HabitIdea('Protein with every meal', '🥚', 'build', 127, 'any', null, null, 'Dal, paneer, eggs, curd, chana: one on every plate.'),
    HabitIdea('Eat home-cooked food', '🍲', 'build', 127, 'any', null, null, 'Better for your body and your wallet. Set what a takeaway usually costs to see what you save.'),
    HabitIdea('No added sugar', '🍬', 'quit', 127, 'any', null, null, 'Watch for chai sugar and packaged drinks. Fruit is fine.'),
    HabitIdea('No junk food', '🍔', 'quit', 127, 'any', null, null, 'Keep it out of the house and it\'s out of your mind.'),
    HabitIdea('No eating after 9 pm', '🌙', 'quit', 127, 'evening', null, null, 'Brush your teeth early. It tells your brain the kitchen is closed.'),
  ]),
  IdeaCategory('Ease stress', 'Your mind deserves a break too', '🪷', 'violet', [
    HabitIdea('Meditate', '🧘', 'build', 127, 'morning', 5, 'min', 'Five minutes, eyes closed, counting breaths. Lost count? Start again. That\'s the practice.'),
    HabitIdea('Box breathing', '🌬️', 'build', 127, 'any', 4, 'rounds', 'In 4, hold 4, out 4, hold 4. Use it before a hard conversation.'),
    HabitIdea('Write 3 things I\'m grateful for', '🙏', 'build', 127, 'evening', null, null, 'Be specific: not \'family\', but \'Maa\'s call this morning\'.'),
    HabitIdea('Journal for 5 minutes', '📓', 'build', 127, 'evening', 5, 'min', 'Write how today felt. Your evening check-in counts.'),
    HabitIdea('Time outside', '🌳', 'build', 127, 'any', 15, 'min', 'A park, a terrace, a balcony. Leave your phone inside.'),
    HabitIdea('No doomscrolling', '📱', 'quit', 127, 'any', null, null, 'Move social apps off your home screen. Friction works.'),
  ]),
  IdeaCategory('Sleep better', 'Wake up ready, not tired', '😴', 'sky', [
    HabitIdea('Wake up at the same time', '⏰', 'build', 127, 'morning', null, null, 'The most powerful sleep habit there is, weekends included.'),
    HabitIdea('No screens 30 min before bed', '📵', 'quit', 127, 'evening', null, null, 'Charge your phone outside the bedroom.'),
    HabitIdea('No caffeine after 2 pm', '☕', 'quit', 127, 'afternoon', null, null, 'Caffeine stays in your body for hours after the last cup.'),
    HabitIdea('Lights out by 11 pm', '🌙', 'build', 127, 'evening', null, null, 'Set a \'start winding down\' alarm at 10:30.'),
    HabitIdea('Read before bed', '📖', 'build', 127, 'evening', 10, 'pages', 'A paper book, not a screen, makes you sleepy faster.'),
  ]),
  IdeaCategory('Tidy life', 'A calmer home, a clearer head', '🏠', 'amber', [
    HabitIdea('No dishes left overnight', '🍽️', 'build', 127, 'evening', null, null, 'Washing as you go makes it a 5-minute job.'),
    HabitIdea('10-minute tidy', '🧹', 'build', 127, 'evening', 10, 'min', 'Set a timer. Stop when it rings, even if you\'re not done.'),
    HabitIdea('Lay out tomorrow\'s clothes', '👕', 'build', 127, 'evening', null, null, 'One less decision in the morning.'),
    HabitIdea('Clear my inbox and messages', '📥', 'build', 62, 'afternoon', null, null, 'Twice a day beats all day.'),
    HabitIdea('Weekly reset', '🔄', 'build', 1, 'any', 30, 'min', 'Laundry, groceries, a look at next week\'s calendar.'),
  ]),
  IdeaCategory('Money habits', 'Small daily choices that add up', '💰', 'teal', [
    HabitIdea('Log what I spent today', '🧾', 'build', 127, 'evening', null, null, 'Use Money or just type \'spent 200 on lunch\' in quick log.'),
    HabitIdea('No-spend day', '🛑', 'build', 20, 'any', null, null, 'Two days a week with nothing but essentials. Bills don\'t count.'),
    HabitIdea('No food delivery', '🛵', 'quit', 127, 'any', null, null, 'Set your usual order\'s cost and watch the savings count up.'),
    HabitIdea('Wait 24 hours before buying', '⏳', 'build', 127, 'any', null, null, 'Add it to your cart, close the app, decide tomorrow.'),
    HabitIdea('Put money aside', '🐷', 'build', 127, 'morning', 100, '₹', 'Even ₹100 a day is ₹36,500 a year.'),
  ]),
  IdeaCategory('Quit for good', 'Break free and see what you get back', '🚭', 'orange', [
    HabitIdea('No smoking', '🚭', 'quit', 127, 'any', null, null, 'Note when cravings hit. They pass in 3 to 5 minutes; a glass of water helps.'),
    HabitIdea('No alcohol', '🍺', 'quit', 127, 'evening', null, null, 'Have a go-to alternative ready: soda with lime, kombucha, nimbu pani.'),
    HabitIdea('No tobacco or gutkha', '🚫', 'quit', 127, 'any', null, null, 'Chew saunf or elaichi when the urge comes.'),
    HabitIdea('No energy drinks', '🥤', 'quit', 127, 'any', null, null, 'Cold water and a 5-minute walk wake you up too.'),
    HabitIdea('No phone in bed', '📵', 'quit', 127, 'evening', null, null, 'An alarm clock costs less than lost sleep.'),
  ]),
  IdeaCategory('Learn and grow', 'A little better than yesterday', '📚', 'pink', [
    HabitIdea('Read 10 pages', '📚', 'build', 127, 'evening', 10, 'pages', '10 pages a day is about 12 books a year.'),
    HabitIdea('Deep work block', '🎯', 'build', 62, 'morning', 50, 'min', 'Phone in another room. Start a Focus session to time it.'),
    HabitIdea('Practise a language', '🗣️', 'build', 127, 'any', 15, 'min', 'Same time every day. Speaking out loud counts double.'),
    HabitIdea('Revise yesterday\'s notes', '🔁', 'build', 127, 'morning', 15, 'min', 'Reviewing within a day keeps most of what you learned.'),
    HabitIdea('Call someone I care about', '📞', 'build', 9, 'evening', null, null, 'Parents, grandparents, an old friend. Five minutes is enough.'),
  ]),
];
