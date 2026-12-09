# Google Play Store Launch & Submission Guide — NaukriNext (`com.rct.naukrinext`)

Use this file as a **field-by-field answer sheet** when creating and submitting **NaukriNext** in [Google Play Console](https://play.google.com/console).

---

## 0. Before You Open Play Console

1. **Host Privacy & Account Deletion Pages on HTTPS**
   - [privacy-policy.html](file:///C:/SIVA%20FILES/NaukriNext/docs/privacy-policy.html), [PRIVACY_POLICY.md](file:///C:/SIVA%20FILES/NaukriNext/docs/PRIVACY_POLICY.md), and [delete-account.html](file:///C:/SIVA%20FILES/NaukriNext/docs/delete-account.html) are already updated with your official contact details:
     - **Support & Grievance Email:** `ramchait2technologies@gmail.com`
     - **Official Phone:** `+91 94413 08275`
     - **Developer / Entity:** `RCT`
   - Deploy `docs/privacy-policy.html` and `docs/delete-account.html` to HTTPS hosting (e.g., GitHub Pages, Cloudflare Pages, Vercel, Netlify, or your domain).
   - Intended production URLs (only after `naukrinext.in` is configured and serving the pages):
     - Privacy Policy URL: `https://naukrinext.in/privacy-policy.html`
     - Delete Account URL: `https://naukrinext.in/delete-account.html`

2. **Generate Upload Keystore & Configure Signing**
   ```powershell
   keytool -genkey -v -keystore android\upload-keystore.jks -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Copy `android/key.properties.example` to `android/key.properties` and enter your real passwords (`android/key.properties` and `*.jks` are ignored by `.gitignore` — **never commit them** and back up `upload-keystore.jks` + passwords safely).

3. **Add Firebase & Google Auth Config (See [FIREBASE_AND_GOOGLE_AUTH_SETUP.md](file:///C:/SIVA%20FILES/NaukriNext/docs/FIREBASE_AND_GOOGLE_AUTH_SETUP.md))**
   - Place `google-services.json` into `android/app/google-services.json` (Android build applies the plugin automatically when the file exists).
   - Enable **Leaked Password Protection (HaveIBeenPwned)** in Supabase Dashboard -> Authentication -> Providers / Security.

4. **Verify the Android build toolchain**
   - Install Android SDK Platform 37 and use JDK 21. AGP 9.3.1's release lint requires Java 21; JDK 17 can fail with `NoSuchMethodError: java.util.List.removeLast()`.
   - If Flutter selects another JDK, configure the JDK 21 installation folder and verify it:
     ```powershell
     flutter config --jdk-dir="C:\path\to\jdk-21"
     flutter doctor -v
     ```
   - The app compiles against SDK 37; its target SDK remains controlled by the Flutter configuration.

5. **Build Production Android App Bundle (`.aab`) with Obfuscation Symbols**
   ```powershell
   flutter build appbundle --release `
     --dart-define=SUPABASE_URL=https://vcbytyappxbhekqmramg.supabase.co `
     --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY `
     --obfuscate --split-debug-info=build\debug-info
   ```
   - Upload artifact: `build\app\outputs\bundle\release\app-release.aab`
   - Optional R8 mapping file (recommended in Play Console App Bundle Explorer so crashes are deobfuscated): `build\app\outputs\mapping\release\mapping.txt`
   - Also keep `build\debug-info\*.symbols` to upload native debug symbols if prompted.

---

## 1. Create App Screen (Play Console)

| Play Console Field | Exact Value to Enter |
|---|---|
| **App name** | `NaukriNext` *(or `NaukriNext: Jobs & Recruiter ATS` — max 30 characters)* |
| **Default language** | `English (United States) – en-US` or `English (India) – en-IN` |
| **App or game** | `App` |
| **Free or paid** | `Free` *(cannot be changed to Paid after publishing)* |
| **Declarations** | Check **Developer Program Policies** and **US export laws** |
| **Package name (set from `.aab`)** | `com.rct.naukrinext` *(verified automatically on first AAB upload — permanent!)* |

---

## 2. Main Store Listing

| Field | Limit | Suggested Exact Entry |
|---|---|---|
| **App name** | 30 chars | `NaukriNext` |
| **Short description** | 80 chars | `Career portal, smart job matching, ATS hiring & verified recruiter chat.` *(72 chars)* |
| **Full description** | 4000 chars | Copy below: |

```text
NaukriNext is an all-in-one career and hiring platform connecting verified employers and job seekers across India and beyond.

FOR JOB SEEKERS:
• Smart Job Discovery & Filters: Search roles by skill, city, work mode (Remote / Hybrid / On-site), salary range, and experience.
• ATS Resume Match & Career Profile: Build a complete career profile (experience, education, projects, certifications, PDF resume, and privacy shield) and track live application stages from Applied to Interview & Offer Vault.
• Privacy Shield Control: Toggle visibility, Incognito Mode, and Blocked Companies to prevent unwanted employer discovery.
• Direct Recruiter Inbox & Job Alerts: Chat directly with verified recruiters, attend Walk-In QR drives, explore salary benchmarks, and practice mock interview questions.

FOR RECRUITERS & EMPLOYERS:
• Verified Employer Workspaces: Complete company KYC verification and publish jobs with custom screening questions.
• Full ATS Pipeline: Review scored candidates, schedule video/on-site interviews, submit hiring scorecards, release digital offers, and chat directly with applicants.
• Resdex Talent Search & Talent Pools: Discover matching talent, manage vendor partners, and run QR walk-in drives.

SAFE & SECURE BY DESIGN:
• HTTPS/TLS encrypted transport, strict server-side access controls, scam/fraud reporting, and instant in-app account & data deletion.
```

### Store Listing Categorization & Contact Details

| Field | Exact Value |
|---|---|
| **App category** | `Business` *(best fit for job portals / recruitment tools)* |
| **Tags** | `Job search`, `Business`, `Productivity`, `Career`, `Networking` *(choose available Play tags)* |
| **Email** | `ramchait2technologies@gmail.com` *(publicly shown on Play Store)* |
| **Phone number** | `+91 94413 08275` |
| **Website** | `https://naukrinext.in` *(once DNS and Vercel domain assignment are complete)* |
| **App icon** | `512 x 512 px` PNG (32-bit, max 1024 KB, no alpha transparency edge issues) |
| **Feature graphic** | `1024 x 500 px` PNG/JPEG |
| **Phone screenshots** | `2 to 8` screenshots (16:9 or 9:16, min 320 px, recommended `1080 x 1920 px`) showing: (1) Job Search, (2) Job Detail + ATS Match, (3) Seeker Profile, (4) Applications Tracker, (5) Recruiter ATS Pipeline |
| **7-inch & 10-inch Tablet screenshots** | Recommended (add at least 2 landscape tablet screenshots so Play Store classifies the app well on tablets/foldables) |

---

## 3. App Content (Policy Declarations — Every Card!)

Open **Monitor and improve -> Policy and programs -> App content** and complete all declarations below:

### A. Privacy Policy
- **Privacy policy URL:** `https://naukrinext.in/privacy-policy.html` *(after the domain is live)*

### B. App Access
> **CRITICAL:** Because NaukriNext has sign-in walls for Seeker Profiles, Applications, and Recruiter ATS, **you MUST select "All or some functionality is restricted"** and provide a real working reviewer test account! Otherwise Google Play reviewers will reject the app under *Broken / Login-walled Functionality*.

1. Select: **`All or some functionality is restricted`**
2. Click **Add new instructions** (`Seeker Demo Reviewer`):
   - **Instruction name:** `Job Seeker Reviewer Account`
   - **Username / Email:** Create a real confirmed user in Supabase Auth and complete its Seeker onboarding once before submitting!
   - **Password:** `<STRONG_REVIEW_PASSWORD>`
   - **Any other instructions:**
     `On Android, sign in on the Login screen with the email and password above (or tap "Browse Jobs as Guest" first, then Sign In). Google sign-in is currently disabled in the Android app. Do NOT modify/delete the reviewer account until review completes.`
3. *(Recommended)* Add a second instruction (`Recruiter Reviewer Account`) or explain how reviewers can test Recruiter flows with a pre-verified demo organization in Supabase (`kyc_status = 'verified'`).

### C. Ads
- Question: *Does your app contain ads?* -> **`No, my app does not contain ads`**

### D. Content Rating (IARC Questionnaire)
- **Email address:** `ramchait2technologies@gmail.com`
- **Category:** **`Social & Communication`** *(or `Utility, Productivity, Communication, or Other` -> then indicate UGC/chat)*
- Answer the questionnaire honestly:
  - **User-generated content / public posts / messaging?** -> **`Yes`** *(Direct recruiter-seeker inbox + career feed + company reviews; highlight anti-scam reporting & admin moderation)*
  - **Shares user personal info with third parties?** -> **`Yes`** *(Employers/recruiters view profiles/applications only when candidate applies or opts into discovery)*
  - **Shares precise physical location?** -> **`No`** *(City text only; no GPS permission requested)*
  - **In-app purchases / digital goods?** -> **`No`** *(unless you enable paid plans via Google Play Billing — see Section 4 warning below)*
  - **Violence / Sexual / Profanity / Gambling / Controlled Substances?** -> **`No`** to all
- Expected IARC rating: **PEGI 3 / Everyone** or **PEGI 12 / Teen** (due to user-to-user messaging/UGC).

### E. Target Audience and Content
- **Target age groups:** Select **`18 and over` ONLY**. *(Never check Under 13 or 13–15 for a job/recruitment portal, or Families Policy applies and blocks features!)*
- **Appeal to children:** **`No`**

### F. News Apps
- *Is your app a news app?* -> **`No`**

### G. COVID-19 Contact Tracing and Status Apps
- *Is your app a COVID-19 contact tracing or status app?* -> **`No`**

### H. Government Apps
- *Is your app developed by or on behalf of a government entity?* -> **`No`**

### I. Financial Features
- Declare **`My app doesn't provide any financial features`** *(NaukriNext stores self-reported CTC/offer numbers as career profile/offer text; it does not provide loans, banking, crypto, trading, or payment processing inside the Android app).*

### J. Health Apps
- *Does your app provide any health features?* -> **`No`**

---

## 4. Data Safety Form (Exact Answers Matrix)

Open **App content -> Data safety**:

### Overview Questions
1. **Does your app collect or share any of the required user data types?** -> **`Yes`**
2. **Is all of the user data collected by your app encrypted in transit?** -> **`Yes`** *(HTTPS/TLS only; `usesCleartextTraffic="false"`)*
3. **Do you provide a way for users to request that their data is deleted?**
   - **Account creation method supported?** -> **`Yes`** (Email/Password on Android; Google OAuth is currently available on web only)
   - **In-app deletion path:** **`Yes`** (*Profile -> Privacy Shield -> Delete Account* and *Account Menu -> Delete Account*)
   - **Delete account URL:** `https://naukrinext.in/delete-account.html` *(after the domain is live)*
   - **Data deletion options:** Check **`Allow users to delete both their account and their associated data in-app`** AND **`Provide a web link resource for users to request deletion`**
4. **Independent Security Review (MASA badge):** `No` (unless you pay an authorized lab for MASA verification)

### Data Types to Check (Collected and/or Shared)

> In Google Play's definition:
> - **Collected** = transmitted off-device to your backend (Supabase / Google Auth / Firebase).
> - **Shared** = transferred to third parties (e.g., candidate applications/resumes shown to external verified Employer organizations).

| Play Console Data Type | Collect? | Share? | Ephemeral? | Required or Optional? | Purposes |
|---|---|---|---|---|---|
| **Personal info -> Name** | Yes | Yes *(when applying / profile visible)* | No | Required | App functionality, Account management |
| **Personal info -> Email address** | Yes | No *(unless user contacts/applies where recruiter needs contact)* -> safer to declare **Yes** if visible to hiring org on application | No | Required | App functionality, Account management, Fraud prevention & compliance |
| **Personal info -> Phone number** | Yes | Conditional *(Recruiters only see candidate phone when unlocked/applied)* -> declare **Yes** | No | Optional | App functionality, Fraud prevention & compliance |
| **Personal info -> User IDs** | Yes | No | No | Required | App functionality, Account management |
| **Personal info -> Other info** *(headline, skills, education, work history, company details)* | Yes | Yes *(shared with employers upon application / Resdex visibility)* | No | Optional / User-provided | App functionality |
| **Financial info -> Other financial info** *(optional current/expected CTC & offer breakdown)* | Yes | Yes *(only with employer/candidate in application/offer)* | No | Optional | App functionality |
| **Messages -> Other in-app messages** *(Recruiter-Seeker inbox chat & feed posts)* | Yes | Yes *(to message recipient / public feed)* | No | Optional | App functionality, Fraud prevention & moderation |
| **Photos and videos -> Photos** *(Profile avatar & company logo)* | Yes | Yes *(displayed on profile/company page)* | No | Optional | App functionality |
| **Photos and videos -> Videos** *(Optional intro video)* | Yes | Yes *(visible to recruiters if uploaded)* | No | Optional | App functionality |
| **Files and docs -> Files and docs** *(PDF Resume & Employer KYC doc)* | Yes | Yes *(Resumes shared with employer applied to / KYC verified by admin)* | No | Optional | App functionality, Fraud prevention & compliance |
| **App activity -> In-app search history & UGC** *(saved job alerts, reviews, interview experiences)* | Yes | No *(reviews/feed posts are UGC -> Yes if public)* | No | Optional | App functionality, Personalization *(job recommendations)* |
| **Device or other IDs -> Device or other IDs** *(FCM Push Token)* | Yes | No | No | Optional *(if notifications enabled)* | App functionality *(push alerts)* |

> **Never check Advertising or Analytics for third parties** unless you actually integrate an ad/analytics SDK. None are present in `pubspec.yaml`.

---

## 5. Monetization / Google Play Billing Policy Check

- In the Supabase database, employer billing plans (`billing_plans`, `resdex_credits`) exist for B2B employer quotas.
- **Important Google Play Policy Rule:**
  - If users purchase digital goods/credits/subscriptions *inside* the Android app on Google Play, **Google Play Billing** is mandatory unless the transaction falls under a specific Play exemption (e.g., B2B enterprise invoicing strictly external to the app without any in-app checkout button/link).
  - Currently, there is **no third-party payment gateway inside the Flutter app** (ensure you do NOT add Razorpay/Stripe/UPI checkout buttons for digital job credits inside the Play Store APK without Play Billing!).

---

## 6. Release Track Strategy (First Launch)

1. **Google Play Console Personal Account Requirement (if registered after Nov 2023):**
   - Personal developer accounts must run a **Closed Testing** track with at least **12 opted-in testers continuously for 14 days** before Production access unlocks. (Organization accounts with D-U-N-S skip the 12-tester requirement.)
2. **Recommended Rollout Order:**
   - **Internal testing** -> verify release `.aab` downloaded directly from Play Store (proves Play App Signing key + SHA-256 works with Google Auth + FCM!).
   - **Closed testing** -> 12+ testers (Seekers + Recruiters) + run automated exploratory tests via `.github/workflows/mobile-agent-testers.yml`.
   - **Production** -> staged rollout (`10% -> 25% -> 50% -> 100%`) while monitoring **Android Vitals** (Crash rate < 1.09%, ANR rate < 0.47%).
