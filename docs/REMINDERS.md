# Reminder notifications

People can turn on reminders in **Settings › Reminders** on each device: an evening check-in reminder (skipped on days they've already checked in), a habits reminder (lists the habits still left that day), and a morning Life reminder (renewals, birthdays and people to get in touch with; sent only on days something crosses a milestone, such as a week before, the day before and the day). They're sent as web push notifications, which work in Chrome, Edge and Firefox on Android and desktop, in the Play Store app, and in Safari on iPhone once the app is added to the Home Screen.

It takes three things: keys, a secret, and something that calls the app every few minutes.

## 1. Keys and secret (Vercel)

```bash
npx web-push generate-vapid-keys
openssl rand -hex 32
```

In Vercel › Project › Settings › Environment Variables, add:

| Name | Value |
| --- | --- |
| `VAPID_PUBLIC_KEY` | the public key |
| `VAPID_PRIVATE_KEY` | the private key (keep it secret) |
| `CRON_SECRET` | the random hex string |
| `VAPID_SUBJECT` | optional, e.g. `mailto:you@example.com` |

Redeploy. Keep the same VAPID keys from then on; changing them turns notifications off on every device until people turn them on again.

## 2. Something to call the app every 10 minutes

`GET /api/cron/reminders` with the header `Authorization: Bearer <CRON_SECRET>` sends whatever is due. Calling it more often never sends anything twice, and a reminder still goes out if a run is up to 3 hours late. Pick one:

**Supabase (recommended, free).** In the Supabase SQL editor, replace the two placeholders and run:

```sql
create extension if not exists pg_cron;
create extension if not exists pg_net;
select vault.create_secret('<CRON_SECRET>', 'reminders_cron_secret');
select cron.schedule('send-reminders', '*/10 * * * *', $$
  select net.http_get(
    url := 'https://<your-app-domain>/api/cron/reminders',
    headers := jsonb_build_object('Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'reminders_cron_secret')),
    timeout_milliseconds := 30000
  );
$$);
```

To stop it: `select cron.unschedule('send-reminders');`

**Vercel Pro.** Add to `vercel.json` (Vercel sends the `CRON_SECRET` header for you). The Hobby plan only allows one run a day, which is too few.

```json
"crons": [{ "path": "/api/cron/reminders", "schedule": "*/10 * * * *" }]
```

**Any cron service** (for example cron-job.org): a GET every 10 minutes with the header above.

## Check it works

1. Settings › Reminders › Turn on notifications, then **Send a test**.
2. Set the check-in reminder a few minutes ahead, wait for the next run, and the notification arrives.
3. `curl -H "Authorization: Bearer $CRON_SECRET" https://<your-app-domain>/api/cron/reminders` returns `{"users":…,"sent":…,"removed":…}`.
