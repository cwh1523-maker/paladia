# Google Auth and Profile Setup

Last updated: 2026-06-02

Purpose: align Supabase Auth, Google OAuth, and the app profile row so user data persists safely even when profile UI changes.

## App-side behavior

- Email/password and Google sign-in both converge on `public.profiles`.
- `profiles` is the app source of truth for editable profile data.
- Identity metadata from Google is only used to seed missing values.
- Existing user-edited `display_name` and `avatar_url` are preserved on later sign-ins.

## Supabase configuration

1. Enable the Google provider in Supabase Auth.
2. Add the mobile redirect URL:
   - `io.supabase.flutter://login-callback/`
3. If using web later, also configure your web origin and site URL in Supabase.

## Google Cloud configuration

1. Create or reuse a Google OAuth client for the Supabase project.
2. Use the client credentials in the Supabase Google provider settings.
3. Ensure the redirect/origin values required by Supabase are present in Google Cloud.

## Android configuration in repo

- Deep-link callback scheme is registered in:
  - `android/app/src/main/AndroidManifest.xml`
- The app currently uses:
  - scheme: `io.supabase.flutter`
  - host: `login-callback`

## Persistence rule to preserve user edits

- First sign-in may seed:
  - `email`
  - `display_name`
  - `avatar_url`
- Later sign-ins always refresh `email`.
- Later sign-ins only backfill `display_name` and `avatar_url` when those fields are blank in `profiles`.
- Profile edits from the app write only to `profiles`.
