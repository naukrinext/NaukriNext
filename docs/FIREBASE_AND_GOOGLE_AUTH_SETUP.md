# Firebase (FCM), Google Auth & Security Setup Guide — `com.rct.naukrinext`

Everything in the app codebase is already wired for `com.rct.naukrinext`:
- `firebase_core` + `firebase_messaging` in `pubspec.yaml`, `FcmTokenService.initialize()`, background/foreground handlers, and automatic token sync on sign-in in [fcm_token_service.dart](file:///C:/SIVA%20FILES/NaukriNext/lib/core/services/fcm_token_service.dart)
- Conditional `com.google.gms.google-services` Gradle wiring in `android/app/build.gradle.kts` (gracefully skips if `google-services.json` is not present yet)
- Server-side FCM HTTP v1 Edge Function at [send-fcm-notification/index.ts](file:///C:/SIVA%20FILES/NaukriNext/supabase/functions/send-fcm-notification/index.ts)
- Google Sign-In OAuth button (`com.rct.naukrinext://login-callback` + `/login-callback` route handler) and deep database security migration at [202612080001_deep_security_lockdown.sql](file:///C:/SIVA%20FILES/NaukriNext/supabase/migrations/202612080001_deep_security_lockdown.sql)

Follow these exact steps to connect your Firebase project, Google Cloud OAuth credentials, and Supabase Dashboard.

---

# Firebase Cloud Messaging setup for NaukriNext

This project uses Firebase **only for Firebase Cloud Messaging (FCM) push notifications**. NaukriNext authentication is handled by Supabase Auth; Firebase Authentication, Firebase Google Sign-In, OAuth client IDs, and signing SHA fingerprints are not prerequisites for FCM.

Use the dedicated, current, detailed guide: [FIREBASE_FCM_SETUP.md](FIREBASE_FCM_SETUP.md).

## Current connection status

The repository includes FlutterFire dependencies and code for FCM token registration, token refresh, foreground/background message handling, and a server-side FCM HTTP v1 sender. The Android Gradle project conditionally applies the Google Services plugin when `android/app/google-services.json` is present.

At the last workspace check on December 8, 2026, `android/app/google-services.json` was **not present**. Therefore Firebase is **not yet verified as connected**. The project still requires the correct Firebase Android app configuration, Supabase database migration, Firebase service-account secrets in Supabase, deployed Edge Function, and configured Database Webhook. See the dedicated guide for the full setup and end-to-end testing checklist.

## Google OAuth is separate

The former Google Auth setup instructions are intentionally not mixed with FCM setup. If you choose to offer Google account sign-in, configure it separately through Supabase Auth and Google Cloud OAuth. It does not configure or enable Firebase push notifications.

---

## Part 1: Generate Release Upload Keystore & SHA Fingerprints

Google Sign-In and Firebase on Android require the **SHA-1** and **SHA-256** fingerprints of **both** your debug key (for local testing) and your release/Play App Signing key.

### 1.1 Create Your Release Upload Keystore (run once, back up securely!)
```powershell
keytool -genkey -v `
  -keystore android\upload-keystore.jks `
  -storetype PKCS12 `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10000 `
  -alias upload
```

### 1.2 Create `android/key.properties`
Copy `android/key.properties.example` to `android/key.properties`:
```properties
storePassword=YOUR_KEYSTORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=../upload-keystore.jks
```
*(Already gitignored; never commit `android/key.properties` or `*.jks`.)*

### 1.3 Extract SHA-1 & SHA-256 Fingerprints
- **Upload / Release Keystore:**
  ```powershell
  keytool -list -v -keystore android\upload-keystore.jks -alias upload
  ```
- **Local Debug Keystore (for emulator / debug APK testing):**
  ```powershell
  keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android
  ```
- **Google Play App Signing Key (CRITICAL after first Play Console upload):**
  In Google Play Console -> **Test and release -> Setup -> App integrity -> Play App Signing**, copy the **App signing key certificate SHA-1 and SHA-256** and ALSO add them to Firebase!

---

## Part 2: Configure Firebase & FCM (`com.rct.naukrinext`)

1. Open [Firebase Console](https://console.firebase.google.com/) and create or open your project (e.g. `NaukriNext`).
2. Click **Add app -> Android**:
   - **Android package name:** `com.rct.naukrinext` *(must match exactly)*
   - **App nickname:** `NaukriNext Android`
   - **Debug signing certificate SHA-1:** Paste your debug SHA-1 (you can add release & Play App Signing SHA-1 + SHA-256 right after in Project Settings).
3. Download **`google-services.json`** and place it at:
   `android/app/google-services.json`
   > Note: `android/app/build.gradle.kts` automatically applies `com.google.gms.google-services` as soon as `android/app/google-services.json` exists, so builds before and after work cleanly. (`android/app/google-services.json` is safe to keep locally; if private, add it to `.gitignore` or store base64 in CI secrets.)
4. In Firebase Console -> **Project settings -> Your apps -> com.rct.naukrinext**, add **all** SHA-1 and SHA-256 fingerprints (Debug, Upload Keystore, and Play App Signing Certificate).
5. In Firebase Console -> **Project settings -> Cloud Messaging**:
   - Confirm **Firebase Cloud Messaging API (V1)** is **Enabled**.
6. **Flutter Firebase SDK is already installed & wired:**
   - `firebase_core` and `firebase_messaging` are already added to `pubspec.yaml`.
   - `FcmTokenService.initialize()`, `@pragma('vm:entry-point') firebaseMessagingBackgroundHandler`, foreground `onMessage` listener, `onTokenRefresh`, and `FcmTokenService.syncCurrentUserToken(client)` in `AuthController` are already wired cleanly (they no-op harmlessly before `google-services.json` is added, and activate automatically once `android/app/google-services.json` is placed).
7. **Server-Side Push Delivery (`send-fcm-notification` Edge Function):**
   - In Firebase Console -> **Project settings -> Service accounts -> Generate new private key**, download the Firebase Admin JSON.
   - In Supabase Dashboard -> **Edge Functions -> Secrets** (or via CLI `supabase secrets set`), set:
     - `FIREBASE_PROJECT_ID` *(from JSON `project_id`)*
     - `FIREBASE_CLIENT_EMAIL` *(from JSON `client_email`)*
     - `FIREBASE_PRIVATE_KEY` *(from JSON `private_key` — preserve `\n` newlines)*
     - `FCM_WEBHOOK_SECRET` *(generate a strong random 32+ char secret)*
   - Deploy [send-fcm-notification/index.ts](file:///C:/SIVA%20FILES/NaukriNext/supabase/functions/send-fcm-notification/index.ts):
     ```powershell
     npx supabase functions deploy send-fcm-notification --project-ref vcbytyappxbhekqmramg
     ```
   - In Supabase Dashboard -> **Database -> Webhooks -> Create a new hook**:
     - **Table:** `public.notifications`
     - **Events:** `Insert`
     - **Type:** `Supabase Edge Functions` -> `send-fcm-notification`
     - **HTTP Headers:** `x-webhook-secret: YOUR_FCM_WEBHOOK_SECRET`

---

## Part 3: Configure Google Auth (OAuth 2.0 + Supabase)

1. Open [Google Cloud Console -> APIs & Services -> Credentials](https://console.cloud.google.com/apis/credentials) for the same GCP project as Firebase.
2. Configure **OAuth consent screen**:
   - **User Type:** `External`
   - **App name:** `NaukriNext`
   - **User support email:** `ramchait2technologies@gmail.com`
   - **Developer contact email:** `ramchait2technologies@gmail.com`
   - **Official contact phone:** `+91 94413 08275`
   - **Authorized domains:** `supabase.co` (and your privacy-policy hosting domain, e.g. `YOUR-DOMAIN.com` or `github.io`)
   - **App domain / Privacy Policy link:** Hosted HTTPS URL to `privacy-policy.html`
   - **Publish status:** Click **Publish App** before Play Store review *(if left in "Testing", external Play reviewers get `Access blocked: App hasn't completed Google verification`!).*
3. Create **Web Application OAuth 2.0 Client ID** *(used by Supabase Auth)*:
   - **Name:** `NaukriNext Supabase Web Auth`
   - **Authorized JavaScript origins:**
     - `https://vcbytyappxbhekqmramg.supabase.co`
   - **Authorized redirect URIs:**
     - `https://vcbytyappxbhekqmramg.supabase.co/auth/v1/callback`
   - Copy the **Client ID** and **Client Secret**.
4. Also create / verify **Android OAuth 2.0 Client ID** in Google Cloud Console:
   - **Package name:** `com.rct.naukrinext`
   - **SHA-1 certificate fingerprints:** Add entries for Debug, Upload Keystore, and Google Play App Signing Certificate.
5. Open **Supabase Dashboard** (Project: `vcbytyappxbhekqmramg`):
   - Go to **Authentication -> Sign In / Providers -> Google**:
     - Toggle **Enable Sign in with Google** ON.
     - Paste **Client ID** and **Client Secret** from Step 3.
   - Go to **Authentication -> URL Configuration**:
     - Add to **Redirect URLs**:
       - `com.rct.naukrinext://login-callback`
       - `http://localhost:*` *(only if testing locally on web)*
       - `https://YOUR-DOMAIN.com/**` *(if hosting Flutter web)*
   - *(Recommended Security Setting flagged by Supabase Advisor)* Go to **Authentication -> Sign In / Providers -> Email** (or Auth Security settings) and enable **Prevent use of leaked passwords (HaveIBeenPwned)**.

---

## Part 4: Apply Deep Security Migration & Verify End-to-End

1. **Apply the Deep Database & Storage Security Migration (`202612080001`):**
   - Open Supabase Dashboard (`vcbytyappxbhekqmramg`) -> **SQL Editor**, paste and run [202612080001_deep_security_lockdown.sql](file:///C:/SIVA%20FILES/NaukriNext/supabase/migrations/202612080001_deep_security_lockdown.sql) (or run `npx supabase db push` after linking the project).
   - Also confirm **Prevent use of leaked passwords (HaveIBeenPwned)** is toggled ON in **Authentication -> Security / Email Provider**.
2. Build & install on a real Android device or Play-Store-image emulator:
   ```powershell
   flutter run --dart-define=SUPABASE_URL=https://vcbytyappxbhekqmramg.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_KEY
   ```
3. Tap **Sign in with Google** on the Auth screen -> browser opens Google account chooser -> returns smoothly via `com.rct.naukrinext://login-callback` -> lands on Seeker Onboarding (new user) or Home (existing user), and device token is saved into `public.user_fcm_tokens`.
4. Test **Experience Save** on Seeker Profile -> save succeeds cleanly without any red `_dependents.isEmpty` error.
5. Test **Account Deletion** (`Profile -> Privacy Shield -> Delete Account`) with a disposable test user -> confirms user + profile + storage cleanup via the deployed `delete-my-account` Edge Function.

---

# Authentication and push setup guides

This legacy combined guide has been superseded because Google OAuth and Firebase Cloud Messaging are separate systems in NaukriNext.

- **Google sign-in (Supabase OAuth) for web + Android:** [GOOGLE_AUTH_SETUP.md](GOOGLE_AUTH_SETUP.md). Includes the `403: org_internal` fix, Google OAuth audience, Supabase callbacks, and platform-specific testing.
- **Firebase Cloud Messaging (push only):** [FIREBASE_FCM_SETUP.md](FIREBASE_FCM_SETUP.md). Includes Firebase app configuration, service-account secrets, Supabase webhook setup, and end-to-end push testing.

Do not use this old guide's mixed setup steps. The app uses Supabase Auth for login; Firebase is only for push notifications.
