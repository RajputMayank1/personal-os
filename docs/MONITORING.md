# Crash and error reports (Sentry)

When something breaks for someone, you'll get an email from Sentry with the error and the screen it happened on, so you can fix it before people leave a 1-star review. Play Console's own crash reports only cover the thin Android shell, not the app inside it, so this is how you see app errors.

It's **off until you set it up**, and it's free for an app this size (Sentry's Developer plan: 5,000 errors a month).

## What a report contains

The error, where in the code it happened, the screen's address (without anything after `?`), the phone and browser model, and the app version. **Never** form values, saved data, request bodies, cookies, email addresses, IP addresses or screen recordings. The code that enforces this is `src/lib/monitoring/sentry-options.ts`.

Sentry is loaded a few seconds after the app opens, not with it, so it doesn't slow opening. Errors from those first seconds are held and sent once it's loaded.

## Set it up (about 10 minutes)

1. Sign up at [sentry.io](https://sentry.io) (free). Choose data region **EU** or **US** (either is fine).
2. **Create project** → platform **Next.js** → name it `personal-os` → **Create project**. Skip the setup wizard; the code is already in place.
3. Copy the **DSN** (Settings → Projects → personal-os → Client Keys (DSN)). It looks like `https://abc123@o123.ingest.sentry.io/456`.
4. Vercel → your project → **Settings → Environment Variables** → add `NEXT_PUBLIC_SENTRY_DSN` with that value, for **Production**.
5. In Sentry → **Settings → Projects → personal-os → Security & Privacy**, turn on **Prevent Storing of IP Addresses** (the app already doesn't send them; this makes sure).
6. Redeploy (Deployments → latest → Redeploy).

### Optional: readable error locations

Without this, reports point at the built, minified code. To see the original file and line:

1. Sentry → **Settings → Auth Tokens → Create new token** (the "Organization token" type).
2. Add these in Vercel, then redeploy:
   - `SENTRY_AUTH_TOKEN` = the token
   - `SENTRY_ORG` = your organisation slug (in the Sentry address: `sentry.io/organizations/<this>/`)
   - `SENTRY_PROJECT` = `personal-os`

## Play Console

Once crash reports are on, the Data safety form needs one more row: **App info and performance → Crash logs** and **Diagnostics**, collected, not shared, purpose **Analytics**. See [PLAY_STORE.md](PLAY_STORE.md#data-safety-answers). The privacy page already mentions it.

## What isn't reported

Errors from having no signal (they're expected: saves made offline are kept on the phone and sent later), and the brief error when a new version is published while the app is open.
