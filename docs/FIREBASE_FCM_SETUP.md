# NaukriNext Firebase Cloud Messaging (FCM) Setup

**Scope:** Firebase is used here only for push delivery through Firebase Cloud Messaging. NaukriNext account sign-in remains with Supabase Auth. Firebase Authentication, Firebase Google Sign-In, and Google OAuth client IDs are not needed to enable FCM.

**App:** NaukriNext · Android application ID `com.rct.naukrinext`  
**Supabase project currently configured in the app:** `vcbytyappxbhekqmramg` (confirm this is the intended production project before applying database changes)  
**Current code status checked December 8, 2026:** FlutterFire packages, Android plugin wiring, FCM message handlers, app token registration, and the server FCM sender exist. The Android app's `google-services.json` was not present in the workspace when checked, so Firebase has **not been verified as connected** and this workspace cannot confirm the Firebase Console setup, Edge Function secrets, or live delivery. The setup below is required before pushes can work end-to-end.

## 1. How delivery works

1. A signed-in Android app asks for notification permission and obtains an FCM registration token.
2. The app registers the token for the signed-in user in `public.user_fcm_tokens` in Supabase. Token refreshes are also synchronized. Tokens are removed on sign-out for the current platform and on account deletion.
3. An application event inserts a row into `public.notifications`. A new chat-message database trigger also creates one notification row for the other conversation participant.
4. A Supabase Database Webhook sends each inserted notification to the `send-fcm-notification` Edge Function with a private shared-secret header.
5. The function uses a Firebase service-account private key kept only in Supabase Edge Function secrets to request a short-lived Google access token and send the notification through FCM HTTP v1 to that user's registered device tokens.
6. Android displays notification-payload messages while the app is backgrounded or terminated. While the app is open, Flutter displays a tappable local notification. Tapping a push opens the in-app route selected by the notification row (chat routes go to the recipient's Inbox).

A notification is pushed only when the server creates a row in `public.notifications`. This setup does not make every database update a push automatically. Existing event flows that already create notification rows are delivered, and the migration below adds the missing chat-message notification producer.

## 2. Create or select the Firebase project

1. Sign in to [Firebase Console](https://console.firebase.google.com/) and create or select the Firebase project intended for NaukriNext.
2. Open **Project settings → General → Your apps → Add app → Android**.
3. Enter the Android package/application ID **exactly** as `com.rct.naukrinext`. Do not use a display name or a different capitalization.
4. Download the generated **`google-services.json`** and put it at:
   `android/app/google-services.json`
5. Confirm the JSON contains a client whose `package_name` is `com.rct.naukrinext` and note the Firebase **Project ID**. The Project ID must match the service account used later.
6. In **Project settings → Cloud Messaging**, confirm Cloud Messaging is available. In the linked Google Cloud project, ensure the **Firebase Cloud Messaging API (V1)** is enabled.

For basic FCM delivery, SHA-1/SHA-256 signing fingerprints and OAuth client IDs are not required. They are used for certain sign-in and app-link integrations, not for FCM token registration itself. If Google Sign-In is configured separately, follow the separate Supabase/Google OAuth instructions; do not add Firebase Authentication just for push notifications.

The repository's Android settings already declares the Google Services Gradle plugin, and `android/app/build.gradle.kts` applies it when `android/app/google-services.json` exists. Do not copy the JSON into `lib/`, assets, or a Dart define. It contains Firebase app configuration identifiers, not the backend service-account private key. Choose whether your organization's source-control policy allows tracking this config; for CI, provide it through a protected build secret if it is excluded from Git.

## 3. Apply the Supabase database migration

Apply [202612080002_fcm_push_delivery_and_chat_notifications.sql](../supabase/migrations/202612080002_fcm_push_delivery_and_chat_notifications.sql) to the same Supabase project used by the app. It:

- adds `app_version` and `last_seen_at` columns expected by the token-registration code (the earlier token table schema did not have these fields, which could cause token upserts to fail);
- creates a server-side trigger so each inserted chat message creates a generic notification for the other participant, not the sender; and
- sends the seeker to `/seeker/inbox` or recruiter to `/recruiter/inbox` when that chat push is tapped.

Use your normal migration process. If the Supabase CLI is already linked and migration history is current, run `npx supabase db push` from the repository root and review the plan before confirming. Otherwise open the correct Supabase project's **SQL Editor**, paste the contents of the migration, and run it once. Do not run a migration against an unknown or production project without confirming the project reference and taking your normal backup precautions.

Verify the migration in **Database → Tables**: `public.user_fcm_tokens` should have `app_version` and `last_seen_at`; the `public.messages` table should have the `trg_notify_chat_recipient` trigger. Keep Row Level Security enabled on the token table. The client must only be able to manage its own tokens; the server function uses the service role only on the server.

## 4. Create a Firebase service account for server-to-FCM delivery

This is not an app-client key and must never be embedded in the Flutter app.

1. In Firebase Console, open **Project settings → Service accounts** (or the linked Google Cloud project **IAM & Admin → Service Accounts**).
2. Use a dedicated service account for NaukriNext server-side push delivery where your organization's policy permits. Grant it the minimum permission needed to send FCM messages (the Firebase Cloud Messaging API role, commonly **Firebase Cloud Messaging API Admin**). Do not grant broad project Owner access just to make pushes work.
3. Create/download a JSON key using your organization's key-management policy. Record the service-account `project_id`, `client_email`, and `private_key`. Confirm the project ID matches the Android app's `google-services.json` Firebase project.
4. Enable the FCM HTTP v1 API in the linked Google Cloud project if it is not already enabled.
5. Keep the JSON outside the repository. Never commit it, paste it into chat, place it in Flutter assets, or pass its private key through `--dart-define`.

If organization policy prohibits long-lived service-account keys, use an approved keyless identity approach and update the Edge Function accordingly; the current function expects a service-account private key secret.

## 5. Set server-side Supabase secrets

In the correct Supabase Dashboard, open **Edge Functions → Secrets** (the exact menu name may vary slightly by Dashboard version) and add:

| Secret name | Value |
| --- | --- |
| `FIREBASE_PROJECT_ID` | Firebase/Google Cloud project ID from the service-account JSON |
| `FIREBASE_CLIENT_EMAIL` | Service-account `client_email` |
| `FIREBASE_PRIVATE_KEY` | Full service-account `private_key`, including the PEM header/footer. Preserve line breaks; if the Dashboard accepts one-line values, literal `\n` sequences are also handled by the function. |
| `FCM_WEBHOOK_SECRET` | A new, random, high-entropy secret used only between the Supabase Database Webhook and this Edge Function. Make it at least 32 random bytes. |

Generate the webhook secret locally in a password manager or a secure terminal. Do not use a Firebase API key as this secret. Do not send any secret to the app, Vercel, a GitHub workflow, or this chat. The private key and webhook secret are server-only credentials.

## 6. Deploy the FCM Edge Function

Install/use the Supabase CLI and authenticate/link it to the correct project if needed. From the repository root deploy the function with JWT gateway verification disabled because the database webhook authenticates using `x-webhook-secret`; the function itself validates that secret and also supports verified privileged-user JWT requests:

`npx supabase functions deploy send-fcm-notification --project-ref vcbytyappxbhekqmramg --no-verify-jwt`

If the actual production project reference differs, replace it only after confirming the intended Supabase project. Confirm all four secrets exist before testing. In **Edge Functions → send-fcm-notification → Logs**, watch for missing-secret, permission, and FCM response errors. Never print the private-key value in logs.

## 7. Configure the Database Webhook (the automatic delivery link)

In Supabase Dashboard for the same project:

1. Open **Database → Webhooks → Create a new webhook**.
2. Name it `naukrinext-fcm-notifications`.
3. Select schema `public`, table `notifications`, and the **Insert** event only.
4. Select the Edge Function `send-fcm-notification`, or configure an HTTP POST to:
   `https://vcbytyappxbhekqmramg.supabase.co/functions/v1/send-fcm-notification`
5. Add request headers:
   - `Content-Type: application/json`
   - `x-webhook-secret: <the exact value stored as FCM_WEBHOOK_SECRET>`
6. Save and enable the webhook. Do not add the service-role key or Firebase private key as webhook headers.

A Database Webhook sends the new row in a payload containing `record`; the function reads `record.user_id`, `title`, `body`, `action_route`, and `type`, finds that user's FCM tokens, and sends an Android notification with a route payload. Verify that the Dashboard webhook configuration uses the exact header name/value and the correct project URL.

## 8. Build and install a configured Android build

After `google-services.json` is in the Android app folder and the migration/function/secrets/webhook are configured:

1. Close any running app/build process and run `flutter clean` only if Gradle has cached an earlier build without Firebase configuration.
2. Run `flutter pub get`.
3. Run `flutter build apk --debug` for a local test build, or `flutter run` with a connected Android device/emulator. The installed package must remain `com.rct.naukrinext`.
4. Install and launch the app. Sign in to a test account. The app requests notification permission after sign-in; allow it for the first test. If previously denied, enable notifications in Android **Settings → Apps → NaukriNext → Notifications**.
5. Check Supabase `public.user_fcm_tokens` for a row with that test user's `user_id`, `platform = 'android'`, a non-empty token, and a recent `last_seen_at`. Treat the token as sensitive; do not post or log it.
6. Sign out and confirm that the current Android token row is removed. Sign back in and confirm it is registered again.

For Play Store delivery, use the same Firebase Android app/package ID. FCM itself does not require the Play signing SHA fingerprint, but Google sign-in does. Test the final Play-distributed build as well as a local build because app config and notification permission state can differ.

## 9. End-to-end tests

Use a disposable test account and a real Android device or supported emulator with Google Play services. Test each state separately:

1. **Permission:** fresh install → sign in → accept notification permission; confirm a token row appears.
2. **Foreground general notification:** keep app open and insert a test row in `public.notifications` for the test account using Supabase SQL Editor. Confirm a local notification appears; tap it and confirm the internal route opens.
3. **Background general notification:** send the same test row with app in background. Confirm Android displays it; tap and confirm the route opens.
4. **Terminated app:** swipe the app away (do not force-stop it from Android Settings), insert another test notification, tap the notification, and confirm the app opens at its route.
5. **Chat, both directions:** sign in as a candidate and recruiter on separate devices/accounts with an existing conversation; send one message each direction. Confirm only the recipient receives a push and each tap opens that recipient's Inbox. The push text is intentionally generic so message contents are not exposed on a lock screen.
6. **Token refresh / reinstall:** clear app data or reinstall, sign in, and verify a new token is registered; stale unregistered tokens are pruned by the Edge Function.
7. **Denied permission:** deny notifications and confirm the rest of the app still works. Grant permission later in Android settings and sign in/reopen again to check token registration.
8. **Multiple devices:** sign in to one account on two devices. A notification should reach each registered device; signing out one device should remove only that device's Android token.

When a test fails, check in order: Android permission and Google Play services; Firebase package/project match; `user_fcm_tokens`; Database Webhook delivery logs and custom header; Edge Function logs and configured secrets; Google Cloud FCM API and service-account permission; then Firebase/Android delivery diagnostics. `UNREGISTERED` tokens are removed. A missing token means registration did not finish, not that the webhook is broken.

For a SQL smoke test, replace the placeholder with your own authenticated test user's profile UUID and execute in the intended Supabase project's SQL Editor:

```sql
insert into public.notifications (user_id, type, title, body, action_route, payload)
values (
  '<TEST_USER_PROFILE_UUID>'::uuid,
  'fcm_smoke_test',
  'NaukriNext test notification',
  'FCM delivery test',
  '/seeker/inbox',
  '{}'::jsonb
);
```

This test inserts a real notification row and may send a push to every device registered to that test account. Do not run it for another user's ID.

## 10. What is and is not supported by this configuration

- **Supported by this setup:** FCM push for each inserted `public.notifications` row; existing application/status, invitation, followed-job, profile-view, and other features push when their server code inserts such a row; chat messages push after the new migration; multiple registered Android devices; foreground local-notification display; background/terminated Android notification display; route-on-tap.
- **Not automatic:** arbitrary database changes that do not insert a notification row; web push (web token registration is intentionally skipped); an email/SMS notification; Firebase Authentication; and notifications on a device with app notifications disabled, no Google Play services, no network, or an invalid/unregistered token.
- **iOS:** the Flutter code recognizes iOS, but a working iOS setup also needs the iOS app registered in Firebase, `GoogleService-Info.plist`, APNs authentication key/certificate configured in Firebase, iOS push/background capabilities and provisioning, and a real-device test. This workspace has not been verified for those iOS Firebase prerequisites. Follow a separate iOS checklist before claiming iOS push works.

## 11. Troubleshooting

| Symptom | Likely checks |
| --- | --- |
| No token row after sign-in | Missing/wrong `google-services.json`; Firebase app package mismatch; Google Play services unavailable; migration `202612080002` not applied; inspect Flutter debug output for `NaukriNext FCM registration unavailable`. On Android, a token may still register when notification display permission is denied; denied permission generally prevents visible notifications rather than proving token registration failed. |
| Token row exists, no webhook delivery | Confirm a new row was inserted into `public.notifications` (not merely an update); webhook is enabled on the correct database/schema/table/event; inspect Database Webhook logs. |
| Webhook returns 401/403 | Deploy with `--no-verify-jwt`; confirm function URL and exact `x-webhook-secret` header value match `FCM_WEBHOOK_SECRET`. Do not expose the secret. |
| Edge function says secrets are missing | Add all three Firebase service-account secrets and `FCM_WEBHOOK_SECRET` to the correct Supabase project's Edge Function secrets; redeploy/retry if needed. |
| FCM returns `PERMISSION_DENIED` | Enable FCM HTTP v1 API and grant the service account permission to send FCM messages in the same Google Cloud project. |
| FCM returns `UNREGISTERED` | The token is no longer valid; the function removes that token row. Reopen/sign in on the device to register a fresh token. |
| Push arrives only when app is closed | Expected unless foreground local-notification permission/channel setup works; verify Android channel **NaukriNext alerts** is enabled in system settings. |
| Push appears but opens the wrong page | Inspect the notification row's `action_route`; only internal `/seeker/...` and `/recruiter/...` paths are accepted. Chat routes are generated by the migration. |
| Push is delayed or missing on force-stopped app | Android may defer FCM after a force-stop until the user opens the app again. Test by backgrounding/swiping away, not force-stopping. Check battery/data restrictions. |

## 12. Security checklist

- Firebase service-account private key and `FCM_WEBHOOK_SECRET` exist only in Supabase Edge Function secrets/password manager.
- Never put a Firebase service-account JSON, private key, Supabase service-role key, or webhook secret in Flutter, source control, build arguments, client-visible Vercel variables, or screenshots.
- Use a dedicated least-privilege service account, rotate/revoke compromised keys, and rotate the webhook secret in both Supabase secret storage and webhook configuration together.
- Keep `user_fcm_tokens` RLS enabled and inspect policies before production.
- Use real personal devices only with test accounts during validation; notification text can be visible on a locked screen.
- Review Edge Function and Database Webhook logs for failures without logging raw FCM tokens or secrets.
