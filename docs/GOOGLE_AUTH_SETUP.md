# Google sign-in setup — NaukriNext

This guide covers **Google OAuth through Supabase Auth**. Google sign-in is currently available on web and temporarily disabled in the Android app; Android users should use email/password sign-in. The intended production domain is `naukrinext.in`; it must be attached to the Vercel project and its DNS configured before the URLs below will work. This does not configure Firebase Authentication, and Firebase Cloud Messaging (FCM) is a separate feature. No service-account key belongs in this OAuth setup.

## Why you saw `403: org_internal`

Google returned the error before Supabase could finish signing the user in. `org_internal` means the Google OAuth consent configuration is restricted to users inside the Google Workspace organization that owns the OAuth project. The account shown in the error, `ramchait2technologies@gmail.com`, is a consumer Gmail account, so it is outside that organization.

This is not an Android SHA-fingerprint issue, a Flutter bug, a Supabase password issue, or an FCM/Firebase Auth issue. The Google Cloud OAuth **Audience / User type** must allow external users. If your Google Workspace organization policy locks OAuth apps to internal use, an organization administrator must change the policy or host the OAuth project in an organization/project where an External audience is permitted. App code cannot override `org_internal`.

## Architecture used by this repository

The app calls Supabase Auth `signInWithOAuth(OAuthProvider.google)`. Supabase redirects the user to Google and handles Google's OAuth callback server-side. After Supabase establishes the session:

- **Web:** Supabase redirects back to the current web origin at `/login-callback` (intended production: `https://naukrinext.in/login-callback`). The Flutter router and Supabase client process the callback, restore the session, and route the user according to their account role.
- **Android:** Google sign-in is temporarily disabled in the app. The manifest retains `com.rct.naukrinext://login-callback` for a possible future re-enable; Android users should use email/password meanwhile.

The web flow uses one **Google OAuth Web application client ID and client secret** in the Supabase Google provider. Do not mix this flow with native `google_sign_in` or Firebase Authentication. For this architecture, Google does not need a separate Android OAuth client or Android SHA fingerprint merely to sign in through Supabase's hosted OAuth flow.

## Values for this deployment

Confirm these values against the project you intend to use before saving console settings:

| Setting | Value |
| --- | --- |
| Android application ID | `com.rct.naukrinext` |
| Supabase project reference | `vcbytyappxbhekqmramg` |
| Supabase project URL | `https://vcbytyappxbhekqmramg.supabase.co` |
| Google OAuth callback (register this in Google Cloud) | `https://vcbytyappxbhekqmramg.supabase.co/auth/v1/callback` |
| Intended production web origin | `https://naukrinext.in` |
| Production web callback (allow in Supabase) | `https://naukrinext.in/login-callback` |
| Android callback (future use; currently disabled) | `com.rct.naukrinext://login-callback` |
| Local web callback (allow in Supabase when developing) | `http://localhost:PORT/login-callback` using the port printed by `flutter run -d chrome` |

## Part A — Fix Google Cloud OAuth audience and branding

1. Sign in to [Google Cloud Console](https://console.cloud.google.com/) using an account that can administer the OAuth project. Make sure the project selected is the project that owns the OAuth client currently named **NAUKRINEXTA** (or the project whose client ID is configured in Supabase).
2. Open **Google Auth Platform → Audience**. In older Console layouts this is under **APIs & Services → OAuth consent screen**.
3. Set the audience/user type to **External**. Internal means users must belong to the owning Workspace organization and explains the `org_internal` error.
4. If the audience selector is locked, contact the Google Workspace/Cloud organization administrator. Ask them to allow an External OAuth audience or create/use a Cloud project where an External audience is permitted. Do not attempt to work around an organization policy with client-side code.
5. While testing, if the app remains in **Testing** publishing status, add every tester's exact Google account under **Test users**. Testing-mode user limits apply. A tester not on that list can be blocked even after changing the audience to External.
6. For real public use, change the app to **In production** / publish it. External + Testing is a temporary tester setup, not an unrestricted public launch. Depending on the requested OAuth scopes and Google's current requirements, Google may require brand verification or additional review before broad use. This app should request only the basic identity scopes needed by Supabase (`openid`, `email`, and `profile`); do not request Gmail, Drive, Calendar, or other sensitive scopes for sign-in.
7. Complete the app branding fields truthfully: app name (for example **NaukriNext**), support email, developer contact email, authorized domain `naukrinext.in`, and links to the intended [privacy policy](https://naukrinext.in/privacy-policy.html) and [account deletion page](https://naukrinext.in/delete-account.html), after the domain is live.
8. Verify ownership of `naukrinext.in` through Google Search Console if Google's console asks for domain ownership.

> Do not make the app Internal just because the Cloud project is inside an organization if you need consumer Gmail users. The intended audience and Workspace policy must permit those users.

## Part B — Create the OAuth client used by Supabase

1. In the same Google Cloud project, open **Google Auth Platform → Clients** (or **APIs & Services → Credentials**) and create an **OAuth client ID** of type **Web application**.
2. Give it a clear name such as `NaukriNext Supabase OAuth`.
3. Under **Authorized redirect URIs**, add this exact URL (replace the project reference only if using a different Supabase project):
   `https://vcbytyappxbhekqmramg.supabase.co/auth/v1/callback`
4. Save and copy the **Client ID** and **Client secret**. Treat the secret as confidential; do not put it in Flutter, Git, Vercel client-side environment variables, screenshots, or chat.
5. The app does not directly invoke Google's JavaScript SDK; it sends the browser to Supabase's hosted OAuth flow. Therefore the essential Google client setting is the Supabase callback URI above. Do not register the website callback as Google's redirect URI: Google returns to Supabase first. The website callback is configured in Supabase in Part C.

## Part C — Configure Supabase Auth

1. Open the Supabase project whose URL is `https://vcbytyappxbhekqmramg.supabase.co`.
2. Go to **Authentication → Sign In / Providers → Google** (Dashboard wording may vary).
3. Enable Google and paste the Web application's **Client ID** and **Client secret** from Part B. Save.
4. Go to **Authentication → URL Configuration**:
   - Set **Site URL** to `https://naukrinext.in` once the domain is connected to Vercel.
   - Add `https://naukrinext.in/login-callback` to the **Redirect URLs** allowlist.
   - The Android deep link `com.rct.naukrinext://login-callback` is only needed if Android Google sign-in is re-enabled.
   - For local Flutter web development, add the exact callback printed by your local origin, such as `http://localhost:54321/login-callback`. If the development port changes, add the current port. Use narrowly scoped entries; do not add an unrestricted wildcard unless your team deliberately needs it.
5. Save changes. Supabase only redirects to an allowed URL; a missing callback typically produces a Supabase redirect-URL error after Google authentication, which is different from the current `org_internal` response.

## Part D — Android status

Google sign-in is currently disabled on Android. The Android manifest retains the custom URL scheme `com.rct.naukrinext` and host `login-callback` for possible future use. The Android package/application ID is `com.rct.naukrinext`; users currently sign in with email and password.

For this Supabase-hosted OAuth flow, an Android OAuth client ID and SHA-1/SHA-256 fingerprint are not needed to fix `org_internal`. Those fingerprints are relevant to other Android integrations such as native Google Sign-In, certain Google APIs, and app signing checks. Do not create a second native Google sign-in flow as a workaround; that would require separate client code and token validation.

## Part E — Verify web callback wiring

The web client requests a redirect to the current origin's `/login-callback` path. For production, `https://naukrinext.in/login-callback` must exactly match the Supabase allowlist entry. On local web development, add the actual `http://localhost:<port>/login-callback` callback to Supabase before testing.

The callback page is handled by the Flutter GoRouter and Supabase Flutter Auth client. Do not strip query parameters or add a server rewrite that redirects `/login-callback` somewhere outside the Flutter app. Vercel's SPA fallback should serve `index.html` for that route.

## End-to-end test checklist

Test the two platforms separately, with an account that is not in the Cloud organization's Workspace domain:

### Web

1. Confirm Google OAuth audience is External and the account is in Test users if publishing status is still Testing.
2. Open `https://naukrinext.in/auth` in a private/incognito browser window after the domain is connected and serving the web app.
3. Select **Sign in with Google** and choose the consumer Gmail account.
4. Confirm the Google page no longer shows `403: org_internal` and returns to `https://naukrinext.in/login-callback`.
5. Confirm NaukriNext restores the signed-in session and routes to the seeker or recruiter workspace. For a first sign-in, complete seeker onboarding as requested by the app.

### Android

1. Install a current Android build with the package ID `com.rct.naukrinext`.
2. Confirm the Google sign-in button is absent and email/password sign-in works.
3. If Google sign-in is re-enabled later, test the Android callback `com.rct.naukrinext://login-callback` and allowlist it in Supabase first.

### Confirm account creation and role

- A Google sign-in can create a Supabase user on first use if the Supabase provider is enabled. Confirm the account in **Supabase → Authentication → Users**.
- The current Google sign-in button is a seeker sign-in path; recruiter self-registration through Google is intentionally blocked in the UI and requires the official company-email flow.
- Verify both first-time sign-up and subsequent sign-in. Do not use a production administrator account for initial tests.

## Troubleshooting

| Error / symptom | Meaning and fix |
| --- | --- |
| `403: org_internal` | Google OAuth audience is Internal or organization policy enforces internal-only apps. Switch audience to External, add the account to Test users while Testing, or ask the Workspace/Cloud administrator to permit external access. This cannot be fixed in Flutter or Supabase redirect settings. |
| `access_denied` / user not authorized while app is Testing | Audience may be External, but the account is not listed as a Test user. Add the exact Google account or publish after required review. |
| `redirect_uri_mismatch` on Google's page | The **Authorized redirect URI on the Google Web OAuth client** must exactly match `https://<supabase-project-ref>.supabase.co/auth/v1/callback`. Do not substitute the Vercel callback here. |
| Google succeeds, then Supabase says redirect URL is not allowed | Add the final platform callback to Supabase Authentication → URL Configuration: web `/login-callback` or Android custom scheme. |
| Browser returns to web but app appears signed out | Confirm the callback remains on the same origin that started OAuth (important for PKCE storage), the `/login-callback` path is served by Flutter, `detectSessionInUri` has not been disabled, and the production origin is in Supabase Redirect URLs. Clear stale site data and retry. |
| Android browser stays open / app does not resume | Verify the manifest scheme/host and Supabase allowed URL exactly match `com.rct.naukrinext://login-callback`; reinstall the current package after manifest changes. |
| `provider is not enabled` or Google provider error | Enable Google in the correct Supabase project's Auth providers and ensure the client ID/secret are from the same Google Cloud project as the callback. |
| Only company Workspace users can sign in | The OAuth audience is still Internal, or Workspace administrator policy restricts external OAuth apps. |
| Google says app is unverified | This is an OAuth consent/verification state, distinct from `org_internal`. Check the External audience, requested scopes, branding, publishing status, and verification requirements in Google Auth Platform. |

## Security and operational notes

- Supabase uses the Google client secret server-side. Never embed it in Flutter or commit it.
- `SUPABASE_PUBLISHABLE_KEY` is a client key and is not the same as the Supabase `service_role` secret. Never ship `service_role` in the app.
- Keep requested Google scopes to basic identity unless a separately reviewed feature genuinely requires more.
- If you rotate the Google client secret, update the Google provider settings in the same Supabase project and retest web sign-in.
- Google Auth consent and Supabase Site URL/redirect allowlists must agree for web sign-in. Android Google sign-in remains disabled for now.

## Branding verification fixes

Google may reject an OAuth app when its console brand and public website disagree. Complete these items in Google Auth Platform after updating the repository site:

### Configure the intended custom domain

The target production domain is `naukrinext.in`. DNS resolves and HTTPS responds, but currently serves a generic `/lander` page instead of the NaukriNext app. Treat these as intended production URLs until the domain is pointed to the Vercel project:

1. Add `naukrinext.in` to the Vercel project and apply Vercel's required DNS records at the domain registrar.
2. Wait for Vercel to confirm the domain and HTTPS certificate are active.
3. Verify `naukrinext.in` in Google Search Console if required for OAuth branding.
4. Set the public homepage to `https://naukrinext.in/`, privacy policy to `https://naukrinext.in/privacy-policy.html`, terms to `https://naukrinext.in/terms-of-service.html`, and account deletion to `https://naukrinext.in/delete-account.html`.
5. Set the Supabase Site URL and web callback to the same domain as described in Part C.

Set the OAuth app name to **NaukriNext**, support/developer email to `ramchait2technologies@gmail.com`, and ensure the public pages use consistent branding. Do not submit a domain as live or verified until Vercel, DNS, HTTPS, and any required Search Console verification are complete.

The `org_internal` issue and the branding issues are separate. Changing the public web page cannot change Google Workspace audience policy. Likewise, setting the OAuth app name to NaukriNext cannot prove domain ownership; complete domain verification in Google Console/Search Console.

## Current repository observation

The web OAuth code uses Supabase `signInWithOAuth`; Android Google sign-in is temporarily disabled, though its custom callback intent filter remains. The `org_internal` failure strongly points to Google Cloud OAuth audience/Workspace policy, which must be changed in the Google Cloud/Workspace console. The app code cannot change that audience. Verify the console project/client ID actually entered in Supabase before testing again.
