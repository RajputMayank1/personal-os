
# SelfStacker

A personal tracker that takes about a minute a day: mood, energy, stress, sleep, money in and out, your top 3 tasks and a short reflection. It is built to grow into a full life dashboard (finance, habits, health, goals and more) one phase at a time, and to be multi-user from day one so it can be offered to others later.


Stack:  Next.js 15 (App Router), TypeScript, Tailwind CSS 4, Supabase (Postgres, Auth, row-level security), Recharts.




## What's in the app

| Screen | What it does |
| --- | --- |
| **Today** | Greeting, yesterday's "focus for tomorrow", top 3 tasks, today's and this month's money, the evening check-in |
| **Capture (Ctrl/⌘+K)** | Type anything from any screen and it's filed: "Spend 450 coffee #food" is an expense, "Submit report tomorrow 5pm !high #work" is a task with a due time and priority, "note: ..." is a note, "ran 5k, slept 7h" goes through Quick log, anything else lands in the task inbox. Dates (tomorrow, fri, 12 dec, 15/1, in 3 days), times, repeats (every week), !high/!low, #tags, #project and #category all work. Press c or / to open it, Ctrl+Enter to capture; g then a letter jumps to a page (g i inbox, g h habits, g m money) |
| **Tasks** | Every task in one place: overdue, today, next 7 days, later, and an inbox for brain dumps. Due times, repeats (daily, weekdays, weekly, monthly; the next one appears when you tick one off), priorities and tags. Bills and subscriptions due in the next 3 days become "Pay ..." tasks and tick themselves off once paid. Today shows what's due and a timeline of timed tasks and focus sessions |
| **Modules** | Settings › Modules switches areas off (money, food, study and more). They leave the menus, search and Today; the data stays |
| **Linked modules** | A workout (plan, Quick log, Strava, Fitbit) ticks a habit set to tick from workouts; the same for focus time, pages read, steps and water when they reach the habit's goal. Focus sessions can be logged against a project or task: the time adds to the task, and with an estimate it moves the project's progress bar. Habits and projects can point at a goal, and the goal shows them |
| **Quick add (+)** | Fits the page you're on: water, steps and weight on Health; money in or out on Money; meals and drinks on Food; a top task everywhere else. Tabs switch between them |
| **Quick log** | Type a sentence like "ran 5k, felt great, spent 200 on lunch" on Today or in the + sheet. Each piece is shown for you to check, then filed in the right place (money, water, steps, sleep, mood, workouts, habits, tasks, journal). Works offline with built-in rules; optional AI reads anything the rules miss |
| **Weekly review** | What changed since the week before, what went well and what to try next week, worked out from your own numbers. Optional AI writes a short summary from the totals (never your journal text) |
| **Patterns** | On Insights: plain-language patterns across trackers from the last 90 days, like "Your mood is 0.8 higher on days you walk 8,000+ steps". Compares days with and without each habit, workout, step/sleep/water goal, big-spending days, stressful days and weekends against mood, energy, stress, that night's sleep, steps and spending. Needs 5+ days on each side, corrects for testing many pairs at once (Benjamini-Hochberg), and labels each as a strong pattern, likely pattern or early hint |
| **Coach** | A life score from 0 to 100 for your week, built from six areas (mind, sleep, body, habits, focus, money), each scored against your own goals, with 12 weeks of history and what moved since last week. A plan for the week with the one thing to focus on, steps you can tick off, and insights; worked out from your numbers, or written by the optional AI coach, which reads all your logs together (never your journal). **What moves together**: Spearman correlations across mood, energy, stress, sleep, sleep quality, steps, water, habits, deep work and spending over 90 days, lined up by night for sleep ("You sleep less on nights after you spend more"), corrected for many tests, with a grid of every pair. Pro |
| **Experiments** | Try one change for 7 to 30 days ("No caffeine after noon"), tick each day you kept to it on Today, and see whether the metrics you picked changed compared with the days before you started. Up to 3 at once. Start one from an idea, from scratch, or from a pattern's "Test it" link |
| **Trackers** | Build your own daily tracker from up to 6 fields: number, yes/no, 1 to 5, time (with a stopwatch) or a note. Log on Today or the Trackers page, backfill the last 7 days, see 30-day charts. Yes/no fields and numbers (split at your usual value) are fed into Patterns |
| **Reminders** | Optional notifications on each device: a morning motivation message (and an optional second one), an end-of-day "log your day" reminder (skipped once you've checked in) and a habits reminder listing what's left. Motivation comes from a batch of 9 messages written once a week and handed out one a day; the morning one turns into a well done after a workout, goal or full habits day, or a gentle nudge after a slow one. Web push, set up in Settings. See [docs/REMINDERS.md](docs/REMINDERS.md) |
| **Life** | Renewals and documents (passport, insurance, warranties, car service) with repeat cycles and "Renewed" to roll them forward; people with birthdays (and age), keep-in-touch reminders and gift ideas. What's coming up shows on Today, and a morning notification on the days something crosses a milestone |
| **Food** | Meals with calories, protein, carbs and fat. Snap a photo (or describe the meal) and the optional AI lists each dish on the plate with its portion, tuned for Indian food (katoris, rotis, oil and ghee); change a portion (½× to 3×) or remove a dish and the totals update before you save. Or log by hand from 40+ common Indian foods with search, or type the numbers. Photos are never stored. Also one-tap caffeine and alcohol with a daily caffeine limit and cut-off time, fasting timer (12:12 to 24h), grocery list that moves bought items into the pantry, and a pantry that warns when something runs low or is about to expire. Alcohol and late caffeine are fed into Patterns |
| **Weight goal** | On Food: lose, gain or keep your weight, with a goal weight and a weekly pace. Works out a daily calorie target from your height, age, body and activity (Mifflin-St Jeor, never below a safe floor) and a protein goal, then tracks progress from your weigh-ins (start → goal bar, on track / ahead / behind, the recent kg-a-week trend and when you'll get there) and how the last 7 days of logged food compare with the target. Shown on Food, Health and Today |
| **Focus** | Start a 25, 50 or 90-minute focus session or an open timer, label it, mark it as deep work and link it to a goal. The session ends itself (with a notification if allowed). Deep work today against a daily goal, 7-day chart, where your time went by label, and add time you forgot to track. On Today too. Days that hit the deep-work goal are fed into Patterns. Background sounds while you focus (rain, forest, ocean, fireplace, brown and white noise), made in the browser |
| **Study** | Exam prep from a template (JEE, NEET, UPSC, CAT, GATE CSE, Class 10 and Class 12 boards) or your own list of subjects and chapters. Each chapter goes to do, studied, practised, revised (with a revision count); flag weak chapters and they come up next. Progress rings, days left and the chapters a week needed to finish in time. **Extreme study sessions** lock the whole app to one screen until the time is up: Pomodoro rhythm with guided breathing on breaks, rain/deep/white noise made in the browser, screen kept on, times you left the app counted (with a notification calling you back), an "I got distracted" counter, a place to park stray thoughts, and a 3-second hold to give up. At the end you rate your focus and move the chapter on; focus time (breaks left out) is added to Focus as deep work |
| **Goals** | Goals by area with a date and why it matters, and measurable key results (OKRs) that count up or down ("Weight 80 -> 72 kg"). Progress, whether you're ahead or behind for the date, and focus time put in. Top goals show on Today |
| **Learn** | Books you're reading (type the page you're on and pages read are counted, with days left at your pace), want-to-read and finished books with ratings, pages this year and a reading streak. Courses with lessons done, and skills rated 1 to 10 with practice minutes. Books you're reading show on Today. Reading days are fed into Patterns |
| **Watchlist** | Movies, shows, anime, games and podcasts: want to, in progress (with where you're up to), done with a 1 to 5 star rating, or dropped. Filter by type |
| **Travel** | Trips with dates, a countdown and a budget; a packing list (start it with the essentials); trip expenses that are recorded in Money too, with spent, left and per day; places to see on each trip, and a bucket list of places you want to go. Trips in the next 2 weeks show on Today |
| **Things** | What you own, grouped into collections, with what you paid, what it's worth now and its condition. Tap +1 use each time you use something to see its cost per use fall; mark things as sold or gone |
| **People (extras)** | On Life › People: a log of conversations and time together (which also counts as being in touch), and favors either way, with or without money, to tick off when settled |
| **Monthly report** | One page per month: check-ins, mood, energy and stress; money earned, spent and saved; sleep, steps, workouts and habits; food, caffeine, alcohol and fasts; deep work, tasks and goals achieved; pages, books, courses, practice and what you watched; conversations and trips; and your wins. Compared with the month before, and printable as a PDF. Shown on Today in the first days of a month |
| **Family** | Start a household and share an invite code (or link) with the people you live with. Members share a grocery list and to-dos with due dates and "who does it". Family to-dos that are yours and due show on Today. Nothing else is shared: everyone's own data stays private. Leaving is one tap; the last person out deletes the household |
| **More** | On phones, every area in one grid (the bottom bar fits four) |
| **History** | The last 42 days at a glance; open any day to fill it in or edit it |
| **Money** | Month view: income, spending, net, savings rate, spending by category, transactions, accounts and balances |
| **Health** | Water (one tap per glass), steps, sleep and weight against daily goals, streaks, and 7/30/90-day charts. Also on Today and each day in History |
| **Habits** | Build or quit habits on the days you choose, with an icon, colour, time of day (morning, afternoon, evening or anytime) and an optional daily goal ("30 min", "10 pages"). Tick them off on Today, grouped by time of day, with a buzz and confetti on streak milestones (7, 21, 30, 66, 100 days) and when the day is complete. Streaks and best streaks, 2 streak freezes a month, pause for sickness or travel, and tag why you skipped. Year heatmap, a 16-week heatmap per habit, and a page per habit with a month calendar (tap a past day to fix it), current streak, times done and completion rate. Quit habits can count the money you save each clean day |
| **Habit ideas** | About 50 ready-made habits in 9 groups (essentials, get active, eat well, ease stress, sleep, tidy life, money, quit for good, learn and grow), each set up with sensible days, time and goal and a one-line tip, added in one tap. A short "how habits work here" guide for first-timers |
| **Habit sheet** | All your habits as a spreadsheet: habits down the side, days across the top (a week, or a whole month that scrolls sideways with the names kept in view). Tap a cell to tick it, again to mark it skipped, again to clear it; any past day can be fixed. Each habit's done count, rate and streak on the right, and how many were done each day along the bottom. Sort by name, rate, streak or any of your columns. The same habits as a **board** (grouped by today's status, time of day, build or quit, or one of your choice columns, with "Move to" on each card) and a **calendar** (each day filled by how much got done, a dot per habit; tap a day to tick its habits) |
| **Habit columns** | Up to 8 of your own columns on habits: a choice list (Area, Priority), text (Cue, Reward), a number or a tick box. Edit values right in the table; rename, change the choices or delete from the column's header |
| **Habit templates to share** | Turn some or all of your habits into a template and share it as a link or a code. A friend opens it, unticks anything they don't want, and adds the rest in one tap, with your choice columns. The template lives in the link itself (after the #), so nothing is stored on a server, and ticks, streaks, money and text or number columns are never in it |
| **Challenges** | Guided 21 and 30-day plans (sleep reset, walk every day, energising mornings free; calm mind, confidence, money reset, exam focus sprint and digital detox with Pro) that add a few habits per phase, with a day-by-day grid, today's habits and the phase you're in. Keep or archive the habits at the end |
| **Journal** | Wins, gratitude and what you'd do differently in each check-in, with a searchable journal page and a year heatmap of check-ins in History |
| **Fitness goal** | Type what you want to achieve and by when; get a home workout plan from a built-in library of 25 exercises, each with an animated figure, steps and a tip. Mark workouts done and track progress |
| **Money › Budgets** | Monthly limits for all spending or per category, with an even-pace marker and last month for comparison; a monthly savings target |
| **Money › Recurring** | Rent, EMIs, subscriptions, salary. Each is either added automatically on its date or waits for you to tap Paid or Skip. Missed dates are caught up the next time you open the app |
| **Money › Recurring (subscriptions)** | Star a recurring payment as a subscription to see what all of them cost a month and a year, and when each renews |
| **Money › Savings & debt** | Savings goals with a target and date (and what to put aside each month), add or take out money. Debts and EMIs with interest; record payments; a payoff plan comparing avalanche (least interest) and snowball (quick wins), and how much an extra amount each month saves |
| **Money › Net worth** | Accounts, other things you own (investments, PF, gold, property, vehicle) and debts in one number, with a month-by-month history |
| **Today (money)** | Budgets close to or over their limit, and recurring payments due in the next 7 days |
| **Insights** | 7 or 30 days of mood, energy, stress, sleep and spending; a sleep-vs-mood pattern once there's enough data |
| **Share progress** | A card of your month (check-ins, habits kept, streak, deep work, workouts, steps, reading and more) to post on Instagram or WhatsApp: story, post or square size, four colour styles, shared straight to any app or saved as an image. You pick up to six numbers; mood, sleep and savings are off unless you switch them on, money is only shown as a percentage, and journal text and habit names are never on it. On Insights, Monthly report and More |
| **Year Wrapped** | Your year as a story of up to 13 cards (9:16, for Instagram and WhatsApp stories): days you showed up, habits (completion ring, top 3, best streak, perfect days), workouts and steps, deep work and study, reading and what you watched, mood, sleep, money, big moments, a year-in-pixels grid, a playful title for your year and a summary card. Numbers count up and rings and bars grow as each card opens. Share one card or all of them at once, or save them as images; Mix gives every card its own colours. Mood, sleep and money are left out of "Share all" unless you switch them on, habit names show as Habit #1, #2, #3 unless you switch them on, money is only a percentage or a category, and journal text is never used. Works for the year so far and any past year. On More, Insights and Share progress, and on Today in December and January. Pro |
| **Charts** | Hand-drawn SVG charts with colour gradients, smooth lines with a soft fill, rounded bars that turn green on days you hit a goal, an average and "goal hit" count above each chart, and tap-for-details. Tuned separately for light and dark mode |
| **Connected apps** | Connect Strava and Fitbit (Pro). Workouts come in from both; steps, sleep, weight, heart rate variability and resting heart rate from Fitbit. Synced values fill gaps in your days and never overwrite what you typed (steps take the higher number); a synced workout ticks off your fitness goal for that day. Syncs about once an hour, on opening Health, or with Sync now; the first sync brings in the last 30 days. See [docs/CONNECTIONS.md](docs/CONNECTIONS.md) |
| **Pro** | Optional paid plan (₹99/month or ₹799/year, 7-day free trial) for AI, Patterns, Experiments, the monthly report, Year Wrapped, more trackers, starting a Family household and connected apps. Paid on the website through Razorpay; the Play app unlocks it without a buy button. Off until you turn it on. See [docs/PRO.md](docs/PRO.md) |
| **Settings** | Name, timezone, currency, check-in time, export (JSON/CSV), restore deleted items, delete account |

## Publishing to Google Play

Live at [selfstacker.com](https://selfstacker.com); domain setup is in [docs/DOMAIN.md](docs/DOMAIN.md). See [docs/PLAY_STORE.md](docs/PLAY_STORE.md). Store assets are in `store/`. Crash and error reports: [docs/MONITORING.md](docs/MONITORING.md).

## Run it locally (Windows, macOS or Linux)

You need Node.js 20+ and Docker Desktop (for the local Supabase).

```bash
npm install
npm run db:start          # starts Supabase locally and applies the migrations
cp .env.example .env.local
# paste ANON_KEY and SERVICE_ROLE_KEY from the db:start output into .env.local
npm run dev
```

Open http://localhost:3000 and sign in with an email link or a password. Local emails are caught by Mailpit at http://127.0.0.1:54324.

## Tests

```bash
npm test            # calculation unit tests (dates, sleep, money, insights)
npm run typecheck
npm run lint
DATABASE_URL=postgres://... npm run test:db   # migrations + row-level security tests on a scratch Postgres
```

CI runs all of these on every pull request.

## Project layout

```
src/app/            routes (one folder per screen)
src/components/     shared UI and form helpers
src/features/       each module's server actions and client components
src/lib/calc/       pure calculation functions, unit tested
src/lib/supabase/   Supabase clients (browser, server, middleware, admin)
supabase/migrations SQL schema and row-level security policies
supabase/tests      RLS tests that run against plain Postgres
```

## Rules the code follows

- Every table has a `user_id` and row-level security, so each user only ever sees their own rows.
- Transfers between your own accounts never count as income or spending.
- Money is stored as `numeric` and summed in paise, so totals never drift.
- A day you didn't log is "not logged", never filled in or guessed.
- Deletes are soft and can be undone from Settings for 30 days.
- Nothing is fetched from banks or markets.

## Speed and offline

- The main tabs are prefetched, so switching between them doesn't wait for the server. Any save refreshes them.
- Taps update the screen first and save in the background. If a save fails, the screen goes back and a notice says why, and anything you typed is kept.
- A service worker (`public/sw.js`) keeps a copy of the main screens, so the app opens with no signal and shows a clear offline notice. Signing out removes those copies from the device.
- Charts are plain SVG (`src/features/insights/charts.tsx`), no chart library.

## Optional AI

Everything works without AI. AI adds food photo estimates, reading what Quick log's rules missed, and a short written weekly review. Set **one** of these keys on the server (Vercel → Settings → Environment Variables, then redeploy):

**Free: Google Gemini**

1. Go to https://aistudio.google.com/apikey and sign in with your Google account.
2. Click **Create API key** and copy it.
3. In Vercel add `GEMINI_API_KEY` with that key, then redeploy.

The free tier needs no card and is plenty for one person. On the free tier Google may use what's sent (including food photos) to improve its products; turning on billing in AI Studio stops that. A Gemini app subscription (Google One / Gemini Pro) doesn't change the API key or its limits. The app tries Gemini 2.5 Flash first and moves to the other Flash models when one is out of free quota or overloaded; `GEMINI_MODEL` (optional) puts your choice first. If every model is out of quota, the app says so; the free limits reset daily.

**Paid: Claude**

- `ANTHROPIC_API_KEY`: an API key from console.anthropic.com, billed per use.
- `AI_MODEL` (optional): defaults to `claude-opus-5-5`, about $0.01 per AI read and $0.02 per weekly summary. `claude-haiku-5-5` is about 40x cheaper.
- `FOOD_AI_MODEL` (optional): the model for food photo estimates. Defaults to `claude-haiku-5-5`, a fraction of a cent per photo.

If both keys are set, Claude is used; set `AI_PROVIDER=gemini` to use Gemini instead.

Each user can make at most 40 AI reads, 30 food estimates and 3 weekly summaries a day (`bump_ai_usage` in the database). AI is part of Pro when Pro gating is on (add your own email to `PRO_EMAILS` to always have it).

## Google sign-in

The "Continue with Google" button appears once `NEXT_PUBLIC_GOOGLE_AUTH=1` is set. Setup steps for Google Cloud, Supabase and Vercel are in [docs/GOOGLE_SIGN_IN.md](docs/GOOGLE_SIGN_IN.md).
