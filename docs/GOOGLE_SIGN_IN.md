# Turn on "Continue with Google"

The button is built but hidden until you switch it on, so nobody sees a button that doesn't work yet. Setup takes about 15 minutes and is free. You'll copy two values from Google into Supabase, then flip one switch in Vercel.

You need:
- Your live site address, for example `https://personal-os-xxxx.vercel.app` (or your own domain later).
- Your Supabase project's **callback URL**. Find it in Supabase → **Authentication → Sign In / Providers → Google**. It looks like `https://abcdefgh.supabase.co/auth/v1/callback`.

## 1. Google Cloud (console.cloud.google.com)

1. Sign in with the Google account you want to own the app, then **create a project** (top bar → project picker → New project). Name it "Personal OS".
2. Open **Google Auth Platform** (search for it in the top bar). If it asks you to get started, fill in:
   - **App name:** Personal OS
   - **User support email:** your email
   - **Audience:** External
   - **Contact email:** your email
3. **Branding** (left menu):
   - **If you have your own domain:** add it under **Authorised domains**, then add your home page (`https://YOUR-DOMAIN`) and privacy policy (`https://YOUR-DOMAIN/privacy`).
   - **If you're still on vercel.app:** leave those links empty for now. Google doesn't accept `vercel.app` addresses there, and sign-in works without them. Add them once you have a domain.
   - Skip the logo for now. Adding one makes Google review the app, which takes a few days.
4. **Data access** (left menu): you don't need to add anything. The app only asks for your name and email (`openid`, `email`, `profile`), which need no review.
5. **Audience** (left menu): click **Publish app** so it's "In production". While it says "Testing", only test users you list can sign in.
6. **Clients** (left menu) → **Create client**:
   - **Application type:** Web application
   - **Name:** Personal OS web
   - **Authorised JavaScript origins:** your site, for example `https://personal-os-xxxx.vercel.app`
   - **Authorised redirect URIs:** the Supabase callback URL from above
   - Click **Create**, then copy the **Client ID** and **Client secret**.

## 2. Supabase

1. **Authentication → Sign In / Providers → Google**: turn it on, paste the **Client ID** and **Client secret**, and save.
2. **Authentication → URL Configuration**:
   - **Site URL:** your site, for example `https://personal-os-xxxx.vercel.app`
   - **Redirect URLs:** add `https://personal-os-xxxx.vercel.app/**` (with the two stars, so password-reset links work too). Also add `http://localhost:3000/**` if you run the app on your computer.

## 3. Vercel

1. **Settings → Environment Variables**: add `NEXT_PUBLIC_GOOGLE_AUTH` with the value `1`, for Production (and Preview if you like).
2. **Deployments** → the latest one → **Redeploy**. The switch only takes effect after a new build.

Open the sign-in page: "Continue with Google" is now at the top.

## Good to know

- **Same person, two ways in:** if someone first used an email link and later taps Google with the same Gmail address, Supabase signs them into the same account and data.
- **Inside the Play Store app:** Google sign-in works because the Android app runs on Chrome. No extra setup is needed for Android.
- **The Google screen says "continue to abcdefgh.supabase.co".** That's Supabase's address. Showing your own name there needs either Google's branding review (add your logo in step 3 and wait a few days) or Supabase's custom domain add-on, which is a paid extra. Both are optional.
## If Google sign-in doesn't work

The sign-in page now shows a short "Details:" line under the error. Match what you see:

| What you see | Fix |
|---|---|
| No "Continue with Google" button | `NEXT_PUBLIC_GOOGLE_AUTH=1` isn't set in Vercel, or you didn't redeploy after adding it (step 3). |
| JSON page saying "Unsupported provider: provider is not enabled" | Google isn't switched on in Supabase, or wasn't saved (step 2.1). |
| Google says "Error 400: redirect_uri_mismatch" | The redirect URI in Google must be exactly the Supabase callback URL, ending `/auth/v1/callback`, no trailing slash (step 1.6). |
| Google says "Access blocked" or "has not completed the Google verification process" | The app is still in Testing. Publish it (step 1.5), or add your Gmail under Audience → Test users. |
| Google says "invalid_client" or "Unauthorized" | The Client ID or secret in Supabase has a typo or extra space. Paste both again. |
| After choosing your account you land on `localhost:3000` or a page that won't load | Supabase's Site URL or Redirect URLs still point to localhost (step 2.2). |
| Back on the sign-in page with "cancelled or didn't finish" | Read the Details line. "Unable to exchange external code" means the Client secret is wrong. |
