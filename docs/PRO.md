# SelfStacker Pro (paid plan)

Pro is sold on the website through **Razorpay** (UPI Autopay, cards, net banking). The current Play app (the TWA wrapper) never shows a buy button, but anyone who bought Pro on the website gets it in the app automatically, because Pro belongs to the account. The native Flutter app (`mobile/`) sells Pro through **Google Play Billing** (product `selfstacker_pro`), checked on the server by `/api/play/verify` and kept in sync by `/api/play/notify`. Setup steps are in [FLUTTER_RELEASE.md](FLUTTER_RELEASE.md).

Everything ships **switched off**: until you set `PRO_GATING=on`, every feature stays open to everyone.

## What's in Pro

Set in `src/lib/pro-plan.ts` (prices, trial length, free tracker limit, feature list).

| Free | Pro |
| --- | --- |
| Check-in, money (budgets, recurring, savings, net worth), health, habits, food, focus, goals, learn, life, travel, watchlist, things, journal, history, export, backup and restore, privacy PIN lock, charts for 7, 30 and 90 days, 3 AI quick logs a day (typed or spoken), Year Wrapped main cards (intro, showed up, habits, your title, summary), streak freezes (2 a month per habit, 1 for the check-in streak) | Coach (life score, weekly plan, insights, correlations; AI-written plan when AI is set up), unlimited AI (quick log and voice, food photo estimates, AI weekly review), barcode scanner, streak protection (5 freezes a month per habit, 3 for the check-in, missed days frozen automatically), Patterns, Experiments, Monthly report, one-year charts in Insights and Health (weekly averages), every Year Wrapped card with no SelfStacker mark, up to 20 custom trackers (free: 2), starting a Family household (joining is free), connected apps (Strava, Fitbit), every guided challenge |

The limits live in `src/lib/pro-plan.ts` (`FREE_AI_PER_DAY`, `FREE_CHART_DAYS`, `FREE_WRAPPED_CARDS`) and, for the Android app, `mobile/lib/features/pro/pro_gate.dart`. Keep the two in step.

Prices: ₹99/month or ₹799/year, with a one-time 7-day free trial.

## Step 1: Razorpay account (about 15 minutes, approval takes 1 to 3 days)

1. Sign up at [razorpay.com](https://razorpay.com) → **Sign up**. As an individual, pick **Unregistered business / Individual** if you have no company; you'll need PAN, a bank account in your name and your website address.
2. Fill in the business details. For website, use your live address and make sure `/privacy` is reachable. Razorpay also asks for **terms, refund and contact pages**; you can point them to your privacy page and support email at first, but they may ask for separate pages.
3. While you wait for approval, everything below works in **Test mode** (toggle at the top of the dashboard).

## Step 2: Create the two plans

Razorpay dashboard → **Subscriptions → Plans → Create plan**:

| Plan name | Billing frequency | Amount |
| --- | --- | --- |
| SelfStacker Pro Monthly | Every 1 month | ₹99 |
| SelfStacker Pro Yearly | Every 1 year | ₹799 |

Copy each **Plan ID** (`plan_...`). If you change a price later, make a new plan and update the ID and `src/lib/pro-plan.ts`.

If Subscriptions isn't on your account yet, ask Razorpay support to enable it (and **UPI Autopay**).

## Step 3: API keys and webhook

1. **Settings → API Keys → Generate key.** Copy the Key ID (`rzp_test_...` or `rzp_live_...`) and the Key Secret.
2. **Settings → Webhooks → Add new webhook:**
   - URL: `https://selfstacker.com/api/razorpay/webhook`
   - Secret: any long random string (save it; it's `RAZORPAY_WEBHOOK_SECRET`)
   - Events: tick every `subscription.*` event (activated, charged, pending, halted, cancelled, completed, paused, resumed, updated, authenticated)

## Step 4: Vercel environment variables

Vercel → your project → **Settings → Environment Variables**:

| Name | Value |
| --- | --- |
| `RAZORPAY_KEY_ID` | Key ID from step 3 |
| `RAZORPAY_KEY_SECRET` | Key Secret from step 3 |
| `RAZORPAY_WEBHOOK_SECRET` | The webhook secret you chose |
| `RAZORPAY_PLAN_MONTH` | Monthly plan ID |
| `RAZORPAY_PLAN_YEAR` | Yearly plan ID |
| `PRO_EMAILS` | Your own email (and testers', comma-separated). These always have Pro |
| `PRO_GATING` | `on` when you're ready to lock Pro features. Leave unset to keep everything free |

`SUPABASE_SERVICE_ROLE_KEY` must already be set (it is, for account deletion).

Then redeploy. On the Vercel free plan, a deploy only runs for commits by your own GitHub account: edit a line in `README.md` on GitHub and commit it to trigger one.

## Step 5: Apply the database migration

Supabase dashboard → **SQL Editor** → paste and run `supabase/migrations/20261212000000_pro.sql` (or `supabase db push` if you use the CLI). It adds the `subscriptions` table and the free-trial function.

Also run `supabase/migrations/20261224000000_streaks_barcode_pin.sql` (barcode meals, check-in streak freezes, streak protection and the privacy PIN). The PIN lock signs its unlock cookies with `SUPABASE_SERVICE_ROLE_KEY`, or with `PIN_LOCK_SECRET` (any long random string) if you'd rather keep them separate.

## Pro extras: how they work

- **Barcode scanner** (Food → Log a meal → Scan barcode): reads EAN/UPC codes with the phone camera where the browser can (Chrome on Android, so the Play app), or you type the number. Products come from [Open Food Facts](https://world.openfoodfacts.org), which is free and needs no key. Unknown products ask you to type the numbers from the packet.
- **Streak protection**: Pro gets 5 freezes a month per habit and 3 for the daily check-in (free: 2 and 1). With protection on (Settings → Streaks, on by default), opening the app uses a freeze for a missed day by itself, only when that saves a streak and never for a day marked as skipped.
- **Privacy lock** (free, Settings → Privacy lock): a 4 to 8 digit PIN, checked in the database (5 wrong tries in a row means a 5 minute wait, growing to an hour). Until it's entered, every screen redirects to `/unlock` and nothing from the account is rendered, and export is refused. It locks again after the app has been away for the chosen time. Forgot the PIN? Sign out, sign in again, and tap "Turn off PIN" within 10 minutes. The PIN is free for everyone.
- **Backup and restore** (free, Settings → Your data): "Everything (JSON)" is the backup. Restoring it adds back whatever is missing and never overwrites. Profile, settings and family households aren't restored.

## Step 6: Test, then go live

1. With **test** keys, open `/pro` on the website, pick a plan and pay with Razorpay's test UPI ID `success@razorpay` or test card `4111 1111 1111 1111` (any future date, any CVV).
2. You should land back on `/pro` with "You have Pro". Check Razorpay → Webhooks shows the deliveries succeeded.
3. Try **Cancel subscription**: Pro should stay until the paid date.
4. When Razorpay approves your account: switch the dashboard to **Live**, create the same two plans and a live webhook, and replace the five `RAZORPAY_*` values with live ones.
5. Set `PRO_GATING=on` and redeploy.

## Giving someone Pro by hand

Add their email to `PRO_EMAILS`, or in the Supabase SQL editor:

```sql
insert into public.subscriptions (user_id, provider, status, pro_until)
select id, 'manual', 'active', now() + interval '1 year' from auth.users where email = 'friend@example.com'
on conflict (user_id) do update set provider = 'manual', status = 'active', pro_until = excluded.pro_until;
```

## How it works

- `subscriptions` holds one row per user; Pro is on while `pro_until` is in the future. Users can only read their own row; only the server (service role) writes it, from signature-checked Razorpay responses and webhooks.
- Each renewal moves `pro_until` to the end of the new period plus 2 days' grace. Cancelling, a failed renewal or a halted mandate never removes time already paid for.
- The Play app is recognised by its `android-app://` referrer or `?app=play` in the start URL (see `android/twa-manifest.json`), and hides the buy button there.
- The native Flutter app sells Pro with Google Play Billing (15% fee) and stores it as `provider = 'play'` in the same `subscriptions` table. See [FLUTTER_RELEASE.md](FLUTTER_RELEASE.md).
