-- Where a fitness plan is done: at home with no equipment, or at the gym with
-- machines, barbells and dumbbells. The app builds the plan from the matching
-- exercise library; existing goals stay home workouts.

alter table public.fitness_goals
  add column place text not null default 'home' check (place in ('home', 'gym'));
