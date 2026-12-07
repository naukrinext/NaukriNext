# Firebase (FCM) & Google Auth Setup Guide — `com.rct.naukrinext`

All backend schema (`public.user_fcm_tokens`), Android package (`com.rct.naukrinext`), deep-link manifest filters (`com.rct.naukrinext://login-callback`), ProGuard keep rules, `FcmTokenService`, and Google Sign-In button are already wired in this repository.

Follow these exact steps to connect your Firebase project, Google Cloud OAuth credentials, and Supabase Dashboard.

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
6. Add Flutter Firebase packages & initialize FCM in Dart:
   ```powershell
   flutter pub add firebase_core firebase_messaging
   ```
   Then wire `Firebase.initializeApp()`, `FirebaseMessaging.instance.requestPermission()`, and `FcmTokenService(client).registerToken(await FirebaseMessaging.instance.getToken())` (the helper class is already created at [fcm_token_service.dart](file:///c:/Users/ASUS/OneDrive/Desktop/SIVA%20FILES/NaukriNext/lib/core/services/fcm_token_service.dart), and the Postgres table `public.user_fcm_tokens` with owner-only RLS is already deployed to live Supabase project `vcbytyappxbhekqmramg`).
7. Create the Android notification channel `naukrinext_alerts` (matching `AndroidManifest.xml`'s `default_notification_channel_id`) when initializing notifications, or let FCM create default fallback on foreground handling.
8. **Server-Side Push Delivery (Supabase Edge Function):**
   - In Firebase Console -> **Project settings -> Service accounts -> Generate new private key**, download the Firebase Admin JSON.
   - Store its fields as Supabase Edge Function secrets (`FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`) — **never** embed them in Flutter code.
   - A Supabase Database Webhook or Edge Function can query `public.user_fcm_tokens` (`service_role`) and post to `https://fcm.googleapis.com/v1/projects/<PROJECT_ID>/messages:send` whenever rows are inserted into `public.notifications`.

---

## Part 3: Configure Google Auth (OAuth 2.0 + Supabase)

1. Open [Google Cloud Console -> APIs & Services -> Credentials](https://console.cloud.google.com/apis/credentials) for the same GCP project as Firebase.
2. Configure **OAuth consent screen**:
   - **User Type:** `External`
   - **App name:** `NaukriNext`
   - **User support email:** `support@YOUR-DOMAIN.com`
   - **Authorized domains:** `supabase.co` and `YOUR-DOMAIN.com`
   - **App domain / Privacy Policy link:** `https://YOUR-DOMAIN.com/privacy-policy.html`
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

## Part 4: Verify Google Auth & Account Deletion End-to-End

1. Build & install on a real Android device or Play-Store-image emulator:
   ```powershell
   flutter run --dart-define=SUPABASE_URL=https://vcbytyappxbhekqmramg.supabase.co --dart-define=SUPABASE_ANON_KEY=YOUR_KEY
   ```
2. Tap **Sign in with Google** on the Auth screen -> browser opens Google account chooser -> returns smoothly via `com.rct.naukrinext://login-callback` -> lands on Seeker Onboarding (new user) or Home (existing user).
3. Test **Experience Save** on Seeker Profile -> save succeeds cleanly without any red `_dependents.isEmpty` error.
4. Test **Account Deletion** (`Profile -> Privacy Shield -> Delete Account`) with a disposable test user -> confirms user + profile + storage cleanup via the deployed `delete-my-account` Edge Function.
