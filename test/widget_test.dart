import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:naukrinext/app/router.dart';
import 'package:naukrinext/app/theme/breakpoints.dart';
import 'package:naukrinext/core/cache/local_cache.dart';
import 'package:naukrinext/core/providers/supabase_providers.dart';
import 'package:naukrinext/core/utils/formatters.dart';
import 'package:naukrinext/features/seeker/data/seeker_repository.dart';
import 'package:naukrinext/app/theme/naukri_theme.dart';
import 'package:naukrinext/features/seeker/pages/job_detail_page.dart';
import 'package:naukrinext/shared/models/job_models.dart';
import 'package:naukrinext/shared/models/resdex_models.dart';
import 'package:naukrinext/shared/models/user_models.dart';
import 'package:naukrinext/shared/widgets/naukri_pickers.dart';
import 'package:naukrinext/shared/widgets/naukri_skeletons.dart';
import 'package:naukrinext/shared/widgets/naukri_widgets.dart';
import 'package:naukrinext/shared/widgets/social_feed_widgets.dart';

class _GuestAuthController extends AuthController {
  @override
  AuthSessionState build() => const AuthSessionState(isLoading: false);
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._fixedState);
  final AuthSessionState _fixedState;

  @override
  AuthSessionState build() => _fixedState;
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  group('NaukriFormatters, Models & Breakpoints', () {
    test('INR salary range formats Lacs P.A. and Not Disclosed properly', () {
      expect(
        NaukriFormatters.formatSalaryRange(minAmount: 1800000, maxAmount: 2800000),
        '₹ 18-28 Lacs P.A.',
      );
      expect(
        NaukriFormatters.formatSalaryRange(minAmount: 1800000, maxAmount: 2800000, hideSalary: true),
        'Not Disclosed',
      );
      expect(NaukriFormatters.formatSingleCtcInr(12500000), '₹ 1.25 Cr');
      expect(NaukriFormatters.formatExperienceMonths(36, 72), '3-6 Yrs');
      expect(NaukriFormatters.formatNoticePeriod(15, serving: true), 'Serving Notice (15 d)');
    });

    test('In-hand salary estimator computes monthly breakdown under new tax regime', () {
      final res = NaukriFormatters.estimateMonthlyInHand(fixedCtc: 2400000, variableCtc: 300000, taxRegime: 'new');
      expect(res['monthly_gross'], 200000);
      expect((res['monthly_in_hand'] ?? 0) > 140000, isTrue);
      expect(res['total_ctc'], 2700000);
    });

    test('JobApplicationItem.fromMap resolves nested candidate_profiles.profiles.full_name and blind hiring mask', () {
      final regular = JobApplicationItem.fromMap({
        'id': 42,
        'job_id': 13,
        'candidate_id': 'u-1',
        'organization_id': 7,
        'jobs': {'title': 'flutter dev', 'blind_hiring': false},
        'organizations': {'name': 'arkio'},
        'candidate_profiles': {
          'headline': 'Flutter Engineer',
          'current_city_name': 'Bengaluru',
          'total_experience_months': 36,
          'notice_period_days': 30,
          'current_ctc_amount': 1800000,
          'profiles': {'full_name': 'Aarav Sharma'},
        },
        'match_score': 88,
        'stage': 'applied',
      });
      expect(regular.candidateName, 'Aarav Sharma');
      expect(regular.companyName, 'arkio');
      expect(regular.matchScore, 88);

      final blind = JobApplicationItem.fromMap({
        'id': 43,
        'job_id': 13,
        'candidate_id': 'u-2',
        'organization_id': 7,
        'jobs': {'title': 'flutter dev', 'blind_hiring': true},
        'organizations': {'name': 'arkio'},
        'candidate_profiles': {
          'profiles': {'full_name': 'Hidden Name'},
        },
      });
      expect(blind.candidateName, 'Candidate #43');
      expect(blind.blindHiring, isTrue);
    });

    test('Responsive Breakpoints resolve mobile, tablet, and desktop tiers cleanly', () {
      expect(Breakpoints.ofWidth(360), ScreenTier.mobile);
      expect(Breakpoints.ofWidth(390), ScreenTier.mobile);
      expect(Breakpoints.ofWidth(768), ScreenTier.tablet);
      expect(Breakpoints.ofWidth(1280), ScreenTier.desktop);
    });
  });

  group('Naukri Responsive Multi-Tier Widgets', () {
    testWidgets('NaukriPillSearchBar renders cleanly on narrow 360px mobile & triggers search', (tester) async {
      String capturedQ = '';
      _setViewport(tester, const Size(360, 740));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(14),
              child: NaukriPillSearchBar(
                initialQuery: 'Dart',
                onSearch: (q, exp, city) => capturedQ = q,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Search'));
      await tester.pump();
      expect(capturedQ, 'Dart');
    });

    testWidgets('NaukriPillSearchBar adapts to desktop 1280px and triggers onSearch callback', (tester) async {
      String capturedQ = '';
      String capturedCity = '';
      _setViewport(tester, const Size(1280, 800));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 960,
                child: NaukriPillSearchBar(
                  initialQuery: 'Flutter',
                  initialCity: 'Bengaluru',
                  onSearch: (q, exp, city) {
                    capturedQ = q;
                    capturedCity = city;
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Search'));
      await tester.pump();
      expect(capturedQ, 'Flutter');
      expect(capturedCity, 'Bengaluru');
    });

    testWidgets('NaukriJobCard renders badges, long cities, Save, and Apply with zero overflow on narrow 360px mobile', (tester) async {
      _setViewport(tester, const Size(360, 800));

      bool applied = false;
      bool savedTapped = false;
      final sampleJob = JobPosting(
        id: 101,
        slug: 'staff-flutter-bengaluru',
        organizationId: 1,
        companyName: 'Arkio Labs India Pvt Ltd',
        companyRating: 4.3,
        companyReviewsCount: 120,
        companyKycStatus: 'verified',
        jobType: 'hot_vacancy',
        title: 'Staff Flutter & Supabase Full Stack Architect',
        expMinMonths: 60,
        expMaxMonths: 108,
        salaryMin: 3500000,
        salaryMax: 5000000,
        cityNames: const ['Bengaluru', 'Hyderabad', 'Pune', 'Hybrid'],
        mustHaveSkills: const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL'],
        buyoutSupported: true,
        lastRecruiterActivityAt: DateTime.now().subtract(const Duration(hours: 2)),
        publishedAt: DateTime.now().subtract(const Duration(hours: 5)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: NaukriJobCard(
                job: sampleJob,
                onTap: () {},
                onSaveToggle: () => savedTapped = true,
                onQuickApply: () => applied = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Staff Flutter & Supabase Full Stack Architect'), findsOneWidget);
      expect(find.text('Hot Vacancy'), findsOneWidget);
      expect(find.text('Buyout OK'), findsOneWidget);

      await tester.tap(find.text('Save'));
      await tester.tap(find.text('Apply'));
      await tester.pump();
      expect(savedTapped, isTrue);
      expect(applied, isTrue);
    });

    testWidgets('JobDetailPanel renders cleanly on 360px mobile with zero layout overflow', (tester) async {
      _setViewport(tester, const Size(360, 800));

      final sampleJob = JobPosting(
        id: 13,
        slug: 'flutter-dev',
        organizationId: 7,
        companyName: 'arkio',
        companyKycStatus: 'pending',
        title: 'flutter dev',
        cityNames: const ['Bengaluru', 'Remote', 'Hyderabad', 'Pune'],
        mustHaveSkills: const ['Flutter', 'Dart', 'Supabase'],
        descriptionMd: 'Building responsive cross-platform Flutter apps with Supabase backend.',
        lastRecruiterActivityAt: DateTime.now(),
        publishedAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_GuestAuthController.new),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: JobDetailPanel(job: sampleJob),
              ),
            ),
          ),
        ),
      );

      expect(find.text('flutter dev'), findsOneWidget);
      expect(find.text('Apply Now'), findsOneWidget);
      expect(find.text('AI ATS Resume Diff'), findsOneWidget);
    });

    testWidgets('AdaptivePortalShell renders Mobile (360px), Tablet (768px), and Desktop (1280px) without overflow', (tester) async {
      final dests = const [
        AdaptiveNavDestination(label: 'Home', icon: LucideIcons.house, route: '/seeker/home'),
        AdaptiveNavDestination(label: 'Jobs', icon: LucideIcons.briefcase, route: '/seeker/search'),
        AdaptiveNavDestination(label: 'Applies', icon: LucideIcons.fileCheck, route: '/seeker/applications'),
        AdaptiveNavDestination(label: 'Inbox', icon: LucideIcons.messageSquare, route: '/seeker/inbox'),
        AdaptiveNavDestination(label: 'Companies', icon: LucideIcons.building2, route: '/seeker/companies'),
        AdaptiveNavDestination(label: 'Profile', icon: LucideIcons.user, route: '/seeker/profile'),
        AdaptiveNavDestination(label: 'Tools', icon: LucideIcons.sparkles, route: '/seeker/offers'),
      ];

      for (final size in const [Size(360, 800), Size(768, 1024), Size(1280, 800)]) {
        _setViewport(tester, size);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_GuestAuthController.new),
            ],
            child: MaterialApp(
              home: AdaptivePortalShell(
                portalName: 'JOB SEEKER',
                destinations: dests,
                currentRoute: '/seeker/home',
                showHeaderSearch: true,
                child: const Center(child: Text('Portal Content')),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Portal Content'), findsOneWidget);
      }
    });

    testWidgets('FeedPostCard renders long content, tags, linked job, and follow actions on 360px mobile without overflow', (tester) async {
      _setViewport(tester, const Size(360, 800));

      final samplePost = FeedPostItem.fromMap({
        'id': 91,
        'organization_id': 7,
        'author_id': 'rec-1',
        'job_id': 13,
        'post_type': 'walkin_update',
        'title': 'Mega Flutter & Backend Walk-In Drive This Saturday Across Bengaluru & Hyderabad Campuses',
        'body': 'Immediate joiners and 15-day notice engineers welcome. Bring updated resume and portfolio.',
        'tags': ['Flutter', 'Supabase', 'ImmediateJoiner', 'WalkInDrive'],
        'likes_count': 18,
        'comments_count': 4,
        'is_pinned': true,
        'author_name': 'Ananya Deshmukh',
        'author_designation': 'Principal Engineering Recruiter',
        'org_name': 'Arkio Cloud Systems India Pvt Ltd',
        'org_kyc_status': 'verified',
        'job_title': 'Senior Flutter Platform Architect',
        'is_liked': true,
        'is_following_author': false,
        'is_following_org': true,
        'created_at': DateTime.now().toIso8601String(),
      });

      final deepJob = JobPosting.fromMap({
        'id': 13,
        'slug': 'senior-flutter',
        'organization_id': 7,
        'title': 'Senior Flutter Platform Architect',
        'openings_count': 5,
        'auto_refresh_days': 7,
        'external_apply_url': 'https://careers.arkio.example/jobs/13',
        'education_reqs': ['B.Tech/B.E. in CS/IT', 'Any Postgraduate'],
        'walkin_details': {'venue': 'Bellandur Tech Park', 'start_date': '2026-12-12'},
      });

      expect(deepJob.openingsCount, 5);
      expect(deepJob.autoRefreshDays, 7);
      expect(deepJob.educationReqs, ['B.Tech/B.E. in CS/IT', 'Any Postgraduate']);
      expect(deepJob.walkinDetails['venue'], 'Bellandur Tech Park');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: FeedPostCard(
                post: samplePost,
                onLikeToggle: () {},
                onCommentTap: () {},
                onFollowAuthorToggle: () {},
                onFollowOrgToggle: () {},
                onOpenJob: () {},
                onOpenAuthor: () {},
                onOpenOrg: () {},
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.textContaining('Mega Flutter & Backend Walk-In Drive'), findsOneWidget);
      expect(find.text('WALK-IN UPDATE'), findsOneWidget);
      expect(find.text('Senior Flutter Platform Architect'), findsOneWidget);
    });

    testWidgets('NaukriPickers handle unknown DB fallback safely, search/select smoothly, and format deep models', (tester) async {
      _setViewport(tester, const Size(360, 800));

      final deepExp = CandidateExperience.fromMap({
        'id': 1,
        'company_name': 'Arkio Systems',
        'designation': 'Staff Flutter Engineer',
        'department_name': 'Engineering - Software & QA',
        'industry_name': 'Software Product & SaaS',
        'annual_ctc_amount': 3200000,
        'start_date': '2023-02-01',
      });
      final deepEdu = CandidateEducation.fromMap({
        'id': 2,
        'level': '12th',
        'degree_name': 'Senior Secondary',
        'institute_name': 'Delhi Public School',
        'board_name': 'CBSE',
        'medium': 'English',
        'start_year': 2018,
        'passing_year': 2020,
      });
      final deepJob = JobPosting.fromMap({
        'id': 77,
        'slug': 'lead-flutter',
        'organization_id': 7,
        'title': 'Lead Flutter Architect',
        'work_shift': 'Flexible Shift',
        'application_deadline': '2027-01-15',
        'relocation_assistance': true,
        'visa_sponsored': true,
        'premier_institutes_only': true,
        'graduation_year_min': 2019,
        'graduation_year_max': 2026,
      });

      expect(deepExp.departmentName, 'Engineering - Software & QA');
      expect(deepExp.annualCtcAmount, 3200000);
      expect(deepEdu.boardName, 'CBSE');
      expect(deepEdu.startYear, 2018);
      expect(deepJob.workShift, 'Flexible Shift');
      expect(deepJob.relocationAssistance, isTrue);
      expect(deepJob.premierInstitutesOnly, isTrue);
      expect(deepJob.graduationYearMin, 2019);

      String? selectedInd = 'Legacy Custom Sector';
      await tester.pumpWidget(
        MaterialApp(
          theme: NaukriTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setS) => SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    NaukriSelectField<String>(
                      label: 'Industry',
                      value: selectedInd,
                      searchable: true,
                      allowCustom: true,
                      customBuilder: (s) => s,
                      options: const [
                        NaukriSelectOption(value: 'Software Product & SaaS', label: 'Software Product & SaaS'),
                        NaukriSelectOption(value: 'FinTech & Banking', label: 'FinTech & Banking'),
                      ],
                      onChanged: (v) => setS(() => selectedInd = v),
                    ),
                    const SizedBox(height: 12),
                    NaukriMultiSelectField(
                      label: 'Skills',
                      selectedValues: const ['Flutter', 'Supabase'],
                      options: const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL'],
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: 12),
                    NaukriDatePickerField(
                      label: 'Deadline',
                      value: DateTime(2027, 1, 15),
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: 12),
                    NaukriMonthYearField(
                      label: 'Joining Month',
                      value: DateTime(2025, 3, 1),
                      onChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Legacy Custom Sector'), findsOneWidget);
      await tester.tap(find.text('Legacy Custom Sector'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('FinTech & Banking'));
      await tester.pumpAndSettle();
      expect(selectedInd, 'FinTech & Banking');
      expect(find.text('FinTech & Banking'), findsOneWidget);
    });
  });

  group('Strict Role Isolation & Session Boot Redirects', () {
    const seekerState = AuthSessionState(
      isLoading: false,
      profile: AppProfile(
        id: 'u-seeker',
        fullName: 'Aarav Sharma',
        email: 'aarav@example.com',
        activeRole: 'seeker',
        roles: ['seeker'],
      ),
    );
    const recruiterNoOrgState = AuthSessionState(
      isLoading: false,
      profile: AppProfile(
        id: 'u-rec',
        fullName: 'Priya Menon',
        email: 'priya@acme.io',
        activeRole: 'recruiter',
        roles: ['recruiter'],
      ),
    );
    const recruiterWithOrgState = AuthSessionState(
      isLoading: false,
      profile: AppProfile(
        id: 'u-rec',
        fullName: 'Priya Menon',
        email: 'priya@acme.io',
        activeRole: 'recruiter',
        roles: ['recruiter'],
      ),
      activeOrg: OrganizationSummary(id: 9, slug: 'acme-labs', name: 'Acme Labs'),
      orgRole: 'owner',
    );
    const adminState = AuthSessionState(
      isLoading: false,
      profile: AppProfile(
        id: 'u-admin',
        fullName: 'Kavya Nair',
        email: 'admin@naukrinext.in',
        activeRole: 'admin',
        roles: ['super_admin'],
      ),
    );

    test('resolvePortalRedirect immediately lands signed-in users on their role home and blocks cross-role access', () {
      const loading = AuthSessionState(isLoading: true);
      expect(resolvePortalRedirect(auth: loading, matchedLocation: '/'), isNull);
      expect(resolvePortalRedirect(auth: loading, matchedLocation: '/seeker'), '/');
      expect(resolvePortalRedirect(auth: loading, matchedLocation: '/auth'), '/');

      const guest = AuthSessionState(isLoading: false);
      expect(resolvePortalRedirect(auth: guest, matchedLocation: '/'), '/seeker');
      expect(resolvePortalRedirect(auth: guest, matchedLocation: '/seeker'), isNull);
      expect(resolvePortalRedirect(auth: guest, matchedLocation: '/auth'), isNull);
      expect(resolvePortalRedirect(auth: guest, matchedLocation: '/recruiter'), '/auth');
      expect(resolvePortalRedirect(auth: guest, matchedLocation: '/admin'), '/auth');

      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/'), '/seeker/profile');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/auth'), '/seeker/profile');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/recruiter'), '/seeker/profile');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/admin'), '/seeker/profile');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/seeker/profile'), isNull);
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/seeker/jobs'), isNull);

      expect(
        resolvePortalRedirect(auth: recruiterNoOrgState, matchedLocation: '/'),
        '/auth/recruiter-onboarding',
      );
      expect(
        resolvePortalRedirect(auth: recruiterNoOrgState, matchedLocation: '/seeker'),
        '/auth/recruiter-onboarding',
      );
      expect(
        resolvePortalRedirect(auth: recruiterNoOrgState, matchedLocation: '/auth/recruiter-onboarding'),
        isNull,
      );

      expect(resolvePortalRedirect(auth: recruiterWithOrgState, matchedLocation: '/'), '/recruiter');
      expect(resolvePortalRedirect(auth: recruiterWithOrgState, matchedLocation: '/auth'), '/recruiter');
      expect(resolvePortalRedirect(auth: recruiterWithOrgState, matchedLocation: '/seeker'), '/recruiter');
      expect(resolvePortalRedirect(auth: recruiterWithOrgState, matchedLocation: '/admin'), '/recruiter');
      expect(resolvePortalRedirect(auth: recruiterWithOrgState, matchedLocation: '/recruiter/ats'), isNull);

      expect(resolvePortalRedirect(auth: adminState, matchedLocation: '/'), '/admin');
      expect(resolvePortalRedirect(auth: adminState, matchedLocation: '/auth'), '/admin');
      expect(resolvePortalRedirect(auth: adminState, matchedLocation: '/seeker/profile'), '/admin');
      expect(resolvePortalRedirect(auth: adminState, matchedLocation: '/recruiter'), '/admin');
      expect(resolvePortalRedirect(auth: adminState, matchedLocation: '/admin/users'), isNull);
    });

    testWidgets('Account menu strictly isolates Seeker, Recruiter, and Admin with no admin-claim or role switching', (tester) async {
      _setViewport(tester, const Size(1280, 800));

      Future<void> pumpMenuFor(AuthSessionState session, String route, List<AdaptiveNavDestination> nav) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authControllerProvider.overrideWith(() => _FixedAuthController(session)),
              unreadNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
            ],
            child: MaterialApp(
              theme: NaukriTheme.light,
              home: AdaptivePortalShell(
                portalName: 'TEST',
                currentRoute: route,
                destinations: nav,
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        );
        await tester.pump();
        final menuBtn = find.byType(PopupMenuButton<String>);
        expect(menuBtn, findsOneWidget);
        await tester.tap(menuBtn);
        await tester.pumpAndSettle();
      }

      const navDummy = [
        AdaptiveNavDestination(label: 'Home', icon: LucideIcons.house, route: '/seeker'),
        AdaptiveNavDestination(label: 'Profile', icon: LucideIcons.user, route: '/seeker/profile'),
      ];

      await pumpMenuFor(seekerState, '/seeker/profile', navDummy);
      expect(find.text('My Naukri Profile'), findsOneWidget);
      expect(find.text('My Applications'), findsOneWidget);
      expect(find.text('Inbox & Following'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Claim First Super Admin (If Empty)'), findsNothing);
      expect(find.text('Recruiter / Resdex Portal'), findsNothing);
      expect(find.text('Super Admin Console'), findsNothing);
      expect(find.text('Recruiter Dashboard'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await pumpMenuFor(
        recruiterWithOrgState,
        '/recruiter',
        const [
          AdaptiveNavDestination(label: 'Dashboard', icon: LucideIcons.layoutDashboard, route: '/recruiter'),
          AdaptiveNavDestination(label: 'ATS', icon: LucideIcons.kanban, route: '/recruiter/ats'),
        ],
      );
      expect(find.text('Recruiter Dashboard'), findsOneWidget);
      expect(find.text('Post a Job'), findsOneWidget);
      expect(find.text('ATS Pipeline'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Job Seeker Portal'), findsNothing);
      expect(find.text('Super Admin Console'), findsNothing);
      expect(find.text('Admin Command Center'), findsNothing);
      expect(find.text('My Naukri Profile'), findsNothing);
      expect(find.text('Claim First Super Admin (If Empty)'), findsNothing);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await pumpMenuFor(
        adminState,
        '/admin',
        const [
          AdaptiveNavDestination(label: 'Command Center', icon: LucideIcons.shieldCheck, route: '/admin'),
          AdaptiveNavDestination(label: 'Users', icon: LucideIcons.users, route: '/admin/users'),
        ],
      );
      expect(find.text('Admin Command Center'), findsOneWidget);
      expect(find.text('KYC & Jobs Queue'), findsOneWidget);
      expect(find.text('Users RBAC'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Job Seeker Portal'), findsNothing);
      expect(find.text('Recruiter / Resdex Portal'), findsNothing);
      expect(find.text('Recruiter Dashboard'), findsNothing);
      expect(find.text('My Naukri Profile'), findsNothing);
      expect(find.text('Claim First Super Admin (If Empty)'), findsNothing);
    });
  });

  group('Performance Cache & Non-Blocking Skeleton UIs', () {
    test('LocalAppCache degrades cleanly when uninitialized and SeekerRepository parses cached profile bundles', () {
      expect(LocalAppCache.getBootMap('u-missing'), isNull);
      expect(LocalAppCache.getSeekerBundle('u-missing'), isNull);
      expect(LocalAppCache.getTaxonomy(), isNull);
      expect(LocalAppCache.getDashboardJobs(), isNull);

      final parsed = SeekerRepository.parseProfileBundle('u-1', {
        'profile': {
          'user_id': 'u-1',
          'headline': 'Staff Flutter Engineer',
          'completeness_score': 88,
        },
        'skills': [
          {'id': 1, 'skill_name': 'Flutter', 'proficiency': 'expert'},
        ],
        'resumes': [
          {'id': 5, 'title': 'Main CV', 'storage_path': 'u-1/cv.pdf', 'file_name': 'cv.pdf', 'is_default': true},
        ],
        'following_counts': {'orgs': 3, 'recruiters': 2},
      });

      expect(parsed.profile.headline, 'Staff Flutter Engineer');
      expect(parsed.profile.completenessScore, 88);
      expect(parsed.skills.length, 1);
      expect(parsed.resumes.first.title, 'Main CV');
      expect(parsed.followedOrgsCount, 3);
      expect(parsed.followedRecruitersCount, 2);
    });

    testWidgets('Skeleton loaders render smoothly on narrow 360px mobile without overflow', (tester) async {
      _setViewport(tester, const Size(360, 740));

      await tester.pumpWidget(
        MaterialApp(
          theme: NaukriTheme.light,
          home: const Scaffold(
            body: NaukriProfileSkeleton(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(NaukriProfileSkeleton), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: NaukriTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(14),
              child: Column(
                children: [
                  NaukriGridSkeleton(count: 2),
                  SizedBox(height: 12),
                  NaukriJobListSkeleton(count: 2),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(NaukriJobListSkeleton), findsOneWidget);
      expect(find.byType(NaukriGridSkeleton), findsOneWidget);
    });
  });
}
