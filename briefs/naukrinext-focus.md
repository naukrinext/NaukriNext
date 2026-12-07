# Mobile Agent Testers Focus Brief — NaukriNext (`com.rct.naukrinext`)

Use this focus brief with [`pierridotite/mobile-agent-testers`](https://github.com/pierridotite/mobile-agent-testers) (`agent-testers.yml`).

## Target Build
- **Package ID:** `com.rct.naukrinext`
- **APK path:** `build/app/outputs/flutter-apk/app-debug.apk`
- **Suggested Android build command for `agent-testers.yml`:**
  ```bash
  flutter build apk --debug --dart-define=SUPABASE_URL=https://vcbytyappxbhekqmramg.supabase.co --dart-define=SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY
  ```

## How to Run in `pierridotite/mobile-agent-testers`
From your local clone of `pierridotite/mobile-agent-testers` (after running `./setup.ps1` and copying this repo or building your APK):
```bash
gh workflow run agent-testers.yml \
  -f app_dir="." \
  -f app_id="com.rct.naukrinext" \
  -f brief="briefs/naukrinext-focus.md" \
  -f android_build="flutter pub get && flutter build apk --debug --dart-define=SUPABASE_URL=https://vcbytyappxbhekqmramg.supabase.co --dart-define=SUPABASE_ANON_KEY=\$SUPABASE_ANON_KEY" \
  -f apk_path="build/app/outputs/flutter-apk/app-debug.apk" \
  -f android_personas="anna,malik,raj,mei,elena" \
  -f ios_personas="none"
```

---

## Priority Exploratory Scenarios (Verify Zero Red Error Screens & Zero Overflow)

### 1. Seeker Profile Modal Save Regression (`_dependents.isEmpty` Guard)
- Navigate to **Seeker Profile**.
- Open **Work Experience -> Add Experience**, type company, role, dates, description, and tap **Save**.
- **Verify:** Dialog closes cleanly without a red Flutter error screen (`_dependents.isEmpty` / disposed `TextEditingController`), Snackbar confirms save, and new Experience card appears immediately.
- Repeat rapid open -> edit -> **Cancel** and open -> save -> **immediately tap another section** on:
  - Headline / Basic Info
  - Profile Summary
  - IT Skills
  - Education
  - Projects
  - Certifications & Languages
  - Desired Career Preferences & Privacy Shield

### 2. Guest Mode, Google Sign-In & Auth Redirects
- Launch cold and tap **Browse Jobs as Guest** (verify no crash or clipped button text at `1.3x` font scale).
- Open a Job Detail -> tap **Apply** or **Report Suspicious Job** -> verify redirect to Login screen.
- On Auth screen, verify **Continue with Google / Sign in with Google** button opens external OAuth cleanly without overlapping or clipped UI.

### 3. End-to-End Hiring & Messaging Flows
- **Job Seeker:** Search jobs with filters -> Open Job Detail -> Apply with screening answers -> Confirm stage shows in **Applications** -> Open Inbox & comment on a Career Feed post.
- **Recruiter:** Open Recruiter Dashboard -> ATS Pipeline -> Schedule Interview / Add Scorecard / Release Offer / Send NVite / Create Talent Pool -> Confirm modal dialogs close cleanly without red frames or stuck spinners.

### 4. Play Store Compliance & Account Deletion
- Open **Account Menu -> Delete Account** AND **Profile -> Privacy Shield -> Delete Account**.
- Verify clear confirmation modal renders properly (do **not** confirm deletion on shared demo reviewer accounts; test full confirmation only on throwaway accounts).

### 5. Layout, Accessibility & Security Checks
- Test on narrow phone viewport (`360dp` width) with large text scale (`1.3x`): check for `RenderFlex overflowed` banners in AppBar, bottom navigation, modal sheets, and chip rows.
- Confirm external links refuse non-HTTP(S) schemes and zero sensitive tokens or cleartext URLs leak in logs.
