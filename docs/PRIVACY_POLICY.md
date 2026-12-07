# Privacy Policy — NaukriNext (`com.rct.naukrinext`)

- **Application Name:** NaukriNext
- **Android Package ID:** `com.rct.naukrinext`
- **Developer / Data Fiduciary:** RCT *(replace with your legal entity name)*
- **Support & Grievance Email:** `support@YOUR-DOMAIN.com` *(replace before publishing)*
- **Effective Date / Last Updated:** December 7, 2026

> Host [privacy-policy.html](file:///c:/Users/ASUS/OneDrive/Desktop/SIVA%20FILES/NaukriNext/docs/privacy-policy.html) and [delete-account.html](file:///c:/Users/ASUS/OneDrive/Desktop/SIVA%20FILES/NaukriNext/docs/delete-account.html) over **HTTPS** on your website/GitHub Pages/Cloudflare Pages before entering those URLs in Google Play Console.

## 1. Eligibility (18+)
NaukriNext is an employment and recruitment platform designed exclusively for adults aged **18 years and older**. We do not knowingly collect data from children under 13.

## 2. Information We Collect
1. **Account & Identity Data:** Full name, email address, phone number, role (`seeker` / `recruiter`), and authentication metadata (Email/Password or Google Sign-In).
2. **Candidate Career Profile:** Headline, bio, city, relocation preferences, skills, experience, education, certifications, notice period, compensation preferences, and Privacy Shield settings.
3. **User-Uploaded Files & Media:** Avatars, PDF resumes, optional intro videos, company logos, and employer KYC verification documents (accessed only via explicit user file/photo picker actions).
4. **Hiring & Community Interactions:** Job applications, screening answers, interviews, offers, recruiter-candidate messages, saved job alerts, and career feed posts/comments.
5. **Employer & Organization Data:** Company metadata, posted jobs, reviews, and KYC status.
6. **Device Push Tokens:** Firebase Cloud Messaging (FCM) device token, platform (`android`/`ios`/`web`), and app version stored in `user_fcm_tokens` when push notifications are enabled.
7. **Safety & Moderation Logs:** Fraud/scam reports and employer blocklists.

## 3. Permissions
- `INTERNET` — Encrypted HTTPS/TLS communication with backend APIs.
- `POST_NOTIFICATIONS` (optional, Android 13+) — Real-time job, interview, offer, and message push alerts.
- System File / Photo Picker — Invoked only on user tap for resume/avatar/KYC uploads; no background storage scanning.

## 4. Data Sharing & Third-Party Processors
- **Verified Employers / Recruiters:** View candidate profiles/resumes only when you apply or enable profile discovery (subject to Privacy Shield Incognito Mode and Blocked Companies).
- **Supabase, Inc.:** Postgres database, Auth, Storage, Realtime, and Edge Functions (`ap-northeast-1`).
- **Google LLC:** Google OAuth Sign-In (if selected by user) and Firebase Cloud Messaging (push delivery).
- **No Advertising SDKs & No Data Selling:** NaukriNext contains no third-party ad networks and does not sell personal data.

## 5. Security Controls
- TLS/HTTPS enforced (`usesCleartextTraffic="false"`).
- Android auto cloud backup disabled (`allowBackup="false"`).
- Strict PostgreSQL Row-Level Security (RLS) + server-side column protection triggers.
- Private buckets (`resumes`, `profile-videos`) served only via short-lived signed URLs to authorized users.
- Sensitive fields redacted before local preference caching.

## 6. Data Retention & Account Deletion
- **In-App Deletion:** Available to Seekers and Recruiters via **Account Menu -> Delete Account** or **Profile -> Privacy Shield -> Delete Account** (executes the `delete-my-account` Edge Function).
- **Web Deletion Page:** Hosted alongside this policy at `delete-account.html`.
- Deletion permanently removes authentication credentials, profile rows, resumes, uploaded media in storage buckets, and FCM device tokens.
