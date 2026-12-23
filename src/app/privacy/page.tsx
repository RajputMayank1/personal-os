import { LegalPage, SupportContact } from "@/components/legal-page";
import { aiProvider } from "@/lib/ai/provider";

export const metadata = { title: "Privacy policy · SelfStacker" };

export default function PrivacyPage() {
  return (
    <LegalPage title="Privacy policy" updated="29 November 2026">
      <p>
        SelfStacker is a personal tracker. You record your own check-ins, tasks and money so you can see your patterns.
        This page explains what is stored, why, and the control you have over it.
      </p>

      <h2>What we store</h2>
      <ul>
        <li>Your account: email address, and your name if you add one. If you sign in with Google, we receive your name and email address from Google, and nothing else (no contacts, files or other Google data).</li>
        <li>Settings: timezone, currency, preferred check-in time, and your daily health goals (water, steps, sleep, goal weight).</li>
        <li>Check-ins and health numbers you enter: mood, energy, stress, sleep times and quality, water, steps, body weight and your journal (wins, gratitude, what you&apos;d do differently and notes).</li>
        <li>Fitness goals you set (what you want to achieve, your level, schedule and dates) and the days you mark a workout as done. Workout plans are made by the app from its built-in exercise list; your goal is not sent to any other service.</li>
        <li>Habits you create and the days you mark them done, skipped (with an optional reason), frozen or paused.</li>
        <li>Trackers you build (their names and fields) and the values you log in them.</li>
        <li>Life admin you add (things like a passport or insurance, their dates and notes) and people you add: name, birthday, how often you want to be in touch, when you last were, gift ideas and notes. Information about other people is only shown to you.</li>
        <li>Tasks you enter, weekly review summaries you choose to generate, and experiments you run (what you&apos;re trying, for how long, and the days you mark as kept or not).</li>
        <li>Family mode, if you use it: the household name, the name you choose to show there, and the grocery items and to-dos added to the shared lists.</li>
        <li>Money you enter: account names, starting balances, transactions (amount, date, category, note), budgets and recurring payments.</li>
      </ul>
      <p>
        Everything is typed in by you. The app does not read your contacts, location, photos, bank accounts, SMS or
        other apps, and it does not connect to your bank.
      </p>

      <h2>Why we store it</h2>
      <p>Only to show your own records, totals and trends back to you. Patterns and experiment results are worked out by the app from your own records and are not sent anywhere. We do not sell your data, use it for advertising, or share it with anyone for their own use.</p>

      <h2>Where it is stored</h2>
      <p>
        Data is stored with Supabase (database and sign-in) and the app is served by Vercel. Both act as service providers
        and process data only to run the app. Data is encrypted in transit (HTTPS) and at rest by those providers. Each
        account can only read its own records; this is enforced by the database itself. The one exception is family
        mode: if you join a household, its members can see the shared grocery list and to-dos, each member&apos;s
        chosen name, and who added or ticked off each item. Nothing else of yours is shared, and leaving the household
        stops it.
      </p>

      <h2>Reminder notifications</h2>
      <p>
        If you turn on reminders, we store the times you chose and, for each device, the address your browser gives us for
        delivering notifications. Notifications travel through your browser maker&apos;s push service (Google, Apple, Mozilla
        or Microsoft), encrypted so that service can&apos;t read them. Turn them off in Settings at any time; signing out on a
        device also turns them off there.
      </p>

      <h2>Connected apps (Strava, Fitbit)</h2>
      <p>
        If you connect Strava or Fitbit, we store the access keys they give us (readable only by our server, never by the
        app in your browser) and read only your workouts, daily steps, sleep times, weigh-ins, heart rate variability and resting heart rate. We never post or change
        anything in those apps. Disconnecting in Connected apps removes the keys and tells the app to revoke them; you can
        also remove access from Strava or your Google account settings at any time.
      </p>

      <h2>Crash reports</h2>
      <p>
        When something in the app breaks, a report can be sent to Sentry, the service we use to find and fix errors. A
        report holds the error, where in the app it happened, the screen&apos;s address, your phone and browser model
        and the app version. It never holds what you&apos;ve typed or saved, your email, your IP address or a recording
        of your screen.
      </p>

      <h2>AI features</h2>
      <p>
        Quick log and the weekly review work fully without AI, using rules built into the app. If AI is switched on for
        the app, these can be sent to the AI service the app uses:{" "}
        {aiProvider() === "gemini"
          ? "Google Gemini. On Google's free tier, Google may use what's sent to improve its products and people at Google may review it, so don't include anything you wouldn't want seen"
          : "Anthropic (the maker of Claude), which processes them only to return an answer and does not use them to train its models"}
        :
      </p>
      <ul>
        <li>When you tap &quot;Ask AI to read it&quot; in Quick log, the text you typed in that box, plus the names of your habits.</li>
        <li>When you tap &quot;Write my review&quot; on the weekly review, totals and averages for the week (for example average sleep, spending by category, habit completion). Your journal text, notes and transaction notes are never sent.</li>
        <li>When you tap &quot;Estimate from photo&quot; or &quot;Estimate from text&quot; on a meal, that photo (shrunk on your phone first) or the meal description. The photo is used once for the estimate and is never stored.</li>
      </ul>
      <p>Nothing is sent unless you tap one of those buttons. The weekly summary it writes is saved with your account.</p>
      <p>
        Once a week the app may also ask the AI to write a set of general motivational notifications that everyone receives. Nothing about you or your data is part of that request. The morning
        message that reacts to what you logged yesterday is worked out by the app itself and never sent to AI.
      </p>

      <h2>Camera and barcodes</h2>
      <p>
        The camera is only used while you scan a food barcode or take a meal photo, and only after you allow it. A scanned
        barcode number is looked up on Open Food Facts, a free public food database, to find the product&apos;s calories;
        nothing about you is sent with it. Nothing is recorded or kept from the camera itself.
      </p>

      <h2>Paying for Pro</h2>
      <p>
        Pro is bought on the website, not in the Android app. Payments are handled by Razorpay, which receives your card or
        UPI details directly; we never see or store them. We keep only which plan you chose, whether it is active and until when, and
        Razorpay&apos;s reference for it.
      </p>

      <h2>The Android app</h2>
      <p>
        The Google Play app opens this same website in Chrome, full screen, so everything on this page applies to it. It
        asks for no extra permissions beyond notifications (only if you turn reminders on) and the camera (only when you
        scan or take a photo). Uninstalling the app does not delete your account; use Settings or the deletion page below.
      </p>

      <h2>Cookies</h2>
      <p>The app uses a sign-in cookie to keep you logged in. There are no advertising or tracking cookies and no third-party analytics.</p>

      <h2>Your control</h2>
      <ul>
        <li>Edit or delete any record in the app. Deleted items can be restored for 30 days, then they may be removed.</li>
        <li>Export everything as JSON or CSV from Settings.</li>
        <li>
          Delete your account and all its data permanently from Settings. See <a className="text-accent underline" href="/delete-account">how to delete your account</a>.
        </li>
      </ul>

      <h2>Health and mood information</h2>
      <p>
        Mood, sleep and similar entries are for your personal tracking only. The app is not a medical device and does not
        give medical advice or diagnoses.
      </p>

      <h2>Children</h2>
      <p>The app is not directed at children under 13 and should not be used by them.</p>

      <h2>Changes</h2>
      <p>If this policy changes, the date above will change and significant changes will be shown in the app.</p>

      <h2>Contact</h2>
      <p>Questions or requests: <SupportContact />.</p>
    </LegalPage>
  );
}
