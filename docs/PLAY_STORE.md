# Publishing SelfStacker on Google Play

The Android app is a **Trusted Web Activity (TWA)**: a small Android app that opens your live site full screen in Chrome, with no browser bar. That means:

- **Every Vercel deploy updates the app straight away.** You only build and upload a new Android file when the app's name, icon or domain changes.
- **Google sign-in works with no extra setup**, because it runs in Chrome (Google blocks its sign-in inside the in-app browsers that other wrappers use).
- **Reminders work as real Android notifications**, under the SelfStacker name and icon. Android 13 and newer ask "Allow notifications?" the first time you turn reminders on.
- **Email sign-in links open in the app** once step 5 is done.

You don't need Android Studio. The Android file is built on GitHub (Actions), from `android/twa-manifest.json`.

## Before you start (what you need)

| What | Notes |
| --- | --- |
| **Google Play developer account** | [Sign up](https://play.google.com/console/signup). One-time **US$25**. Choose **Personal** (unless you have a registered business). Google checks your identity with a government ID, and asks you to confirm a phone number and that you have an Android phone (through the Play Console app). This can take from a few hours to a few days. |
| **Your final web address** | `selfstacker.com`. The app is tied to one domain and you can't change it later without a new app, so finish [DOMAIN.md](DOMAIN.md) before step 1. |
| **12 testers for 14 days** | New personal accounts must run a **closed test** with at least **12 people opted in for 14 days in a row** before Google lets you publish to everyone. Friends and family with a Gmail address and an Android phone are fine. |
| **A support email** | Shown on the store page. Also set it in Vercel as `NEXT_PUBLIC_SUPPORT_EMAIL` so the privacy and deletion pages show it. |
| **A test account for Google's reviewers** | An email and password that can sign in, so the review team can see inside the app. |

## Step 1: Tell GitHub your domain

1. On GitHub, open the repository → **Settings → Secrets and variables → Actions → Variables** tab → **New repository variable**.
2. Name: `APP_HOST`. Value: your domain only, without `https://`, `selfstacker.com`. Save.

## Step 2: Make your upload key (once)

The upload key proves that new versions come from you. Google keeps the real signing key, so if you ever lose this one, Google can reset it for you (slow, but not the end of the world).

1. Make up a strong password of at least 12 characters, and **save it in your password manager now**.
2. **Settings → Secrets and variables → Actions → Secrets** tab → **New repository secret**. Name: `ANDROID_KEYSTORE_PASSWORD`. Value: that password. Save.
3. Open the **Actions** tab → **Android upload key** (left list) → **Run workflow** → **Run workflow**.
4. When it turns green (under a minute), open the run, scroll to **Artifacts** and download **android-upload-key**. Unzip it.
5. Open `upload-key-base64.txt`, select everything, and copy it. Back in **Secrets**, add a new secret named `ANDROID_KEYSTORE_BASE64` and paste it as the value.
6. Save `upload-key.jks` somewhere safe as well (for example Google Drive plus your password manager), then delete the artifact on the run page (bin icon).

## Step 3: Build the app file

1. **Actions → Android app → Run workflow**. Leave the version as `1.0.0` for the first upload, then **Run workflow**.
2. After about 5 minutes it turns green. Open the run and download **play-store-aab** from **Artifacts**. Unzip it: inside is `selfstacker-1.0.0-codeN.aab`. That `.aab` is what you upload to Play.

For later updates, run it again with a higher version (1.0.1, 1.0.2 …). The version code goes up by itself.

## Step 4: Create the app in Play Console

1. [Play Console](https://play.google.com/console) → **Create app**. App name: `SelfStacker`. Default language: English. App. Free. Tick the declarations → **Create app**.
2. Left menu → **Test and release → Testing → Internal testing** → **Create new release**.
3. If asked about app signing, choose **Use Google-generated key** (the recommended option).
4. Upload the `.aab` from step 3. Release name fills itself in. **Next → Save and publish**.
5. **Testers** tab → create an email list with your own Gmail → copy the **join on the web** link, open it on your phone and install. (This is just for you to check it works.)

## Step 5: Link your site and the app (removes the browser bar)

Until this is done, the app shows a thin address bar at the top. It's how Android checks the site and app belong together.

1. Play Console → **Test and release → App integrity → Play app signing → Settings**. Copy the **SHA-256 certificate fingerprint** under **App signing key certificate**, and also the one under **Upload key certificate** (the upload one is also printed in the summary of every Android app build run).
2. Vercel → your project → **Settings → Environment Variables**, add:
   - `ANDROID_PACKAGE_NAME` = `com.selfstacker.app`
   - `ANDROID_SHA256_FINGERPRINTS` = both fingerprints, separated by a comma
3. **Deployments → latest → Redeploy**.
4. Open `https://selfstacker.com/.well-known/assetlinks.json` in a browser: it should show both fingerprints. Close and reopen the app on your phone: the bar is gone. (Android can take a few minutes to re-check; uninstall and reinstall if it's stubborn.)

## Step 6: Store listing

Play Console → **Grow users → Store presence → Main store listing**. The text to paste (name, short and full description) and the graphics are in [`store/listing.md`](../store/listing.md):

| Asset | File |
| --- | --- |
| App icon (512 × 512) | `store/play-icon-512.png` |
| Feature graphic (1024 × 500) | `store/feature-graphic-1024x500.png` |
| Phone screenshots | `store/screenshots/*.png` |

## Step 7: App content forms

Play Console → **Policy and programs → App content**. Answer each one:

| Form | Answer |
| --- | --- |
| Privacy policy | `https://selfstacker.com/privacy` |
| App access | **All or some functionality is restricted** → add instructions: the test email and password from "Before you start". |
| Ads | **No**, the app has no ads |
| Content rating | Fill in the questionnaire. Category: Utility, productivity, communication or other. Answer No to violence, sexual content, gambling, etc. Users can't talk to strangers (family sharing is invite-only). Expect a "3+" / "Everyone" rating. |
| Target audience | **18 and over** (avoids the stricter children's rules) |
| News app | No |
| Government app | No |
| Financial features | **My app doesn't provide any financial features** (it only records what you type; no payments, loans or banking in the app) |
| Health apps | Tick **Health and fitness tracking** / wellness. It isn't a medical device. |
| Data safety | See below |

### Data safety answers

- Does your app collect or share any of the required user data types? **Yes**.
- Is all of the user data collected by your app encrypted in transit? **Yes**.
- Do you provide a way for users to request that their data is deleted? **Yes**. Deletion URL: `https://selfstacker.com/delete-account`.
- Shared with third parties? **No** for every type below (Supabase, Vercel and the AI service are service providers, which Play doesn't count as sharing).

| Data type | Collected | Why | Required? |
| --- | --- | --- | --- |
| Personal info → Email address | Yes | Account management | Required |
| Personal info → Name | Yes | App functionality | Optional |
| Financial info → Other financial info (transactions, budgets you type in) | Yes | App functionality | Optional |
| Health and fitness → Health info (mood, sleep, weight, food) | Yes | App functionality | Optional |
| Health and fitness → Fitness info (steps, water, workouts) | Yes | App functionality | Optional |
| Photos and videos → Photos (meal photos for the AI estimate) | Yes, **processed ephemerally** (not stored) | App functionality | Optional |
| App activity → Other user-generated content (journal, notes, tasks) | Yes | App functionality | Optional |
| App info and performance → Crash logs, Diagnostics | Yes, only if crash reports are set up ([MONITORING.md](MONITORING.md)) | Analytics (finding and fixing errors) | Required |
| Contacts? Location? Device IDs? | **No** | | |

Nothing is used for ads, analytics or personalisation outside the app.

## Step 8: Closed test (14 days, 12 testers)

1. **Test and release → Testing → Closed testing → Create track** (or use "Alpha"). **Create new release** → **Add from library** → pick the build you uploaded in step 4 → **Save and publish**.
2. **Testers** tab → add a Google Group or an email list with **at least 12** testers' Gmail addresses → **Save**. Choose **countries** (India, or all).
3. Send them the **join on the web** link. Each person must open it, tap **Become a tester**, then install from the Play Store link on that page.
4. Keep at least 12 people opted in for **14 days in a row**. Ask them to use the app a few times; Google will ask what feedback you got and what you changed.
5. Check the count on the **Dashboard** ("Testers opted-in").

## Step 9: Go live

1. After 14 days, the **Dashboard** shows **Apply for production**. Fill in the short questionnaire (who tested, what feedback, why you think it's ready).
2. Google usually answers within about 7 days. Once approved: **Production → Create new release → Add from library** → pick the same build → **Save → Send for review**.
3. The first review takes from a few hours to a few days. Then it's on the Play Store.

## Updating later

- **Normal app changes:** just deploy to Vercel as usual. The Play app shows the new version next time it opens. No upload needed.
- **New icon, name or domain:** run **Android app** again with a higher version (e.g. 1.0.1) and upload the new `.aab` to Production (Play Console → Production → Create new release).

## If something goes wrong

| Problem | Fix |
| --- | --- |
| The Android app run fails at "Check settings" | The message says which variable or secret is missing (steps 1 and 2). |
| "The key or its password is wrong" | `ANDROID_KEYSTORE_PASSWORD` must be exactly the password you set before making the key. |
| Play says "You uploaded an APK or Android App Bundle that was signed with a different key" | You uploaded with a different upload key than the first time. Use the original key, or ask for an upload key reset in App integrity. |
| Play says the version code has already been used | Run the build again; each run gets a higher code. |
| A bar with the address shows at the top of the app | Step 5 isn't finished, or the fingerprints don't match. Check the assetlinks page shows both. |
| Notifications don't arrive | On the phone: Settings → Apps → SelfStacker → Notifications → on. Then in the app: Settings → Reminders. |
| Google sign-in returns to the website in Chrome instead of the app | Add your domain to Supabase → Authentication → URL Configuration (see [GOOGLE_SIGN_IN.md](GOOGLE_SIGN_IN.md)) and finish step 5. |

## Technical notes

- Package ID: `com.selfstacker.app` (permanent once uploaded).
- The app starts at `/?app=play` so the site knows it's in the Play app and hides the Pro buy button, as Play's payment rules require. Pro bought on the website unlocks in the app. (This applies to the TWA. The native Flutter update sells Pro with Play Billing; see [FLUTTER_RELEASE.md](FLUTTER_RELEASE.md).)
- Colours, splash and icons come from `android/twa-manifest.json` and `public/icons/`. `android/generate.mjs` turns them into an Android project with [Bubblewrap](https://github.com/GoogleChromeLabs/bubblewrap); `.github/workflows/android.yml` builds and signs it. Pull requests that touch those files get a test build signed with a throwaway key.
