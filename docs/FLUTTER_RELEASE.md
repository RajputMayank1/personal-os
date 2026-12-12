# Releasing the native app (Flutter) on Google Play

The Flutter app in `mobile/` uses the same package name as the Play app you
already have (`com.selfstacker.app`), so it goes up as an **update** to the
same listing. People keep their reviews and installs and just get the new app.
It signs in to the same Supabase project, so accounts and data carry over.

You'll need about 30 minutes for steps 1 to 3, plus the Pro setup (step 4) if
you want to sell Pro in the app.

## Step 1: Tell GitHub your Supabase project (once)

GitHub → your repo → **Settings → Secrets and variables → Actions → Variables → New repository variable**:

| Name | Value |
| --- | --- |
| `SUPABASE_URL` | The same as `NEXT_PUBLIC_SUPABASE_URL` in Vercel |
| `SUPABASE_ANON_KEY` | The same as `NEXT_PUBLIC_SUPABASE_ANON_KEY` in Vercel (it's public, so a variable is fine) |

`APP_HOST` (your domain) and the two `ANDROID_KEYSTORE_*` secrets are already
there from the first Play release. The app uses the **same upload key**.

In Supabase → **Authentication → URL Configuration → Redirect URLs**, add
`com.selfstacker.app://login-callback` (for Google sign-in and email links).

### If nobody can sign in to the app

Password, email link and Google all go to the Supabase project baked into the
build, so when every way fails the build has the wrong project or key.

1. The release run now checks the pair before building. Open the latest
   **Flutter app release** run: the summary names the **Supabase project**
   (e.g. `byisryfhasvhdmcpjspd`). It must be the one in the website's
   `NEXT_PUBLIC_SUPABASE_URL`. If the run failed at "Check the Supabase project",
   the URL and key don't belong together or the project is paused.
2. The app's sign-in error now ends with **Details:** and names the server it
   talks to. "Invalid API key" means the key doesn't match the URL.
3. After fixing the variables, build again, upload, and make sure testers and
   users get the **new** version (Play → the release must be rolled out on the
   track they're on, and they must update the app).
4. Only Google fails: see [GOOGLE_SIGN_IN.md](GOOGLE_SIGN_IN.md) ("If Google
   sign-in doesn't work"), and check `com.selfstacker.app://login-callback` is
   in Supabase's Redirect URLs. No SHA-1 or Android OAuth client is needed:
   the app signs in to Google through the browser, like the website.

## Step 2: Build

GitHub → **Actions → Flutter app release → Run workflow**.

- **Version name**: what the store shows, e.g. `2.0.0`.
- **Version code**: leave empty. It uses 1000 + the run number, which is above
  any code the old app used. If Play ever says the code is already used, enter
  a bigger number here.

When it finishes (about 10 minutes), download **flutter-play-aab** from the
run's Artifacts. The run summary shows the upload key's fingerprint; it must
match Play Console → **Test and release → App integrity → Upload key certificate**.

## Step 3: Internal test first

1. Play Console → your app → **Test and release → Testing → Internal testing → Create new release**.
2. Upload the `.aab`. Release notes: "The new SelfStacker: every area, built natively."
3. Add yourself (and anyone helping) as testers, open the opt-in link on your
   phone, and install from Play.
4. Try: sign in with password and Google, a check-in, a habit tick, money,
   reminders (Settings → Reminders), and Pro (step 4).
5. When it's good: **Promote release → Production** (or a staged rollout, e.g.
   20% first).

Play's **Data safety** form doesn't need changes for the native app beyond
what you declared for the website, except: the app can show **notifications**
(reminders are made on the phone; no data leaves it for them).

## Step 4: Pro in the app with Google Play Billing (optional)

Play requires Play Billing for subscriptions bought inside an Android app. The
app sells Pro this way; the website keeps Razorpay. Pro belongs to the account
either way. There are no ads.

### 4a. Create the subscription

Play Console → **Monetize with Play → Products → Subscriptions → Create subscription**:

- Product ID: `selfstacker_pro` (the app looks for exactly this)
- Name: SelfStacker Pro
- Add two **base plans**, both auto-renewing:
  - ID `monthly`, billing period 1 month, ₹99
  - ID `yearly`, billing period 1 year, ₹799
- Optional: on each base plan, **Add offer** → free trial 7 days, eligibility
  "New customer acquisition". The app shows "7 days free" when Play offers it.
- Activate both base plans.

(Play needs a payments profile; Console walks you through it the first time.)

### 4b. Let the website check purchases

1. [Google Cloud Console](https://console.cloud.google.com) → pick or create a
   project → **APIs & Services → Library** → enable **Google Play Android Developer API**.
2. **IAM & Admin → Service accounts → Create service account** (name it
   `play-billing`). No roles needed here. Open it → **Keys → Add key → JSON**.
   A file downloads.
3. Play Console → **Users and permissions → Invite new users** → the service
   account's email → **App permissions**: add SelfStacker → tick **View
   financial data** and **Manage orders and subscriptions** → invite.
4. Vercel → **Settings → Environment Variables**:

   | Name | Value |
   | --- | --- |
   | `GOOGLE_PLAY_SERVICE_ACCOUNT` | The whole JSON file, pasted as one value |
   | `PLAY_RTDN_TOKEN` | Any long random string (used in 4c) |

   Redeploy. It can take up to a day after inviting the service account before
   Google accepts it; until then purchases show "Couldn't reach Google Play".

### 4c. Hear about renewals and cancellations

1. Google Cloud → **Pub/Sub → Topics → Create topic** `play-billing`.
2. On the topic → **Permissions → Add principal**
   `google-play-developer-notifications@system.gserviceaccount.com` with role
   **Pub/Sub Publisher**.
3. **Create subscription** on the topic: delivery type **Push**, endpoint
   `https://selfstacker.com/api/play/notify?token=YOUR_PLAY_RTDN_TOKEN`.
4. Play Console → **Monetize with Play → Monetization setup → Real-time
   developer notifications**: topic `projects/YOUR_PROJECT/topics/play-billing`
   → **Send test notification** → Save.

### 4d. Test a purchase

Play Console → **Settings → License testing**: add your Google account. Test
purchases then cost nothing and renew every few minutes. Buy Pro in the app
(Settings → SelfStacker Pro), check it shows "You have Pro", and that the
website's `/pro` page says "through Google Play". Cancel it in the Play Store
and watch Pro end after the next renewal time.

## How it fits together

- `.github/workflows/flutter-release.yml`: builds and signs the `.aab`.
- `mobile/lib/features/pro/pro_screen.dart`: shows the plans from Play and
  buys with the account id attached, then calls `/api/play/verify`.
- `src/app/api/play/verify`: checks the purchase with Google, refuses a token
  bought for another account, saves Pro in `subscriptions` (provider `play`)
  and acknowledges it (Play refunds purchases not acknowledged in 3 days).
- `src/app/api/play/notify`: Play's notifications keep `pro_until` right after
  renewals, cancellations, holds and expiry.
