# Publishing Personal OS on Google Play

The Android app is a **Trusted Web Activity (TWA)**: a small Android shell that opens the live site full screen, with no browser bar. Every web deploy updates the app instantly; you only upload a new Android build when the icon, name or package settings change.

## What you need (once)

| Item | Who | Notes |
| --- | --- | --- |
| Google Play Console account | You | [Sign up](https://play.google.com/console/signup). One-time US$25, plus identity verification (can take a few days). Choose **Personal** unless you have a registered business. |
| A final web address | You | The app is tied to one domain. `*.vercel.app` works, but a custom domain (about ₹800/year) looks better and can't change later without a new build. Add it in Vercel → Settings → Domains. |
| 12 testers for 14 days | You | New personal accounts must run a **closed test** with at least 12 people opted in for 14 continuous days before applying for production. |
| Support email | You | Shown on the store page. Also set it in Vercel as `NEXT_PUBLIC_SUPPORT_EMAIL` so the privacy and deletion pages show it. |

## Step 1: Build the Android package (no Android Studio needed)

1. Deploy this branch so `/privacy`, `/delete-account` and the new icons are live.
2. Open [PWABuilder](https://www.pwabuilder.com), enter your site address, and click **Package for stores → Android**.
3. Use these options (they match `android/twa-manifest.json`):
   - **Package ID:** `app.personalos.tracker` (permanent once uploaded, so change it now if you want something else)
   - **App name:** Personal OS · **Short name:** Personal OS
   - **Status bar colour:** `#f7f7f5` (dark `#111113`) · **Navigation bar colour:** `#ffffff` (dark `#19191c`) · **Background / splash:** `#f7f7f5` · **Splash fade:** 300 ms
   - These match the app's own background, so opening the app goes from splash to screen with no colour jump.
   - **Start URL:** `/?app=play` (lets the site know it's inside the Play app, so it hides the Pro buy button as Play requires)
   - **Display:** standalone · **Orientation:** portrait
   - **Signing key:** let PWABuilder create a new one
4. Download the zip. It contains the `.aab` file to upload, a **signing key with its passwords**, and an `assetlinks.json`.
5. **Back up the signing key and passwords** (password manager plus a second copy). Losing them means you can't ship updates under the same listing.

## Step 2: Link the site and the app

The site must vouch for the app, or Android shows a browser bar at the top.

1. In Play Console → your app → **Test and release → App integrity → App signing**, copy the **SHA-256 certificate fingerprint** of the *app signing key* (Google re-signs your upload).
2. Also copy the fingerprint from PWABuilder's `assetlinks.json` (your upload key).
3. In Vercel → Settings → Environment Variables, add:
   - `ANDROID_PACKAGE_NAME` = `app.personalos.tracker`
   - `ANDROID_SHA256_FINGERPRINTS` = both fingerprints, comma-separated
4. Redeploy, then check `https://YOUR-DOMAIN/.well-known/assetlinks.json` shows them.

## Step 3: Store listing

Upload from the `store/` folder:

| Asset | File | Required size |
| --- | --- | --- |
| App icon | `store/play-icon-512.png` | 512 × 512 |
| Feature graphic | `store/feature-graphic-1024x500.png` | 1024 × 500 |
| Phone screenshots | `store/screenshots/*.png` | 2 to 8 images |

**App name:** Personal OS

**Short description (max 80):**
A minute a day to track your mood, sleep, spending and top 3 tasks.

**Full description:**

Personal OS helps you see where your time, money and mood go, without spending more than a minute a day on it.

Every evening, a quick check-in:
• Mood, energy and stress on a simple 1–5 scale
• When you slept and woke, and how well you slept
• Water and steps
• What went well, what could be better, and what you're grateful for

During the day:
• Pick your top 3 tasks and tick them off
• Add an expense, income or transfer in three taps
• Separate cash, bank, card and wallet accounts with running balances

See your patterns:
• 7 and 30 day trends for mood, energy, stress and sleep
• Spending by day and by category, savings rate and net cash flow
• How your mood changes after short and long nights of sleep

Your data stays yours:
• No ads, no tracking, no bank connections
• Export everything as CSV or JSON at any time
• Delete your account and all data from Settings

Personal OS is a personal tracker, not a medical or financial advice tool.

**Category:** Productivity · **Tags:** habit tracker, mood tracker, expense tracker

## Step 4: App content forms (Play Console → Policy → App content)

| Form | Answer |
| --- | --- |
| Privacy policy | `https://YOUR-DOMAIN/privacy` |
| App access | Login required. Create a reviewer account on the Password tab (Create account) and give Google that email and password. |
| Ads | No ads |
| Content rating | Fill the questionnaire: no violence, no user-to-user interaction, no gambling. Expect "Everyone" or "3+". |
| Target audience | 18 and over (avoids the stricter children's rules) |
| Data safety | See below |
| Health apps declaration | Tracks mood, sleep, water, steps and body weight that you enter, for personal wellness; not a medical device. Category: wellness / fitness tracking. |
| Financial features | None: no payments, loans, banking or investments; personal record-keeping only. |
| Government app / News app | No |

### Data safety answers

- **Does the app collect or share user data?** Collects, does not share.
- **Encrypted in transit?** Yes.
- **Can users request deletion?** Yes, in-app and at `https://YOUR-DOMAIN/delete-account`.

| Data type | Collected | Purpose | Optional? |
| --- | --- | --- | --- |
| Personal info → Email address | Yes | Account management | Required |
| Personal info → Name | Yes | App functionality | Optional |
| Financial info → Other financial info (transactions you enter) | Yes | App functionality | Optional |
| Health and fitness → Health info (mood, sleep, body weight) | Yes | App functionality | Optional |
| Health and fitness → Fitness info (steps, water) | Yes | App functionality | Optional |
| Messages / other user content → Other in-app content (reflections, tasks) | Yes | App functionality | Optional |

Nothing is used for advertising or analytics, and nothing is processed "ephemerally only".

## Step 5: Testing, then release

1. **Closed testing** → create a track, upload the `.aab`, add at least 12 testers' Gmail addresses, and share the opt-in link.
2. Keep at least 12 testers opted in for 14 days. Ask them to open the app a few times; Google asks what feedback you got.
3. Apply for **production access**, answer the short questionnaire, and roll out.
