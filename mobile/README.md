# SelfStacker for Android and iOS (Flutter)

A native rebuild of SelfStacker. It signs in to the **same Supabase project** as
selfstacker.com and reads and writes the **same tables** under the same
row-level security, so accounts and data are shared with the web app. There's no
new backend.

The Android package is `com.selfstacker.app`, the same as the Play Store TWA, so
this can ship later as an update to that listing (with a higher `versionCode`:
`pubspec.yaml` starts at `2.0.0+100`; the TWA is `1`).

## What's in this first version (core)

| Area | What it does | Tables |
| --- | --- | --- |
| Sign in | Email and password (sign up, forgot password), email link, Google | Supabase Auth |
| Today | Greeting, yesterday's focus for today, check-in status, quick log, top 3 tasks, today's habits by time of day, water (+1 glass) and steps, today's and this month's money, budget warnings | all below |
| Check-in | Mood, energy, stress, sleep times and quality, water, steps, wins, gratitude, what to change, note, focus for tomorrow | `daily_entries` |
| Habits | Tick today (tap), skip (long-press), amount goals ("1.5 of 3 L" → partial/done), last 7 days per habit (tap to fix), streaks, new habit (emoji, build/quit, days, time of day, colour, goal), archive | `habits`, `habit_logs` |
| Money | Month view (income, spent, net, savings rate), add money in/out, budgets with an even-pace marker, spending by category, transactions (swipe to delete, soft delete like the web) | `transactions`, `accounts`, `budgets` |
| Quick log | "ran 5k, felt great, spent 200 on lunch": the offline parser is a Dart port of `src/lib/quicklog/parse.ts` with the same test cases; review, untick, save | all of the above, `add_water` |
| More | Light/dark/system theme, link to the web app for everything else, sign out | |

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
  core/                     config, theme (web colours), glass widgets, dates, money format
  data/
    api.dart                everything the app reads and writes (one interface)
    supabase_api.dart       the live backend
    demo_api.dart           sample data in memory
    models.dart             table rows
  features/<area>/          one folder per area: screens, a store, helpers
test/parse_test.dart        quick-log parser tests (mirrors parse.test.ts)
```

To add an area: add its reads and writes to `Api` (both implementations), make
`features/<area>/`, then give it a tab or a tile on More.

## Not in this version (later phases)

Tasks page (inbox, due dates, repeats), Capture, Health (charts, weight), Food
and weight goal, Focus timer and Study mode, Goals, Learn, Watchlist, Travel,
Things, Life (renewals, people), Family, Journal and History, Insights,
Patterns, Coach, Experiments, Trackers, Weekly review and Monthly report,
Share cards and Year Wrapped, Recurring payments, Savings, debt and net worth,
Accounts management, Habit sheet, ideas, templates and challenges, streak
freezes and pauses, Reminders (push via FCM instead of web push), Connected
apps, Pro, privacy PIN, data export and account deletion, the AI parts, and
using the profile's timezone (dates currently follow the phone's clock).

Before replacing the TWA on Play: a signed release build workflow using the same
upload key, app icon and splash, and enough of the list above that nobody loses
a feature they use.
