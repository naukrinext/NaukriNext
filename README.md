# NaukriNext

NaukriNext is a Flutter job-search, candidate-profile, recruiting, and hiring-workflow application. The same Flutter codebase targets Android and web, with Supabase providing authentication, database, storage, realtime, and Edge Functions.

> **Google sign-in currently failing with `403: org_internal`?** This means the Google OAuth consent project is restricted to users inside its Google Workspace organization. The Gmail account in the reported error is external to that organization. Change the Google OAuth audience to **External** (and add the account to Test users while the app is in Testing), or ask the Cloud/Workspace administrator to allow external OAuth. This is a Google Cloud/Workspace configuration issue, not an Android SHA-key or FCM issue. See [Google Auth setup and troubleshooting](docs/GOOGLE_AUTH_SETUP.md).

## Contents

- [Requirements](#requirements)
- [Get the source and dependencies](#get-the-source-and-dependencies)
- [Configure Supabase](#configure-supabase)
- [Run the app](#run-the-app)
- [Google sign-in for web and Android](#google-sign-in-for-web-and-android)
- [Firebase push notifications](#firebase-push-notifications-fcm)
- [Build and deploy](#build-and-deploy)
- [Tests and checks](#tests-and-checks)
- [Repository map](#repository-map)
- [Security and secrets](#security-and-secrets)
- [Operations and troubleshooting](#operations-and-troubleshooting)

## Requirements

- Flutter stable and the Dart SDK version required by [pubspec.yaml](pubspec.yaml).
- Git.
- For Android: Android Studio/Android SDK, platform tools, and an Android device or emulator with Google Play services for FCM testing.
- For web: a current Chrome or Edge browser.
- Access to the intended Supabase project for database/auth configuration.
- Google Cloud Console access to configure OAuth consent/audience and the OAuth client.
- Firebase Console/Google Cloud access only if enabling FCM push. Firebase is not used for app sign-in.

## Get the source and dependencies

From the repository root:

```powershell
flutter doctor
flutter pub get
```

The app's default Supabase URL and publishable client key are defined in [supabase_config.dart](lib/core/config/supabase_config.dart). They can be overridden at build/run time; use only the Supabase publishable/anon client key in a client app. Never use a Supabase `service_role` key in Flutter.

```powershell
flutter run -d chrome
flutter run -d windows
flutter run -d <android-device-id>
```

For a device list, use `flutter devices`. Local web OAuth must be allowlisted in Supabase using the exact `http://localhost:<port>/login-callback` URI printed by Flutter.

## Configure Supabase

1. Confirm the application points to the intended Supabase project. The checked-in default currently targets project reference `vcbytyappxbhekqmramg`.
2. Ensure the project's database migrations have been applied using the team's approved migration workflow.
3. Configure Supabase Auth providers, Site URL, redirect allowlist, storage policies, and server-side Edge Function secrets in the Supabase Dashboard.
4. Configure the intended production Site URL as `https://naukrinext.in` after the domain is attached to Vercel and DNS/HTTPS are active.
5. Add redirect allowlist entries required by the features being used. For Google OAuth, the values are listed in [Google Auth setup](docs/GOOGLE_AUTH_SETUP.md).

Do not run schema migrations against production without confirming the project reference, reviewing the SQL, and following the team's backup/change process.

## Run the app

### Web

```powershell
flutter run -d chrome
```

Web OAuth returns to the current origin at `/login-callback`, then the Flutter app restores the Supabase session. Supabase must allowlist the full callback origin/path. Intended production callback: `https://naukrinext.in/login-callback` after DNS and Vercel domain setup.

### Android

```powershell
flutter run -d <android-device-id>
```

The Android application ID is `com.rct.naukrinext`. Google sign-in is temporarily disabled on Android; use email/password. The Google OAuth callback deep link `com.rct.naukrinext://login-callback` remains in the manifest for possible future re-enablement.

## Google sign-in for web

NaukriNext currently uses **Supabase Auth's hosted Google OAuth on web only**. Android Google sign-in is temporarily disabled; the app does not directly use the Google JavaScript SDK, Firebase Authentication, or native `google_sign_in` for this path.

### Fix `403: org_internal`

1. In Google Cloud Console, select the project that owns the OAuth client configured in Supabase.
2. Open **Google Auth Platform → Audience** (or the older OAuth consent screen page).
3. Change the app's audience/user type to **External**. Internal access is limited to the owning Workspace organization and rejects consumer Gmail accounts with `org_internal`.
4. If the audience selector is locked, contact the Google Cloud/Workspace administrator; organization policy may prohibit external OAuth apps.
5. While the app is in **Testing**, add the exact testing Google accounts to **Test users**. For public access, publish the External app and complete any Google branding/verification requirements.
6. Create/use one Google OAuth **Web application** client and configure its Google authorized redirect URI to `https://<SUPABASE_PROJECT_REF>.supabase.co/auth/v1/callback`.
7. Put that Web client ID and secret in **Supabase → Authentication → Sign In / Providers → Google**.
8. In **Supabase → Authentication → URL Configuration**, set the production Site URL to `https://naukrinext.in` after it is live, and allowlist `https://naukrinext.in/login-callback` plus the exact local web callback during development.
9. Test web sign-in using an account outside the Cloud project's Workspace organization. On Android, verify email/password sign-in instead.

If Android Google sign-in is re-enabled later, Google returns to Supabase first; Supabase then redirects to the Android callback. The Android callback is not currently used by the app.

Detailed console paths, exact callback values, test steps, verification caveats, and error diagnosis are in [docs/GOOGLE_AUTH_SETUP.md](docs/GOOGLE_AUTH_SETUP.md).

## Firebase push notifications (FCM)

Firebase is used **only for push notifications**, not for login. The project already contains FlutterFire dependencies and code for device token registration and a server-side FCM v1 sender, but this workspace did not contain `android/app/google-services.json` when checked. Therefore a complete Firebase connection has **not** been verified yet.

Push delivery requires all parts of the chain:

1. Register Android app ID `com.rct.naukrinext` in Firebase and add its `google-services.json` at `android/app/google-services.json`.
2. Apply the FCM/chat notification migration in [supabase/migrations/202612080002_fcm_push_delivery_and_chat_notifications.sql](supabase/migrations/202612080002_fcm_push_delivery_and_chat_notifications.sql).
3. Store the Firebase service-account credentials and webhook secret in Supabase Edge Function secrets only.
4. Deploy `send-fcm-notification` and configure the `public.notifications` insert Database Webhook.
5. Sign in on a permitted Android device, allow OS notification permission, and verify a token row appears in `public.user_fcm_tokens`.
6. Test foreground, background, cold start, chat in both directions, token refresh, and sign-out.

The full, explicit procedure and troubleshooting matrix are in [docs/FIREBASE_FCM_SETUP.md](docs/FIREBASE_FCM_SETUP.md). Do not put a Firebase service-account private key, Supabase service-role key, or webhook secret in Flutter, Git, Vercel client-side environment variables, or this repository.

## Build and deploy

### Flutter builds

```powershell
flutter build web --release
flutter build apk --debug
flutter build appbundle --release
```

The Android release build needs a valid release signing configuration for Play distribution. Check [docs/PLAY_STORE_SUBMISSION_GUIDE.md](docs/PLAY_STORE_SUBMISSION_GUIDE.md) before publishing.

The currently checked-in Android wrapper/AGP versions and local Android SDK must meet the installed Flutter SDK requirements. If Android build fails, check the exact Gradle/AGP/Kotlin and NDK versions requested in the error. A local build previously revealed missing NDK `28.2.13676358`; this is an Android SDK installation prerequisite, not a Google OAuth configuration error.

### Vercel production web

The Flutter web output is static. Include the Vercel SPA rewrite and legal HTML pages in the deployed output:

```powershell
flutter build web --release
Copy-Item web\vercel.json,web\privacy-policy.html,web\delete-account.html -Destination build\web -Force
vercel deploy build\web --prod
```

Intended production site: [https://naukrinext.in](https://naukrinext.in). OAuth callback: [https://naukrinext.in/login-callback](https://naukrinext.in/login-callback). Legal pages: [privacy policy](https://naukrinext.in/privacy-policy.html) and [account deletion](https://naukrinext.in/delete-account.html). The domain currently needs to be pointed at the Vercel project.

Vercel login/deploy permissions are managed by the deployment account. Do not copy deployment tokens into this repository.

## Tests and checks

```powershell
flutter analyze
flutter test
```

Also test the actual browser and Android flows; unit tests do not validate Google Cloud audience settings, Workspace policy, Supabase Dashboard secrets, live webhooks, Firebase credentials, OS notification permission, or FCM delivery.

For Google sign-in test the existing consumer Gmail account on web. For Android, test email/password authentication. For FCM use a disposable account/device and inspect only token presence and timestamps in Supabase—never paste raw device tokens into issues or chat.

## Repository map

| Path | Purpose |
| --- | --- |
| `lib/` | Flutter app, routing, auth, seeker/recruiter/admin features, shared UI and services |
| `android/`, `ios/`, `web/`, `windows/` | Flutter platform projects |
| `supabase/migrations/` | Database schema, policies, functions, seed data, and security changes |
| `supabase/functions/` | Supabase Edge Functions, including FCM dispatch and account deletion |
| `docs/GOOGLE_AUTH_SETUP.md` | Google OAuth and Supabase setup, `org_internal` diagnosis, web/Android callbacks |
| `docs/FIREBASE_FCM_SETUP.md` | Firebase-only push setup and end-to-end FCM testing |
| `docs/PLAY_STORE_SUBMISSION_GUIDE.md` | Android release signing and Play publication guidance |
| `docs/PRIVACY_POLICY.md` | Policy source text |
| `web/privacy-policy.html` | Published privacy policy page |
| `web/delete-account.html` | Published account deletion instructions |

## Security and secrets

- Client-side app config may contain the Supabase URL and publishable/anon key; it must never contain a Supabase service-role key.
- Google OAuth client secrets belong in Supabase Auth provider configuration, not Dart source or build-time defines.
- Firebase service-account JSON/private key and `FCM_WEBHOOK_SECRET` belong in Supabase Edge Function secrets only.
- Android release signing keystores/passwords are private; never commit them.
- Review `.gitignore` and Git status before committing platform config files. If a private credential is accidentally committed, revoke/rotate it immediately; deleting the file in a later commit does not erase it from Git history.

## Operations and troubleshooting

### Google auth

- **`org_internal`:** Google OAuth audience is Internal or Workspace policy blocks external users. Fix Google Cloud/Workspace configuration as described above; redirect URI and SHA changes will not fix this error.
- **`redirect_uri_mismatch`:** distinguish the Google callback (`https://<project-ref>.supabase.co/auth/v1/callback`) from the final Supabase callback (web `/login-callback` or Android custom scheme). They are registered in different consoles.
- **Google returns but app is signed out:** verify the same-origin web callback, Supabase Redirect URL allowlist, app route, and session restoration.

### Android build

If the Android build requests a missing NDK or Android SDK component, install the exact package/version via Android Studio SDK Manager or the approved SDK tooling, then retry. The error encountered during the most recent validation was missing NDK `28.2.13676358`; build validation could not complete without it.

### Push notifications

Start with [docs/FIREBASE_FCM_SETUP.md](docs/FIREBASE_FCM_SETUP.md): verify Firebase config, database migration, device token, Database Webhook delivery, Edge Function logs/secrets, FCM v1 API/service-account permission, and device notification settings in that order. A successful Google sign-in does not prove FCM is connected.

## Privacy and deletion

- Privacy policy: [https://naukrinext.in/privacy-policy.html](https://naukrinext.in/privacy-policy.html)
- Account deletion: [https://naukrinext.in/delete-account.html](https://naukrinext.in/delete-account.html)
- Support: `ramchait2technologies@gmail.com` · `+91 94413 08275`
#   N a u k r i N e x t 
 
 