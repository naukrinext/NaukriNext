import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:naukrinext/app/router.dart';
import 'package:naukrinext/app/theme/breakpoints.dart';
import 'package:naukrinext/core/cache/local_cache.dart';
import 'package:naukrinext/core/providers/supabase_providers.dart';
import 'package:naukrinext/core/security/security_validators.dart';
import 'package:naukrinext/core/utils/formatters.dart';
import 'package:naukrinext/features/seeker/data/seeker_repository.dart';
import 'package:naukrinext/app/theme/naukri_theme.dart';
import 'package:naukrinext/features/seeker/pages/job_detail_page.dart';
import 'package:naukrinext/shared/models/job_models.dart';
import 'package:naukrinext/shared/models/resdex_models.dart';
import 'package:naukrinext/shared/models/user_models.dart';
import 'package:naukrinext/shared/services/file_compression_service.dart';
import 'package:naukrinext/shared/services/resume_smart_parser.dart';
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
      await tester.tap(find.text('Apply Now'));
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

      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/'), '/seeker');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/auth'), '/seeker');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/recruiter'), '/seeker');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/admin'), '/seeker');
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/seeker'), isNull);
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/seeker/profile'), isNull);
      expect(resolvePortalRedirect(auth: seekerState, matchedLocation: '/seeker/privacy'), isNull);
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
      expect(find.text('Workspace Home'), findsOneWidget);
      expect(find.text('Post New Job'), findsOneWidget);
      expect(find.text('ATS Pipeline'), findsOneWidget);
      expect(find.text('Candidate Chat & Offers'), findsOneWidget);
      expect(find.text('Analytics & Plans'), findsOneWidget);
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

  group('ResumeSmartParser Deep Extraction', () {
    test('Extracts Name, Summary, Skills, Experiences, Projects, Studies, Achievements & Online Links', () {
      const sampleResume = '''
Sivamanikanta Mallipurapu
Senior Flutter & Cloud Architect | Bengaluru
siva.dev@example.com | +91 9876543210 | linkedin.com/in/sivadev | https://github.com/sivadev | https://sivafolio.dev

PROFESSIONAL SUMMARY
Full-stack product engineer with 4.5 years of experience architecting cross-platform Flutter apps and high-scale PostgreSQL backends with Supabase and AWS.

TECHNICAL SKILLS
Languages: Dart, TypeScript, Python, SQL
Frameworks & Cloud: Flutter, Riverpod, Supabase, PostgreSQL, Docker, Kubernetes, AWS

WORK EXPERIENCE
Lead Flutter Engineer — Arkio Technologies
Jan 2023 - Present
- Architected multi-tier responsive web and mobile apps with zero jank and offline sync.
- Built real-time ATS pipelines in Supabase and Edge Functions cutting latency by 45%.

Software Engineer — FinStack Labs
Jun 2021 - Dec 2022
- Shipped UPI checkout flows serving 2M+ monthly users using Flutter and REST APIs.

PROJECTS
Naukri Next Recruitment Suite | Flutter, Supabase, PostgreSQL
https://github.com/sivadev/naukri-next
- Engineered Resdex Boolean search, RMS ATS Kanban stages, and AI ATS Diff scoring.

AI Voice Mock Interview Coach | Python, LangChain, React
- Built speech rubric evaluation pipeline with deterministic scoring.

EDUCATION
B.Tech in Computer Science and Engineering — NIT Surathkal
2017 - 2021 | CGPA: 8.9/10

12th Senior Secondary (CBSE) — Narayana Junior College
2017 | 95.4%

CERTIFICATIONS
AWS Certified Solutions Architect - Amazon Web Services

ACHIEVEMENTS
- Winner of National Smart India Hackathon 2020 (First Prize)
- Published IEEE Paper on Low-Latency Real-Time State Synchronization
''';

      final parsed = ResumeSmartParser.parse(sampleResume);

      expect(parsed.fullName, 'Sivamanikanta Mallipurapu');
      expect(parsed.email, 'siva.dev@example.com');
      expect(parsed.phone, '+91 9876543210');
      expect(parsed.city, 'Bengaluru');
      expect(parsed.summary, contains('Full-stack product engineer'));
      expect(parsed.skills, containsAll(['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'AWS', 'Docker']));
      expect(parsed.experiences.length, 2);
      expect(parsed.experiences.first.designation, 'Lead Flutter Engineer');
      expect(parsed.experiences.first.companyName, 'Arkio Technologies');
      expect(parsed.experiences.first.isCurrent, isTrue);
      expect(parsed.projects.length, 2);
      expect(parsed.projects.first.title, contains('Naukri Next Recruitment Suite'));
      expect(parsed.projects.first.projectUrl, 'https://github.com/sivadev/naukri-next');
      expect(parsed.educations.length, 2);
      expect(parsed.educations.first.level, 'graduation');
      expect(parsed.educations.first.instituteName, contains('NIT Surathkal'));
      expect(parsed.educations.first.gradeValue, '8.9/10');
      expect(parsed.educations[1].level, '12th');
      expect(parsed.educations[1].gradeValue, '95.4%');
      expect(parsed.certsOnlyCount, greaterThanOrEqualTo(1));
      expect(parsed.achievementsCount, greaterThanOrEqualTo(2));
      expect(parsed.links.map((l) => l.platform), containsAll(['LinkedIn Profile', 'GitHub Profile', 'Portfolio / Website']));
    });

    test('Extracts text and hidden hyperlink URLs from compressed DOCX XML', () async {
      final relsXml = '''<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://linkedin.com/in/docx-user" TargetMode="External"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://github.com/docx-user" TargetMode="External"/>
</Relationships>''';

      final docXml = '''<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <w:body>
    <w:p><w:r><w:t>Priya Menon</w:t></w:r></w:p>
    <w:p><w:hyperlink r:id="rId1"><w:r><w:t>LinkedIn</w:t></w:r></w:hyperlink><w:r><w:t> | </w:t></w:r><w:hyperlink r:id="rId2"><w:r><w:t>GitHub</w:t></w:r></w:hyperlink></w:p>
    <w:p><w:r><w:t>EDUCATION</w:t></w:r></w:p>
    <w:p><w:r><w:t>M.Tech in AI — IIIT Hyderabad (2023) | CGPA: 9.2</w:t></w:r></w:p>
    <w:p><w:r><w:t>SKILLS</w:t></w:r></w:p>
    <w:p><w:r><w:t>Python, PyTorch, FastAPI, PostgreSQL</w:t></w:r></w:p>
  </w:body>
</w:document>''';

      final arch = Archive()
        ..addFile(ArchiveFile.bytes('word/_rels/document.xml.rels', utf8.encode(relsXml)))
        ..addFile(ArchiveFile.bytes('word/document.xml', utf8.encode(docXml)));
      final docxBytes = Uint8List.fromList(ZipEncoder().encodeBytes(arch));

      final extracted = await ResumeSmartParser.extractFromBytes(docxBytes, fileName: 'cv.docx');
      expect(extracted.links, containsAll(['https://linkedin.com/in/docx-user', 'https://github.com/docx-user']));

      final parsed = ResumeSmartParser.parse(extracted.text, extractedLinks: extracted.links);
      expect(parsed.fullName, 'Priya Menon');
      expect(parsed.educations.length, 1);
      expect(parsed.educations.first.level, 'post_graduation');
      expect(parsed.skills, containsAll(['Python', 'PyTorch', 'FastAPI', 'PostgreSQL']));
      expect(parsed.links.map((l) => l.url), containsAll(['https://linkedin.com/in/docx-user', 'https://github.com/docx-user']));
    });

    test('Extracts text streams and /URI link annotations from PDF bytes', () async {
      const contentStream = '''BT
/F1 12 Tf
1 0 0 1 72 720 Tm
(Arjun Sharma) Tj
0 -18 Td
(EXPERIENCE) Tj
0 -14 Td
(Backend Engineer - CloudScale Labs) Tj
0 -14 Td
(Feb 2022 - Present) Tj
0 -18 Td
(PROJECTS) Tj
0 -14 Td
(Realtime Mesh Chat | Go, Redis) Tj
ET''';
      final compressed = const ZLibEncoder().encode(utf8.encode(contentStream));
      final pdfHeader = utf8.encode(
        '%PDF-1.4\n1 0 obj << /Type /Annot /Subtype /Link /A << /S /URI /URI (https://github.com/arjun-pdf) >> >> endobj\n'
        '2 0 obj << /Filter /FlateDecode /Length ${compressed.length} >>\nstream\n',
      );
      final pdfFooter = utf8.encode('\nendstream\nendobj\n%%EOF');
      final pdfBytes = Uint8List.fromList([...pdfHeader, ...compressed, ...pdfFooter]);

      final extracted = await ResumeSmartParser.extractFromBytes(pdfBytes, fileName: 'arjun.pdf');
      expect(extracted.links, contains('https://github.com/arjun-pdf'));

      final parsed = ResumeSmartParser.parse(extracted.text, extractedLinks: extracted.links);
      expect(parsed.fullName, 'Arjun Sharma');
      expect(parsed.experiences.length, 1);
      expect(parsed.experiences.first.designation, 'Backend Engineer');
      expect(parsed.experiences.first.companyName, 'CloudScale Labs');
      expect(parsed.projects.length, 1);
      expect(parsed.projects.first.title, 'Realtime Mesh Chat');
      expect(parsed.links.map((l) => l.url), contains('https://github.com/arjun-pdf'));
    });
  });

  group('SecurityValidators, Auth Guards & File Hardening', () {
    test('parseSafeExternalUri rejects javascript:, data:, file:, userinfo spoofing & allows HTTPS', () {
      expect(SecurityValidators.parseSafeExternalUri('javascript:alert(1)'), isNull);
      expect(SecurityValidators.parseSafeExternalUri('data:text/html,<script>alert(1)</script>'), isNull);
      expect(SecurityValidators.parseSafeExternalUri('file:///etc/passwd'), isNull);
      expect(SecurityValidators.parseSafeExternalUri('https://trusted.com@evil.com/login'), isNull);
      expect(SecurityValidators.parseSafeExternalUri('https://careers.acme.com/jobs?id=101')?.host, 'careers.acme.com');
    });

    test('validateUploadFile blocks magic-byte spoofing, SVG XSS & path traversal', () {
      final fakeSvgAsPng = Uint8List.fromList(utf8.encode('<svg onload="alert(1)"></svg>'));
      final badImg = SecurityValidators.validateUploadFile(fileName: 'avatar.png', bytes: fakeSvgAsPng, kind: UploadKind.image);
      expect(badImg.isValid, isFalse);

      final svgExtBlocked = SecurityValidators.validateUploadFile(fileName: 'logo.svg', bytes: fakeSvgAsPng, kind: UploadKind.image);
      expect(svgExtBlocked.isValid, isFalse);

      final realPng = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00]);
      expect(SecurityValidators.validateUploadFile(fileName: 'logo.png', bytes: realPng, kind: UploadKind.image).isValid, isTrue);

      final fakeExeAsPdf = Uint8List.fromList(utf8.encode('MZ\x90\x00'));
      expect(SecurityValidators.validateUploadFile(fileName: 'cv.pdf', bytes: fakeExeAsPdf, kind: UploadKind.resume).isValid, isFalse);

      final realPdf = Uint8List.fromList(utf8.encode('%PDF-1.4 sample resume body'));
      expect(SecurityValidators.validateUploadFile(fileName: 'cv.pdf', bytes: realPdf, kind: UploadKind.resume).isValid, isTrue);

      final cleanKey = SecurityValidators.safeStorageObjectKey('u1', '../../evil<script>.pdf');
      expect(cleanKey.contains('..'), isFalse);
      expect(cleanKey.startsWith('u1/'), isTrue);
    });

    test('Password complexity, domain rules, PII cache redaction & auth suspension work', () {
      expect(SecurityValidators.validateRegistrationPassword('123456'), isNotNull);
      expect(SecurityValidators.validateRegistrationPassword('Password123'), 'Password is too common; choose a stronger one');
      expect(SecurityValidators.validateRegistrationPassword('Naukri#Secure2026'), isNull);
      expect(SecurityValidators.isDisposableEmail('hack@mailinator.com'), isTrue);
      expect(SecurityValidators.isFreePersonalDomain('hr@gmail.com'), isTrue);
      expect(SecurityValidators.isFreePersonalDomain('hr@acme-corp.io'), isFalse);

      final redacted = SecurityValidators.redactSensitiveCacheMap({
        'profile': {'headline': 'Dev', 'pan': 'ABCDE1234F', 'date_of_birth': '1999-01-01'},
        'resumes': [
          {'title': 'CV', 'parsed_text': 'SECRET TEXT'},
        ],
      });
      expect((redacted['profile'] as Map).containsKey('pan'), isFalse);
      expect((redacted['profile'] as Map).containsKey('date_of_birth'), isFalse);
      expect(((redacted['resumes'] as List).first as Map).containsKey('parsed_text'), isFalse);

      expect(
        resolvePortalRedirect(
          auth: const AuthSessionState(
            isLoading: false,
            profile: AppProfile(
              id: 'u-bad',
              fullName: 'Suspended',
              email: 'bad@example.com',
              accountStatus: 'suspended',
              activeRole: 'seeker',
              roles: ['seeker'],
            ),
          ),
          matchedLocation: '/seeker/profile',
        ),
        '/auth?blocked=suspended',
      );
      expect(
        resolvePortalRedirect(auth: const AuthSessionState(isLoading: false), matchedLocation: '/seeker/profile'),
        '/auth',
      );
      expect(
        resolvePortalRedirect(auth: const AuthSessionState(isLoading: false), matchedLocation: '/seeker/search'),
        isNull,
      );
    });
  });

  group('FileCompressionService (~30 KB Upload Optimizer)', () {
    test('Compresses oversized noisy PNG image cleanly to <= 30 KB valid JPEG', () async {
      final rng = math.Random(42);
      final canvas = img.Image(width: 900, height: 900);
      for (int y = 0; y < 900; y++) {
        for (int x = 0; x < 900; x++) {
          canvas.setPixelRgb(x, y, rng.nextInt(256), rng.nextInt(256), rng.nextInt(256));
        }
      }
      final rawPng = Uint8List.fromList(img.encodePng(canvas));
      expect(rawPng.length, greaterThan(100 * 1024));

      final res = await FileCompressionService.compressForUpload(
        bytes: rawPng,
        fileName: 'profile_photo.png',
        kind: UploadKind.image,
      );

      expect(res.fileName, 'profile_photo.jpg');
      expect(res.bytes.length, lessThanOrEqualTo(FileCompressionService.targetUploadBytes));
      expect(res.bytes[0], 0xFF);
      expect(res.bytes[1], 0xD8);
      expect(res.bytes[2], 0xFF);
      expect(
        SecurityValidators.validateUploadFile(fileName: res.fileName, bytes: res.bytes, kind: UploadKind.image).isValid,
        isTrue,
      );
    });

    test('Compresses bloated DOCX with media down to <= 30 KB while preserving full text extraction', () async {
      const docXml =
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>'
          '<w:p><w:r><w:t>PRIYA SHARMA</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>SUMMARY: Principal Flutter & Supabase Architect building hiring engines.</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>SKILLS: Flutter, Dart, PostgreSQL, Docker</w:t></w:r></w:p>'
          '</w:body></w:document>';

      // Build oversized embedded image media inside DOCX
      final mediaCanvas = img.Image(width: 800, height: 800);
      for (int y = 0; y < 800; y++) {
        for (int x = 0; x < 800; x++) {
          mediaCanvas.setPixelRgb(x, y, (x * 17) % 256, (y * 19) % 256, (x + y) % 256);
        }
      }
      final bigJpg = Uint8List.fromList(img.encodeJpg(mediaCanvas, quality: 95));
      final src = Archive()
        ..addFile(ArchiveFile.string('word/document.xml', docXml))
        ..addFile(ArchiveFile.bytes('word/media/big_photo.jpg', bigJpg));
      final rawDocx = ZipEncoder().encodeBytes(src, level: DeflateLevel.bestSpeed);
      expect(rawDocx.length, greaterThan(45 * 1024));

      // Extract-first check on raw bytes BEFORE compression
      final extractedFirst = await ResumeSmartParser.extractFromBytes(rawDocx, fileName: 'resume.docx');
      expect(extractedFirst.text, contains('PRIYA SHARMA'));

      final res = await FileCompressionService.compressForUpload(
        bytes: rawDocx,
        fileName: 'resume.docx',
        kind: UploadKind.resume,
        extractedText: extractedFirst.text,
      );

      expect(res.bytes.length, lessThanOrEqualTo(FileCompressionService.targetUploadBytes));
      expect(res.bytes[0], 0x50);
      expect(res.bytes[1], 0x4B);
      final extractedAfter = await ResumeSmartParser.extractFromBytes(res.bytes, fileName: res.fileName);
      expect(extractedAfter.text, contains('PRIYA SHARMA'));
    });

    test('Compresses large text PDF resume down to <= 30 KB valid PDF', () async {
      final largeBody = List.generate(
        520,
        (i) => 'Experience Line $i: Architected high-scale Flutter web & mobile hiring systems with Supabase PostgreSQL.',
      ).join('\n');
      final fakeLargePdf = Uint8List.fromList(utf8.encode('%PDF-1.4\n$largeBody\n%%EOF'));
      expect(fakeLargePdf.length, greaterThan(45 * 1024));

      final res = await FileCompressionService.compressForUpload(
        bytes: fakeLargePdf,
        fileName: 'large_cv.pdf',
        kind: UploadKind.resume,
        extractedText: largeBody,
      );

      expect(res.fileName, 'large_cv.pdf');
      expect(res.bytes.length, lessThanOrEqualTo(FileCompressionService.targetUploadBytes));
      expect(utf8.decode(res.bytes.sublist(0, 5), allowMalformed: true), '%PDF-');
    });
  });

  group('Role-Scoped Notifications', () {
    test('Recruiter never sees candidate profile_viewed notifications while Seeker keeps them', () {
      const seeker = AppProfile(
        id: 'cand-1',
        fullName: 'Aarav Candidate',
        email: 'aarav@example.com',
        activeRole: 'seeker',
        roles: ['seeker'],
      );
      const recruiter = AppProfile(
        id: 'rec-1',
        fullName: 'Riya Recruiter',
        email: 'riya@wipro.com',
        activeRole: 'recruiter',
        roles: ['recruiter'],
      );
      const admin = AppProfile(
        id: 'adm-1',
        fullName: 'Ops Admin',
        email: 'ops@naukrinext.com',
        activeRole: 'admin',
        roles: ['super_admin'],
      );

      final now = DateTime.now();
      final mixed = [
        NotificationItem(
          id: 1,
          type: 'profile_viewed',
          title: 'Wipro unlocked your profile',
          body: 'A verified recruiter viewed your profile via Resdex',
          actionRoute: '/seeker/privacy',
          createdAt: now,
        ),
        NotificationItem(
          id: 2,
          type: 'new_application',
          title: 'New application received',
          body: 'Candidate applied to Senior Flutter Engineer',
          actionRoute: '/recruiter/ats',
          createdAt: now,
        ),
        NotificationItem(
          id: 3,
          type: 'system',
          title: 'KYC approved',
          body: 'Platform notice',
          createdAt: now,
        ),
      ];

      final recruiterRole = resolveNotificationPortalRole(recruiter);
      expect(recruiterRole, 'recruiter');
      final recruiterList = filterNotificationsForPortalRole(mixed, portalRole: recruiterRole);
      expect(recruiterList.map((n) => n.id), orderedEquals([2, 3]));
      expect(recruiterList.any((n) => n.title.contains('unlocked your profile')), isFalse);

      final seekerRole = resolveNotificationPortalRole(seeker);
      expect(seekerRole, 'seeker');
      final seekerList = filterNotificationsForPortalRole(mixed, portalRole: seekerRole);
      expect(seekerList.map((n) => n.id), orderedEquals([1, 3]));

      final adminRole = resolveNotificationPortalRole(admin);
      expect(adminRole, 'admin');
      final adminList = filterNotificationsForPortalRole(mixed, portalRole: adminRole);
      expect(adminList.map((n) => n.id), orderedEquals([3]));
    });

    testWidgets('NaukriBrandLogo renders text-only NaukriNext without icon badge or pill', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: NaukriTheme.light,
          home: const Scaffold(
            body: Column(
              children: [
                NaukriBrandLogo(),
                NaukriBrandLogo(onDark: true, portalLabel: 'Dream • Apply • Grow'),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('NaukriNext', findRichText: true), findsNWidgets(2));
      expect(find.text('Dream • Apply • Grow'), findsOneWidget);
      expect(find.byIcon(LucideIcons.send), findsNothing);
    });

    testWidgets('NaukriPillSearchBar syncs query, city, and exp when parent initial values update', (tester) async {
      String queryVal = 'Flutter';
      String cityVal = 'Bengaluru';

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => MaterialApp(
            theme: NaukriTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  NaukriPillSearchBar(
                    initialQuery: queryVal,
                    initialCity: cityVal,
                    onSearch: (_, _, _) {},
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      queryVal = 'Product Manager';
                      cityVal = 'Mumbai';
                    }),
                    child: const Text('UpdateQuery'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Flutter'), findsOneWidget);
      await tester.tap(find.text('UpdateQuery'));
      await tester.pump();
      expect(find.text('Product Manager'), findsOneWidget);
    });

    test('JobPosting.displayCompanyName prefers clientOrgName for non-confidential jobs', () {
      final now = DateTime.now();
      final clientJob = JobPosting(
        id: 14,
        slug: 'cumi-machine-operators',
        organizationId: 8,
        companyName: 'Wipro',
        clientOrgName: 'CUMI (CARBORUNDUM UNIVERSAL LIMITED)',
        title: 'Machine Operators',
        lastRecruiterActivityAt: now,
        publishedAt: now,
      );
      expect(clientJob.displayCompanyName, 'CUMI (CARBORUNDUM UNIVERSAL LIMITED)');

      final confJob = JobPosting(
        id: 16,
        slug: 'confidential-role',
        organizationId: 8,
        companyName: 'Confidential Hiring Client',
        clientOrgName: 'Hidden Client',
        jobType: 'confidential',
        title: 'Stealth Lead',
        lastRecruiterActivityAt: now,
        publishedAt: now,
      );
      expect(confJob.displayCompanyName, 'Confidential Hiring Client');
    });
  });
}
