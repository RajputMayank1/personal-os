# Move the app to selfstacker.com

The code already reads its address from `NEXT_PUBLIC_SITE_URL`, so the move is all dashboard clicks. Do the steps in order; the whole thing takes about 30 minutes plus DNS wait. Keep the old `*.vercel.app` address listed everywhere until the new one works: once `NEXT_PUBLIC_SITE_URL` is set, the live site sends anyone who opens the old address to `selfstacker.com` (API calls such as cron jobs and webhooks keep working on the old address too).

## 1. Vercel: add the domain

1. [vercel.com](https://vercel.com) → your project → **Settings → Domains → Add Domain**.
2. Type `selfstacker.com` → **Add**. When it offers it, pick the option that **adds `www.selfstacker.com` and redirects it to `selfstacker.com`**. (If it doesn't offer it, add `www.selfstacker.com` too and set it to **Redirect to** `selfstacker.com`, 308.)
3. Both rows will say **Invalid Configuration** and show the DNS records to add. Leave this tab open: you'll copy the exact values from it. Usually that's:
   - `selfstacker.com`: **A** record, name `@`, value like `216.198.79.1`
   - `www.selfstacker.com`: **CNAME** record, name `www`, value like `xxxxxxxx.vercel-dns-0xx.com`

## 2. Cloudflare: add the DNS records

1. [dash.cloudflare.com](https://dash.cloudflare.com) → **selfstacker.com** → **DNS → Records**.
2. If there are already records named `selfstacker.com` or `www` (type A, AAAA or CNAME), delete them. Leave MX and TXT records alone.
3. **Add record**: Type **A**, Name `@`, IPv4 address = the value Vercel showed. Click the orange cloud so it turns **grey (DNS only)**. **Save**.
4. **Add record**: Type **CNAME**, Name `www`, Target = the value Vercel showed. Cloud **grey (DNS only)**. **Save**.
5. Back in Vercel, both rows turn **Valid Configuration** within a few minutes (Vercel also issues the HTTPS certificate itself). Open `https://selfstacker.com`: it should load the app.

Why grey: with the orange cloud on, Cloudflare sits in front of Vercel, which breaks Vercel's certificate and caching. You don't need Cloudflare's proxy.

## 3. Vercel: tell the app its new address

1. **Settings → Environment Variables** → `NEXT_PUBLIC_SITE_URL` → edit → `https://selfstacker.com` (no slash at the end), Production. Save.
2. **Deployments** → the latest → **⋯ → Redeploy**.

## 4. Supabase: allow sign-in on the new address

**Authentication → URL Configuration**:
- **Site URL:** `https://selfstacker.com`
- **Redirect URLs → Add URL:** `https://selfstacker.com/**`. Keep the old `vercel.app` one for now.

Sign-in emails now link to `selfstacker.com`.

## 5. Google sign-in

[Google Cloud console](https://console.cloud.google.com/) → your project:
1. **Google Auth Platform → Clients** → your web client → **Authorised JavaScript origins → Add URI** `https://selfstacker.com` → **Save**. (The redirect URI stays the Supabase one; don't change it.)
2. **Google Auth Platform → Branding**:
   - App name: `SelfStacker`
   - Application home page: `https://selfstacker.com`
   - Privacy policy: `https://selfstacker.com/privacy`
   - Authorised domains → **Add domain** `selfstacker.com` → **Save**.
3. Google may ask you to verify you own the domain: open [Search Console](https://search.google.com/search-console) → **Add property → Domain** → `selfstacker.com`. It gives you a **TXT** record. In Cloudflare → **DNS → Records → Add record**: Type **TXT**, Name `@`, Content = the text Google gave you → **Save**. Back in Search Console → **Verify**.

## 6. Connected apps (only if you set them up)

- **Strava:** [strava.com/settings/api](https://www.strava.com/settings/api) → **Edit** → Website `https://selfstacker.com`, **Authorization Callback Domain** `selfstacker.com` → Update. Then connect Strava again from the app.
- **Fitbit (Google Health):** Google Cloud → **APIs & Services → Credentials** → your Health client → **Authorized redirect URIs → Add URI** `https://selfstacker.com/api/connect/fitbit/callback` → Save. Then connect again from the app.

## 7. Everything else that names the address

- **Razorpay** (if set up): **Settings → Webhooks** → edit the webhook URL to `https://selfstacker.com/api/razorpay/webhook`. Update the website address in your account settings too.
- **Reminder and sync cron jobs** (cron-job.org or the Supabase `pg_cron` job from [REMINDERS.md](REMINDERS.md)): change the URL to `https://selfstacker.com/api/cron/...`. The old address keeps working, so this isn't urgent.
- **GitHub → repository → Settings → Secrets and variables → Actions → Variables:** set `APP_HOST` to `selfstacker.com` (create it if it isn't there).
- **Your phone:** the app you installed from the old address now opens the new one in the browser. Remove it from the home screen, open `https://selfstacker.com`, sign in and install again. Your data is in your account, so nothing is lost.

## 8. Google Play

Follow [PLAY_STORE.md](PLAY_STORE.md) from step 1. The app's package id is `com.selfstacker.app`, so in Vercel set `ANDROID_PACKAGE_NAME` = `com.selfstacker.app` (step 5 there). Store listing addresses:

| Field | Value |
| --- | --- |
| Website | `https://selfstacker.com` |
| Privacy policy | `https://selfstacker.com/privacy` |
| Account deletion | `https://selfstacker.com/delete-account` |

## Optional: an email at your domain

Cloudflare → **selfstacker.com → Email → Email Routing** forwards something like `support@selfstacker.com` to your Gmail for free. Use it as the support email on the Play listing and as `NEXT_PUBLIC_SUPPORT_EMAIL` in Vercel.
