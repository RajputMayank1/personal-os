# Connected apps: Strava and Fitbit

Pro members can connect **Strava** (workouts) and **Fitbit** (steps, sleep, weight, heart readings and workouts). The app then syncs by itself about once an hour. Until you add the keys below, the Connected apps page just says the app isn't set up yet; nothing else changes.

You need `NEXT_PUBLIC_SITE_URL` set to your live address (for example `https://selfstacker.com`) and `SUPABASE_SERVICE_ROLE_KEY` set (it already is, for account deletion). In the steps below, `selfstacker.com` means that address without `https://`.

## 1. Strava (about 5 minutes)

1. Sign in at [strava.com](https://www.strava.com) and open **[strava.com/settings/api](https://www.strava.com/settings/api)**.
2. Create an app:
   - **Application name:** SelfStacker (anything you like)
   - **Category:** Health / Fitness (any is fine)
   - **Website:** your live address
   - **Authorization Callback Domain:** `selfstacker.com` (just the domain, no `https://` and no path). For local testing use `localhost`.
3. Upload any icon if asked, then save. You'll see a **Client ID** (a number) and a **Client Secret** (press "show").

**Who can connect:** a new Strava app is normally limited to **1 athlete** (you). That's enough for your own use. To let other people connect, apply to Strava for more athlete capacity (see [developers.strava.com](https://developers.strava.com/)); they review the app first.

## 2. Fitbit (through Google, about 15 minutes)

Google switched off the old Fitbit Web API on 2 November 2026. Fitbit data is now read through the **Google Health API**, and you sign in with the **Google account** your Fitbit is linked to. The setup is in Google Cloud, not at dev.fitbit.com.

1. Open [Google Cloud console](https://console.cloud.google.com/) and create a project (or reuse the one you made for Google sign-in).
2. **Enable the API:** [APIs & Services → Library → Google Health API](https://console.developers.google.com/apis/library/health.googleapis.com) → **Enable**.
3. **Consent screen:** Google Auth Platform → **Branding**. App name "SelfStacker", your support email, your live address as the home page and `https://selfstacker.com/privacy` as the privacy policy. User type **External**.
4. **Scopes:** [Google Auth Platform → Data access](https://console.developers.google.com/auth/scopes) → **Add or remove scopes**, search "Google Health API" and tick these three:
   - `.../auth/googlehealth.activity_and_fitness.readonly` (steps and workouts)
   - `.../auth/googlehealth.sleep.readonly` (sleep)
   - `.../auth/googlehealth.health_metrics_and_measurements.readonly` (weight, heart rate variability and resting heart rate)
5. **Test users:** [Google Auth Platform → Audience](https://console.developers.google.com/auth/audience) → **Add users** and add your own Google account (the one your Fitbit uses).
6. **Client ID:** [APIs & Services → Credentials](https://console.developers.google.com/apis/credentials) → **Create credentials → OAuth client ID** → type **Web application**. Under **Authorized redirect URIs** add exactly:
   - `https://selfstacker.com/api/connect/fitbit/callback`
   - and for local testing `http://localhost:3000/api/connect/fitbit/callback`
7. Copy the **Client ID** (ends in `.apps.googleusercontent.com`) and **Client secret**.

**Two limits to know about while the app is in "Testing":**
- Only the test users you added (up to 100) can connect.
- Google makes the connection expire after **7 days** in Testing. The Connected apps page will say "Access was removed or has expired" with a **Connect again** button; one tap fixes it and keeps your history.

Both go away when you press **Publish app** on the Audience page and pass Google's review. All Google Health permissions are "restricted", so the review includes a security assessment; that's only worth doing once you want other people to connect Fitbit.

## 3. Add the keys in Vercel

Vercel → your project → **Settings → Environment Variables**, for Production (and Preview if you use it):

| Name | Value |
| --- | --- |
| `STRAVA_CLIENT_ID` | Strava Client ID |
| `STRAVA_CLIENT_SECRET` | Strava Client Secret |
| `GOOGLE_HEALTH_CLIENT_ID` | Google OAuth Client ID |
| `GOOGLE_HEALTH_CLIENT_SECRET` | Google OAuth Client secret |

You can add just one pair: each app works on its own. Then redeploy (on the Vercel free plan, commit any small change to `README.md` on GitHub to trigger a deploy).

## 4. Apply the database migration

Supabase dashboard → **SQL Editor** → paste and run `supabase/migrations/20261226000000_app_connections.sql` (or `supabase db push`). It adds the `app_connections` and `synced_workouts` tables. The access keys are stored where only the server can read them.

Then run `supabase/migrations/20270105000000_synced_vitals.sql` the same way for heart rate variability and resting heart rate. Until it's run, those two are skipped and everything else syncs as before. A Fitbit connected earlier doesn't need connecting again: it's the same permission as weight, and the next sync brings in the last 30 days.

## 5. Automatic syncing

Nothing extra to set up if reminders already run (docs/REMINDERS.md): the reminders job also syncs every connection that hasn't synced in the last hour. Opening Health or Connected apps catches up anything older than 30 minutes, and **Sync now** syncs straight away.

If you don't run reminders, schedule `GET https://selfstacker.com/api/cron/sync-apps` with the header `Authorization: Bearer <CRON_SECRET>` every hour, the same way docs/REMINDERS.md describes (Supabase pg_cron, Vercel Pro cron or cron-job.org).

## What gets synced, and how

| From | What | Where it goes |
| --- | --- | --- |
| Strava | Every activity: type, name, date, moving time, distance (and energy for rides) | Synced workouts on Health and Connected apps; ticks off that day of your fitness goal |
| Fitbit | Daily steps | Steps for that day, if higher than what's there |
| Fitbit | Main sleep of the night | Bedtime and wake time for the morning you woke, if that day has none |
| Fitbit | Weigh-ins | Weight for that day (the last weigh-in), if that day has none |
| Fitbit | Heart rate variability (overnight) and resting heart rate | Readiness and its own tiles on the app's Dashboard |
| Fitbit | Exercise sessions | Synced workouts, as for Strava |

The first sync brings in the last 30 days; later ones look back 3 days to catch late uploads. Nothing is ever written back to Strava or Fitbit. Disconnecting revokes access with the app; you choose whether to keep the workouts it brought in.

## Test it

1. Open **Connected apps** (in More, or the link on Health) and press **Connect Strava**. Approve on Strava's page; you land back with "Connected to Strava" and your recent activities appear within a few seconds.
2. Do the same for Fitbit with the Google account you added as a test user.
3. If something goes wrong, the card shows why in plain words (for example missing permission or an expired connection) with a **Connect again** button.
