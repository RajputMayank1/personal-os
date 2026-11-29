# Personal OS Pro (paid plan)

Pro is sold on the website through **Razorpay** (UPI Autopay, cards, net banking). The Google Play app never shows a buy button (Play only allows Play Billing for in-app subscriptions), but anyone who bought Pro on the website gets it in the app automatically, because Pro belongs to the account.

Everything ships **switched off**: until you set `PRO_GATING=on`, every feature stays open to everyone.

## What's in Pro

Set in `src/lib/pro-plan.ts` (prices, trial length, free tracker limit, feature list).

| Free | Pro |
| --- | --- |
| Check-in, money (budgets, recurring, savings, net worth), health, habits, food, focus, goals, learn, life, travel, watchlist, things, journal, history, export | Coach (life score, weekly plan, insights, correlations; AI-written plan when AI is set up), all AI (quick log, food photo estimates, AI weekly review), Patterns, Experiments, Monthly report, Year Wrapped, up to 20 custom trackers (free: 2), starting a Family household (joining is free), connected apps (Strava, Fitbit) |

Prices: ₹99/month or ₹799/year, with a one-time 7-day free trial.

## Step 1: Razorpay account (about 15 minutes, approval takes 1 to 3 days)

1. Sign up at [razorpay.com](https://razorpay.com) → **Sign up**. As an individual, pick **Unregistered business / Individual** if you have no company; you'll need PAN, a bank account in your name and your website address.
2. Fill in the business details. For website, use your live address and make sure `/privacy` is reachable. Razorpay also asks for **terms, refund and contact pages**; you can point them to your privacy page and support email at first, but they may ask for separate pages.
3. While you wait for approval, everything below works in **Test mode** (toggle at the top of the dashboard).

## Step 2: Create the two plans

Razorpay dashboard → **Subscriptions → Plans → Create plan**:

| Plan name | Billing frequency | Amount |
| --- | --- | --- |
| Personal OS Pro Monthly | Every 1 month | ₹99 |
| Personal OS Pro Yearly | Every 1 year | ₹799 |

Copy each **Plan ID** (`plan_...`). If you change a price later, make a new plan and update the ID and `src/lib/pro-plan.ts`.

If Subscriptions isn't on your account yet, ask Razorpay support to enable it (and **UPI Autopay**).

## Step 3: API keys and webhook

1. **Settings → API Keys → Generate key.** Copy the Key ID (`rzp_test_...` or `rzp_live_...`) and the Key Secret.
2. **Settings → Webhooks → Add new webhook:**
   - URL: `https://YOUR-DOMAIN/api/razorpay/webhook`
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
- Selling inside the Play app would need Google Play Billing (15% fee) through the Digital Goods API. That can be added later without changing how Pro is stored (`provider = 'play'`).
