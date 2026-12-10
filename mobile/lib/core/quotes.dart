import 'dates.dart';

/// Short lines for the quote widget, one a day. All public domain.
const quotes = <(String, String)>[
  ('Well begun is half done.', 'Aristotle'),
  ('Well done is better than well said.', 'Benjamin Franklin'),
  ('The journey of a thousand miles begins with one step.', 'Lao Tzu'),
  ('It does not matter how slowly you go, as long as you do not stop.', 'Confucius'),
  ('Begin at once to live.', 'Seneca'),
  ('Luck is what happens when preparation meets opportunity.', 'Seneca'),
  ('You have power over your mind, not outside events.', 'Marcus Aurelius'),
  ('Waste no more time arguing what a good person should be. Be one.', 'Marcus Aurelius'),
  ('Nothing will come of nothing.', 'Shakespeare'),
  ('Little by little, one travels far.', 'Proverb'),
  ('Drop by drop, the pot fills.', 'Proverb'),
  ('Energy and persistence conquer all things.', 'Benjamin Franklin'),
  ('Lost time is never found again.', 'Benjamin Franklin'),
  ('An investment in knowledge pays the best interest.', 'Benjamin Franklin'),
  ('Do what you can, with what you have, where you are.', 'Theodore Roosevelt'),
  ('Believe you can and you\'re halfway there.', 'Theodore Roosevelt'),
  ('What we think, we become.', 'Buddha'),
  ('Simplicity is the ultimate sophistication.', 'Proverb'),
  ('Rest is not idleness.', 'John Lubbock'),
  ('Knowing is not enough; we must apply.', 'Goethe'),
  ('Whatever you can do, or dream you can, begin it.', 'Goethe'),
  ('Go confidently in the direction of your dreams.', 'Thoreau'),
  ('Our life is frittered away by detail. Simplify.', 'Thoreau'),
  ('The secret of getting ahead is getting started.', 'Proverb'),
  ('Act as if what you do makes a difference. It does.', 'William James'),
  ('Habit is the flywheel of society.', 'William James'),
  ('A year from now you will wish you had started today.', 'Proverb'),
  ('Be not afraid of going slowly; be afraid only of standing still.', 'Proverb'),
  ('One today is worth two tomorrows.', 'Benjamin Franklin'),
  ('Small deeds done are better than great deeds planned.', 'Proverb'),
  ('Patience is bitter, but its fruit is sweet.', 'Proverb'),
];

/// Today's line, the same all day.
(String, String) quoteFor(String date) => quotes[parseIso(date).difference(DateTime.utc(2024)).inDays.abs() % quotes.length];
