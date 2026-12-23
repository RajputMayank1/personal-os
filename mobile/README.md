# SelfStacker for Android and iOS (Flutter)

A native rebuild of SelfStacker. It signs in to the **same Supabase project** as
selfstacker.com and reads and writes the **same tables** under the same
row-level security, so accounts and data are shared with the web app. There's no
new backend.

The Android package is `com.selfstacker.app`, the same as the Play Store TWA, so
this can ship later as an update to that listing (with a higher `versionCode`:
`pubspec.yaml` starts at `2.0.0+100`; the TWA is `1`).

## What's in it

| Area | What it does | Tables |
| --- | --- | --- |
| Sign in | Email and password (sign up, forgot password), email link, Google | Supabase Auth |
| Today | Greeting (in script), check-in streak pill, "Your spaces" (every space you switched on, one tap to its page; 12 shown, the rest behind "more"), "Today at a glance" tiles for the spaces you track (spent today, habits done, water, steps, mood), yesterday's focus for today, check-in status, quick log, top 3 tasks, today's habits by time of day, water (+1 glass) and steps, today's and this month's money, budget warnings | all below |
| Dashboard | Every number on one screen: a readiness score (0 to 100 against your own last 60 days, where 50 is a typical day, from sleep, sleep quality, energy, stress and mood, plus heart rate variability and resting heart rate with a Fitbit connected), then sleep, steps, weight, heart readings when there are any, mood, habits, deep work, month's spending and food or water with small charts, a countdown to your next dated goal or exam, and today's plan with the next thing picked out. Readiness comes with its last 14 days and one suggestion from whatever is furthest from your usual. It sits over a drawn mountain valley whose light follows the clock (dawn, day, dusk, night); the mountain button switches to the plain canvas. Tap a tile to open its area, tap a task to tick it. Fits one window on desktop; two columns on a phone. Opens from Today and Insights. Areas you switched off are left out | `daily_entries`, `habit_logs`, `time_entries`, `transactions`, `tasks`, `goals`, `exams`, `meals`, `workout_logs`, `synced_workouts`, `synced_vitals` (read only, plus ticking tasks) |
| Check-in | Mood, energy, stress, sleep times and quality, water, steps, wins, gratitude, what to change, note, focus for tomorrow | `daily_entries` |
| 10-second check-in | One sheet from Today or the +: mood, energy, today's spending (quick amounts and a category) and today's habits; the full check-in is one tap away. Ticking habits here ends with a one-second Daily Cairn stone drop | `daily_entries`, `transactions`, `habit_logs` |
| Daily Cairn | The habit game, calm by design: every habit you finish drops a frosted pebble on that day's stack, in the order you ticked them, tinted by life area (health teal, focus indigo, money violet, mood amber). A "This week" shelf of seven cairns tops Log → Habits with the week's stone count and "stones on 5 of 7 days" (no resets, no red Xs; a rest day is a faint dashed outline). Finishing every scheduled habit gives the top stone a soft halo; past six stones a small spark. Tap a day to list its stones. Stones land with a light tap and lift away when you untick. Built from habit logs (`created_at` gives the order); no new tables | `habit_logs` |
| Habits | Tick today (tap), skip (long-press), amount goals ("1.5 of 3 L" → partial/done), last 7 days per habit (tap to fix), streaks, new habit (emoji, build/quit, days, time of day, colour, goal), archive | `habits`, `habit_logs` |
| Money | Month view (income, spent, net, savings rate), add money in/out, budgets with an even-pace marker, spending by category, transactions (swipe to delete, soft delete like the web) | `transactions`, `accounts`, `budgets` |
| Quick log | "ran 5k, felt great, spent 200 on lunch": the offline parser is a Dart port of `src/lib/quicklog/parse.ts` with the same test cases; review, untick, save | all of the above, `add_water` |
| Talk about your day | The mic on Quick log, or + → Talk about your day: the phone's own speech recognizer writes down what you say (no audio is kept or sent), then the AI (Pro) or the app's own reader turns it into mood, energy and stress, spending, tasks ("tomorrow I need to…" goes to tomorrow), habits, wins and notes; review, untick, save | as Quick log; server action `voice` |
| Tasks | Overdue, today, next 7 days, later and inbox; quick add to the inbox; new task with date, time, repeat (the database makes the next one when you tick it), priority and top 3; swipe to delete | `tasks` |
| Health | Water, steps, sleep and weight against your goals, quick water buttons, log steps and weight, 7/30/90-day charts, edit goals | `daily_entries`, `user_settings` |
| Focus | 25/50/90-minute sessions or an open timer, deep work toggle, today's deep work against your goal, 7-day chart, this week's sessions. One timer at a time, shared with the web app | `time_entries`, `user_settings` |
| History | Six-week mood calendar and a day list; open any day to fill in or edit its check-in | `daily_entries` |
| Coming up (Today) | Renewals near their reminder window, birthdays in the next two weeks, bills to confirm, the next trip and goals near their date | from the areas below |
| Bills & subscriptions | Fixed in and out per month, monthly savings target, due-soon bills with Paid/Skip, subscription totals, add and edit recurring rules | `recurring_rules`, `profiles`, `confirm_recurring`, `skip_recurring`, `generate_due_recurring_now` |
| Savings & net worth | Net worth, account balances (add, edit, archive), savings goals with put aside/take out and per-month pace, debts by rate with payments and monthly interest, assets | `accounts`, `savings_goals`, `debts`, `assets` |
| Goals | Goals with area, why and date, key results counting up or down, on-track pace, achieved/dropped | `goals`, `key_results` |
| Projects | Projects with colour, status, dates and progress; steps as a checklist | `projects`, `tasks` |
| Journal | Every written check-in, search with highlights, filter by section, tap to edit | `daily_entries` |
| Insights | 7/30/90 days against the period before, "what goes with a better day" patterns, charts | `daily_entries`, `habit_logs`, `transactions` |
| Across your life | Links between areas worked out on the phone, e.g. "you spend 40% more on days after under 6h of sleep" or "your mood is lower after 3+ days without a workout"; the surest one shows on Today. Top link free, the rest with Pro | `daily_entries`, `transactions`, `habit_logs`, `workout_logs`, `synced_workouts` |
| Food | Calorie ring and macros, meals by type with 41 common foods, caffeine and alcohol against your limit, fasting timer, groceries that move into the pantry, pantry low-stock and expiry | `meals`, `drinks`, `fasts`, `grocery_items`, `pantry_items` |
| Life admin | Renewals that roll forward, people with birthdays and catch-up cadence, interactions and favors | `life_items`, `people`, `interactions`, `favors` |
| Notes | Pinned-first grid, colours, search, checklist notes, archive | `notes` |
| Trackers | Your own trackers with number, timer, yes/no, 1–5 and text fields, last 7 days, 30-day chart | `trackers`, `tracker_entries` |
| Learn | Books with page progress, reading streak and pace; courses; skills with levels and practice | `books`, `reading_logs`, `courses`, `skills`, `skill_practice` |
| Watchlist | Want to / in progress / done / dropped, by kind, ratings | `media_items` |
| Travel | Trips with countdown, budget against trip spending, packing list, places; bucket list | `trips`, `packing_items`, `places`, `transactions` |
| Things | What you own by collection, uses and cost per use, sold or gone | `possessions` |
| Motivation vault | Photos of loved ones, their voice notes, dream goal photos (with a savings-goal progress meter), a "why I started" video and promises, shown as a vision board. When you stop logging, Today and an evening notification escalate: day 1 a dream, day 2 a loved one, days 3–4 their voice, day 5 on your video. Low-mood days stay gentle, coming back gets a welcome, names stay off the lock screen unless allowed, and nudges can be paused | on the phone only |
| Selfie journal | A morning and a night selfie tagged with mood and energy, streak, Day 1 vs today with a wipe slider, a timelapse flip book (30/90 days or all), morning and night reminders | on the phone only |
| Letters to future you | Write a letter and seal it for 30 days to a year; it can't be read until then, and a notification and a Today card say when it opens | on the phone only |
| Gratitude jar | One good thing a day plus your check-ins' "grateful for", shake for a random older memory; shown on Today on low-mood days | on the phone, and `daily_entries` |
| Wind down | Tomorrow's top 3, one good thing, the night selfie, then a calm sound and 5 minutes of slow breathing; a nightly reminder | `tasks`, on the phone |
| Settings | Name, currency and time zone; theme saved to your account; daily goals; switch areas off (same list as the web); export, privacy and delete account links; sign out | `profiles`, `user_settings` |
| Study | Exams with subjects and chapters (one line per subject), tap a chapter through to do → studied → practised → revised, weak chapters, pace to exam day, timed study sessions | `exams`, `exam_subjects`, `exam_chapters`, `study_sessions`, `create_exam` |
| Family | Start or join a household with a code, shared groceries and to-dos, who added and who ticked, assign and date to-dos, leave | `households`, `household_members`, `household_items`, `create_household`, `join_household`, `leave_household` |
| Review | Week, month or year against the one before: one-line summary, mood, habits, sleep, steps, deep work, spending, best and toughest day, wins, habit rates, where the money went, your own notes on the week | `daily_entries`, `habit_logs`, `transactions`, `time_entries`, `weekly_reviews` |
| Coach | Life score (port of `life-score.ts`) across mind, sleep, body, habits, focus and money, five-week trend, a tip for the weakest areas | the above, `budgets`, `user_settings` |
| Coach that acts | After a rough week (two of: low mood, high stress, low energy, short sleep, habits falling away; or very low mood), offers to lighten today (mornings) or tomorrow: keep the most important task, move the rest out two a day, rest all but your two steadiest habits (a pause keeps streaks), add one recovery step. With Pro and AI the coach picks the changes (server action `coach-adjust`, its own daily cap). Tick what you want, apply, undo the same day. On Today and on Coach | `tasks`, `habit_logs`, `daily_entries` |
| Habit ideas | The web app's 49 ready-made habits in 9 groups; tap to add, set up as they suggest | `habits` |
| Streak freezes | Long-press any day of a habit: done, skip, use a freeze (2 a month, the database enforces it) or clear | `habit_logs` |
| Reminders | Evening check-in, morning habits, bills on the day they're due, tasks at their due time; scheduled on the phone, so they work offline (Settings → Reminders) | `recurring_rules`, `tasks` |
| Tabs | Four tabs: Today, Log (habits, money and tasks), Insights (with Coach, Review, Wrapped, Share, Experiments and History on top) and Me (your spaces, home-screen widgets, settings). Today's + opens "Log something" | |
| First run | "Make it yours": nine spaces to pick from (habits, money, mood & journal, fitness & health, study & focus, goals & projects, notes & trackers, home & people, travel & fun). A live "Your home page" panel counts the cards and spaces each pick adds, so more picks visibly mean a fuller home. Saved as `hidden_modules` like the web's own area switches. Asked once per account on each phone, and only while every area is still on. Today → Your spaces → Edit, or Me → Add more spaces, switches the rest on | `user_settings` |
| Home-screen widgets (Android) | Life score & level (score, level, XP bar, today's goals), Habits (tap one to tick it), Top 3 (tap one to tick it), Streak, Water (+1 glass), Spending (today, budget left, + Add expense), Mood (tap a face to check in) and a handwritten Daily quote. The app writes a snapshot when data changes and when you leave the app; the widgets say "tap to refresh" on a new day. Me → On your home screen adds them | `lib/core/home_widgets.dart`, `android/.../widgets/Widgets.kt` |
| Rewards | XP for checking in (+20), each habit (+10), each top-3 task (+10) and finishing all of the day's goals (+50); levels (Seedling → Legend); six weekly badges. Kept on the phone per account; every award has a key so nothing counts twice. Life score, level and today's goals sit on Today, under the check-in | `lib/features/rewards/` (SharedPreferences) |
| Lantern Lift | The reward game: unlocks when today's goals are done (check in, habits due, top 3). 30 seconds of lighting lanterns; each one becomes a star and the night's sky joins up at the end. First game of the day earns up to 40 XP | `lib/features/rewards/lantern_game.dart` |
| Your day | After the check-in: XP earned with confetti, level, streak, mood, life score, goals, badges, tomorrow's focus, Lantern Lift and a one-tap "Share my day" card | `lib/features/rewards/day_summary_screen.dart` |

## Look

Follows the SelfStacker Flutter UI spec: a cool canvas with indigo, violet and
teal aurora glows, frosted glass cards with soft shadows, a frosted navigation
bar, and three type voices. Roboto (the system face) for everything you read and
tap, with tabular figures for amounts and counts; Dancing Script, a calligraphy
face, for one or two warm moments a screen (the greeting, the first-run
welcome, the sign-in wordmark); Fraunces, an editorial serif, for reflective
lines such as the "Across your life" insight. Both accent fonts are bundled in
`assets/fonts` under the SIL Open Font License (shown on the licences page),
so nothing is downloaded at run time. Tokens and type styles live in
`lib/core/theme.dart` (`Palette`, `AppType`); shared cards (GlassCard,
HeroGlassCard, BentoMiniCard, EmojiIconBox, StreakPill, SectionKicker) in
`lib/core/glass.dart`.

## Run it

```bash
cd mobile
flutter pub get
# Sample data, no backend (good for UI work):
flutter run --dart-define=DEMO=true
# Real data: the same values as NEXT_PUBLIC_SUPABASE_URL / NEXT_PUBLIC_SUPABASE_ANON_KEY
flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...
```

`--dart-define=GOOGLE_AUTH=false` hides the Google button.

### One-time Supabase setting for Google and email links

Add `com.selfstacker.app://login-callback` under Supabase → Authentication →
URL Configuration → Redirect URLs. Google sign-in opens the browser and comes
back to the app through that link (Android intent filter and iOS URL scheme are
set up). Password sign-in needs nothing extra. Password reset links open the
website, as they do today.

## Layout

```
lib/
  main.dart                 starts Supabase (or demo data), auth gate, theme
  core/                     config, theme (web colours), glass widgets, form sheets, prefs, dates, money format
  data/
    api.dart                Api (core areas) and Rows (generic table access for the rest)
    supabase_rows.dart      Rows for the live backend (always scoped to the signed-in user)
    demo_rows.dart          Rows with sample data in memory
    supabase_api.dart       the live backend
    demo_api.dart           sample data in memory
    models.dart             table rows
  features/<area>/          one folder per area: screens, a store, helpers
test/                       quick-log parser, tasks, habits, review, study and coach tests
```

To add an area: read and write its tables through `Rows`, make `features/<area>/`,
seed some demo rows in `demo_rows.dart`, then add a tile to the More hub (and to
`modules` in `core/prefs.dart` if it can be switched off).

## Not in this version yet

Experiments, share cards and the animated Wrapped story, habit challenges and
templates you share, task tags, Capture, connected health apps, Pro and
payments, privacy PIN, the AI parts (AI quick log, AI review and AI coach plan;
the app's own versions work offline), server-sent push (FCM), and the
profile's time zone for dates (dates follow the phone's clock). Export and
account deletion open the website.

Before replacing the TWA on Play: a signed release build workflow using the same
upload key. The app icon and splash come from the web app's icons.
