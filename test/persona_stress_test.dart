import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:naukrinext/app/router.dart';
import 'package:naukrinext/app/theme/naukri_theme.dart';
import 'package:naukrinext/core/providers/supabase_providers.dart';
import 'package:naukrinext/features/admin/pages/admin_pages.dart';
import 'package:naukrinext/features/admin/providers/admin_providers.dart';
import 'package:naukrinext/features/admin/widgets/admin_dashboard_shell.dart';
import 'package:naukrinext/features/auth/pages/auth_portal_page.dart';
import 'package:naukrinext/features/auth/pages/recruiter_onboarding_page.dart';
import 'package:naukrinext/features/auth/pages/seeker_onboarding_wizard.dart';
import 'package:naukrinext/features/recruiter/data/recruiter_repository.dart';
import 'package:naukrinext/features/recruiter/pages/post_job_page.dart';
import 'package:naukrinext/features/recruiter/pages/recruiter_ats_page.dart';
import 'package:naukrinext/features/recruiter/pages/recruiter_dashboard_page.dart';
import 'package:naukrinext/features/recruiter/pages/recruiter_inbox_offers_page.dart';
import 'package:naukrinext/features/recruiter/pages/recruiter_ops_pages.dart';
import 'package:naukrinext/features/recruiter/pages/resdex_search_page.dart';
import 'package:naukrinext/features/recruiter/providers/recruiter_providers.dart';
import 'package:naukrinext/features/recruiter/widgets/recruiter_dashboard_shell.dart';
import 'package:naukrinext/features/seeker/data/seeker_repository.dart';
import 'package:naukrinext/features/seeker/pages/job_detail_page.dart';
import 'package:naukrinext/features/seeker/pages/job_search_page.dart';
import 'package:naukrinext/features/seeker/pages/seeker_applications_and_inbox_pages.dart';
import 'package:naukrinext/features/seeker/pages/seeker_ecosystem_pages.dart';
import 'package:naukrinext/features/seeker/pages/seeker_home_page.dart';
import 'package:naukrinext/features/seeker/pages/seeker_profile_page.dart';
import 'package:naukrinext/features/seeker/providers/seeker_providers.dart';
import 'package:naukrinext/shared/models/job_models.dart';
import 'package:naukrinext/shared/models/resdex_models.dart';
import 'package:naukrinext/shared/models/user_models.dart';
import 'package:naukrinext/shared/widgets/naukri_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _PersonaSpec {
  const _PersonaSpec({
    required this.name,
    required this.size,
    required this.textScale,
    this.textDirection = TextDirection.ltr,
  });

  final String name;
  final Size size;
  final double textScale;
  final TextDirection textDirection;
}

class _FixedAuth extends AuthController {
  _FixedAuth(this._s);
  final AuthSessionState _s;
  @override
  AuthSessionState build() => _s;
}

class _FixedBundle extends SeekerProfileBundleNotifier {
  _FixedBundle(this._b);
  final SeekerProfileBundle? _b;
  @override
  Future<SeekerProfileBundle?> build() async => _b;
}

class _FixedDashJobs extends SeekerDashboardJobsNotifier {
  _FixedDashJobs(this._jobs);
  final List<JobPosting> _jobs;
  @override
  Future<List<JobPosting>> build() async => _jobs;
}

class _FixedSearchCache extends JobSearchCacheNotifier {
  _FixedSearchCache(this._jobs);
  final List<JobPosting> _jobs;
  @override
  List<JobPosting> build() => _jobs;
}

class _FixedResdexCache extends ResdexCacheNotifier {
  _FixedResdexCache(this._res);
  final List<ResdexCandidateItem> _res;
  @override
  List<ResdexCandidateItem> build() => _res;
}

class _MockSeekerRepo extends SeekerRepository {
  _MockSeekerRepo(super.client, this._jobs, this._orgDetails);

  final List<JobPosting> _jobs;
  final Map<String, dynamic> _orgDetails;

  @override
  Future<List<JobPosting>> searchJobs({
    String? query,
    String? city,
    int? expMonths,
    List<String>? workModes,
    num? salaryMin,
    bool hideUndisclosed = false,
    int? freshnessDays,
    List<String>? industries,
    List<String>? departments,
    List<String>? companyTypes,
    List<String>? jobTypes,
    int? noticeMaxDays,
    bool buyoutOnly = false,
    String sort = 'date',
    DateTime? cursorPublishedAt,
    int? cursorId,
    int limit = 20,
  }) async =>
      _jobs;

  @override
  Future<List<JobPosting>> fetchSavedJobs() async => _jobs;

  @override
  Future<List<Map<String, dynamic>>> fetchSavedAlerts() async => const [
        {
          'id': 1,
          'name': 'Staff Flutter Bengaluru Alert',
          'query_text': 'Flutter Supabase',
          'frequency': 'daily',
          'filter_payload': {'city': 'Bengaluru'},
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> fetchSalaryBenchmarks() async => const [
        {
          'id': 1,
          'organization_id': 7,
          'role_title': 'Staff Flutter Architect',
          'city': 'Bengaluru',
          'experience_years': 6.0,
          'fixed_ctc': 3600000,
          'variable_ctc': 400000,
          'total_ctc': 4000000,
          'organizations': {'name': 'Arkio Technologies Pvt Ltd'},
        },
      ];

  @override
  Future<Map<String, dynamic>?> fetchMyReferralProfile() async => null;

  @override
  Future<List<Map<String, dynamic>>> fetchMyReferralRequests() async => const [];

  @override
  Future<Map<String, dynamic>> fetchCompanyDetails(int orgId) async => _orgDetails;

  @override
  Future<List<ScreeningQuestion>> fetchScreeningQuestions(int jobId) async => const [];

  @override
  Future<Map<String, dynamic>> fetchFollowingFeed({int limit = 30}) async => {
        'followed_orgs': const <OrganizationSummary>[],
        'followed_recruiters': const <OrgMemberItem>[],
        'following_posts': const <FeedPostItem>[],
        'following_jobs': const <JobPosting>[],
        'discover_posts': const <FeedPostItem>[],
      };
}

class _MockRecruiterRepo extends RecruiterRepository {
  _MockRecruiterRepo(super.client, this._apps, this._resdex);

  final List<JobApplicationItem> _apps;
  final List<ResdexCandidateItem> _resdex;

  @override
  Future<List<JobApplicationItem>> fetchJobApplications(int jobId) async => _apps;

  @override
  Future<List<Map<String, dynamic>>> fetchInternalNotes(int applicationId) async => const [];

  @override
  Future<List<ResdexCandidateItem>> searchResdex({
    required int orgId,
    String? query,
    List<String>? mustSkills,
    int? expMinMonths,
    int? expMaxMonths,
    num? ctcMax,
    int? noticeMaxDays,
    bool servingNoticeOnly = false,
    bool buyoutOnly = false,
    int? activeDays,
    String? city,
    bool tier1Only = false,
    bool verifiedSkillOnly = false,
    bool hasVideoOnly = false,
  }) async =>
      _resdex;
}

void main() {
  final sampleOrg = const OrganizationSummary(
    id: 7,
    slug: 'arkio-technologies-pvt-ltd',
    name: 'Arkio Technologies Pvt Ltd · İş & Tech Solutions 🚀',
    legalName: 'Arkio Technologies Private Limited',
    companyType: 'unicorn',
    industryName: 'Software Product & SaaS',
    headcountRange: '501-1000',
    hqCity: 'Bengaluru, Karnataka',
    about: 'Building AI-native hiring & multi-platform engineering suites across India.',
    perks: ['Health Insurance', 'ESOPs', 'Flexible Hours', 'WFH Stipend'],
    kycStatus: 'verified',
    avgRating: 4.5,
    reviewsCount: 342,
    followersCount: 1280,
    avgResponseHours: 12,
    responseRatePct: 94,
  );

  final sampleJob = JobPosting(
    id: 101,
    slug: 'staff-flutter-architect-101',
    organizationId: 7,
    companyName: sampleOrg.name,
    companyRating: 4.5,
    companyReviewsCount: 342,
    companyType: 'unicorn',
    companyKycStatus: 'verified',
    avgResponseHours: 12,
    responseRatePct: 94,
    title: 'Principal Flutter & Supabase Platform Architect (İ/Ş Stress Title 🚀)',
    departmentName: 'Engineering - Software & QA',
    industryName: 'Software Product & SaaS',
    roleCategory: 'Mobile & Full-Stack Architecture',
    jobType: 'hot_vacancy',
    employmentType: 'full_time',
    workMode: 'hybrid',
    expMinMonths: 48,
    expMaxMonths: 120,
    salaryMin: 3500000,
    salaryMax: 5800000,
    openingsCount: 3,
    cityNames: const ['Bengaluru', 'Hyderabad', 'Pune', 'Gurugram', 'Remote'],
    mustHaveSkills: const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'System Design', 'CI/CD'],
    goodToHaveSkills: const ['Riverpod', 'WebAssembly', 'Kubernetes'],
    descriptionMd: 'Architect responsive multi-platform applications used by millions of seekers & recruiters.',
    responsibilitiesMd: 'Lead mobile & web performance, design scalable RPCs, and mentor platform engineers.',
    perks: const ['ESOPs', 'Health Insurance', 'WFH Setup'],
    diversityTags: const ['Women Returnees', 'LGBTQ+ Inclusive'],
    noticePeriodMaxDays: 30,
    buyoutSupported: true,
    workShift: 'Flexible Shift',
    applicationDeadline: DateTime(2027, 3, 1),
    relocationAssistance: true,
    visaSponsored: true,
    premierInstitutesOnly: true,
    graduationYearMin: 2016,
    graduationYearMax: 2025,
    applicantsCount: 8,
    viewsCount: 145,
    lastRecruiterActivityAt: DateTime.now().subtract(const Duration(hours: 2)),
    publishedAt: DateTime.now().subtract(const Duration(hours: 4)),
  );

  final sampleBundle = SeekerProfileBundle(
    profile: CandidateProfile(
      userId: 'u-seeker',
      workStatus: 'experienced',
      headline: 'Staff Flutter & Cloud Architect | 7+ Years · İş & Unicode Ready 🚀',
      summary: 'Experienced engineer building ultra-fast Flutter apps backed by Supabase PostgreSQL.',
      currentDesignation: 'Staff Software Engineer',
      currentCompany: 'Arkio Labs Pvt Ltd',
      totalExperienceMonths: 84,
      currentCtcAmount: 3200000,
      expectedCtcAmount: 4800000,
      noticePeriodDays: 15,
      isServingNotice: true,
      noticeBuyoutNegotiable: true,
      currentCityName: 'Bengaluru',
      preferredCityNames: const ['Bengaluru', 'Hyderabad', 'Remote'],
      completenessScore: 94,
      careerPrefs: const {'department': 'Engineering - Software & QA', 'industry': 'Software Product & SaaS'},
      personalDetails: const {'gender': 'Prefer not to say', 'languages': ['English', 'Hindi', 'Turkish']},
      campusDetails: const {'college': 'IIT Madras', 'graduation_year': 2019},
    ),
    skills: const [
      CandidateSkill(id: 1, skillName: 'Flutter', proficiency: 'expert', isVerifiedBadge: true),
      CandidateSkill(id: 2, skillName: 'Supabase', proficiency: 'expert'),
      CandidateSkill(id: 3, skillName: 'PostgreSQL', proficiency: 'intermediate'),
    ],
    itSkills: const [
      CandidateItSkill(id: 1, skillName: 'Dart', version: '3.12', experienceMonths: 75),
    ],
    experiences: [
      CandidateExperience(
        id: 1,
        companyName: 'Arkio Labs India Pvt Ltd',
        designation: 'Staff Mobile Architect',
        departmentName: 'Engineering - Software & QA',
        industryName: 'Software Product & SaaS',
        annualCtcAmount: 3200000,
        isCurrent: true,
        startDate: DateTime(2022, 4, 1),
      ),
    ],
    careerBreaks: [
      CandidateCareerBreak(
        id: 1,
        reason: 'education_upskilling',
        startDate: DateTime(2021, 1, 1),
        endDate: DateTime(2021, 8, 1),
      ),
    ],
    educations: const [
      CandidateEducation(
        id: 1,
        level: 'graduation',
        degreeName: 'B.Tech Computer Science',
        specialization: 'Distributed Systems',
        instituteName: 'IIT Madras',
        isTier1Institute: true,
        startYear: 2015,
        passingYear: 2019,
        boardName: 'Autonomous',
        medium: 'English',
        gradeValue: '9.1',
      ),
    ],
    projects: const [
      CandidateProject(
        id: 1,
        title: 'Real-Time Multi-Tenant Hiring Engine',
        roleName: 'Lead Architect',
        associatedWith: 'Arkio Labs',
        teamSize: '6',
        description: 'Zero-latency search & ATS pipeline.',
        techStack: ['Flutter', 'PostgreSQL'],
      ),
    ],
    certifications: const [
      CandidateCertification(id: 1, title: 'Google Associate Cloud Engineer', issuer: 'Google Cloud'),
    ],
    resumes: const [
      CandidateResume(id: 1, title: 'Staff_Flutter_Resume_2026', storagePath: 'u/cv.pdf', fileName: 'cv.pdf', fileSizeBytes: 184000, isDefault: true),
    ],
    blockedCompanies: const [
      {'id': 1, 'blocked_term': 'Legacy Outsourcing Corp'},
    ],
    profileViewsCount: 18,
    recentViewers: const [
      {'organization_id': 7, 'organizations': {'name': 'Arkio Technologies Pvt Ltd'}},
    ],
    followedOrgsCount: 4,
    followedRecruitersCount: 6,
  );

  final sampleApp = JobApplicationItem(
    id: 501,
    jobId: 101,
    candidateId: 'u-seeker',
    organizationId: 7,
    jobTitle: sampleJob.title,
    companyName: sampleOrg.name,
    candidateName: 'Mehmet Yılmaz İŞĞ 🚀',
    candidateHeadline: 'Staff Flutter Architect · 7 Yrs · Immediate Joiner',
    candidateCity: 'Bengaluru',
    candidateExpMonths: 84,
    candidateNoticeDays: 15,
    candidateCtc: 3200000,
    isPriorityApplicant: true,
    matchScore: 92,
    stage: 'shortlisted',
    createdAt: DateTime.now().subtract(const Duration(days: 1)),
  );

  final sampleResdex = ResdexCandidateItem(
    userId: 'u-seeker',
    displayName: 'Mehmet Yılmaz İŞĞ 🚀',
    headline: 'Staff Flutter & Supabase Engineer | 15d Serving Notice',
    currentDesignation: 'Staff Software Engineer',
    currentCompany: 'Arkio Labs',
    totalExperienceMonths: 84,
    currentCtcAmount: 3200000,
    expectedCtcAmount: 4800000,
    noticePeriodDays: 15,
    isServingNotice: true,
    noticeBuyoutNegotiable: true,
    currentCityName: 'Bengaluru',
    preferredCityNames: const ['Bengaluru', 'Hyderabad', 'Remote'],
    skillsFlat: 'Flutter, Dart, Supabase, PostgreSQL, Riverpod',
    completenessScore: 94,
    isSpotlightActive: true,
    hasVideoIntro: true,
    hasVerifiedBadge: true,
    isTier1Edu: true,
    profileRefreshedAt: DateTime.now().subtract(const Duration(hours: 3)),
  );

  final sampleNvite = NviteItem(
    id: 1,
    jobId: 101,
    organizationId: 7,
    jobTitle: sampleJob.title,
    companyName: sampleOrg.name,
    message: 'Hi! Your verified Flutter & Supabase profile stood out for our Staff Architect opening.',
    sentAt: DateTime.now().subtract(const Duration(hours: 6)),
  );

  final sampleInterview = InterviewItem(
    id: 1,
    applicationId: 501,
    jobId: 101,
    organizationId: 7,
    candidateId: 'u-seeker',
    roundTitle: 'System Design & Live Coding',
    mode: 'video',
    meetingLinkOrVenue: 'https://meet.naukrinext.in/room-42',
    jobTitle: sampleJob.title,
    companyName: sampleOrg.name,
    proposedSlots: [
      {'start_at': DateTime.now().add(const Duration(days: 1)).toIso8601String()},
      {'start_at': DateTime.now().add(const Duration(days: 2)).toIso8601String()},
    ],
  );

  final sampleAssessment = const SkillAssessmentItem(
    id: 1,
    skillName: 'Flutter & Dart',
    title: 'Production Flutter Architecture Badge',
    description: 'Validates Riverpod state, responsive multi-tier UI, and isolate performance.',
    durationMinutes: 15,
    passScorePct: 70,
  );

  final sampleMini = const CmsMiniItem(
    id: 1,
    kind: 'campus_contest',
    title: 'Naukri Campus AI & Flutter Hackathon 2026',
    subtitle: 'Win fast-track interviews with 40+ KYC-verified unicorns',
    tag: 'CAMPUS',
  );

  final sampleRecruiter = const OrgMemberItem(
    id: 11,
    organizationId: 7,
    userId: 'u-rec',
    displayName: 'Priya Menon · Lead TA',
    designation: 'Head of Engineering Hiring',
    bio: 'Hiring staff mobile, AI & backend builders across Bengaluru & Remote.',
    hiringDomains: ['Flutter', 'AI/ML', 'Distributed Systems'],
    followersCount: 840,
    orgName: 'Arkio Technologies Pvt Ltd',
    activeJobsCount: 6,
    postsCount: 14,
  );

  final seekerAuth = const AuthSessionState(
    isLoading: false,
    profile: AppProfile(
      id: 'u-seeker',
      fullName: 'Mehmet Yılmaz İŞĞ',
      email: 'mehmet@example.com',
      activeRole: 'seeker',
      roles: ['seeker'],
    ),
  );

  final recruiterAuth = AuthSessionState(
    isLoading: false,
    profile: const AppProfile(
      id: 'u-rec',
      fullName: 'Priya Menon',
      email: 'priya@arkio.io',
      activeRole: 'recruiter',
      roles: ['recruiter'],
    ),
    activeOrg: sampleOrg,
    orgRole: 'owner',
  );

  final adminAuth = const AuthSessionState(
    isLoading: false,
    profile: AppProfile(
      id: 'u-admin',
      fullName: 'Kavya Nair',
      email: 'admin@naukrinext.in',
      activeRole: 'admin',
      roles: ['super_admin'],
    ),
  );

  final dummyClient = SupabaseClient(
    'https://example.supabase.co',
    'dummy-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  tearDownAll(() async {
    await dummyClient.dispose();
  });

  List<Override> buildOverrides(
    AuthSessionState session, {
    bool emptyNvites = false,
    bool showAnnouncement = false,
  }) {
    return [
      supabaseClientProvider.overrideWithValue(dummyClient),
      authControllerProvider.overrideWith(() => _FixedAuth(session)),
      unreadNotificationsProvider.overrideWith((ref) => Stream.value(const [])),
      taxonomyProvider.overrideWith((ref) async => const TaxonomyBundle(
            skills: ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'Python', 'React', 'AWS'],
            cities: ['Bengaluru', 'Hyderabad', 'Pune', 'Mumbai', 'Remote'],
            industries: ['Software Product & SaaS', 'FinTech & Banking', 'AI & DeepTech'],
            departments: ['Engineering - Software & QA', 'Product Management', 'Data Science & AI'],
            institutes: ['IIT Madras', 'NIT Surathkal', 'BITS Pilani'],
          )),
      seekerRepositoryProvider.overrideWithValue(_MockSeekerRepo(dummyClient, [sampleJob], {
        'is_following': false,
        'followers_count': 1280,
        'reviews': const [],
        'salaries': const [],
        'interviews': const [],
        'jobs': [sampleJob],
        'posts': const [],
        'referrers': const [],
      })),
      recruiterRepositoryProvider.overrideWithValue(_MockRecruiterRepo(dummyClient, [sampleApp], [sampleResdex])),
      seekerProfileBundleProvider.overrideWith(() => _FixedBundle(sampleBundle)),
      seekerDashboardJobsProvider.overrideWith(() => _FixedDashJobs([sampleJob])),
      jobSearchCacheProvider.overrideWith(() => _FixedSearchCache([sampleJob])),
      resdexCacheProvider.overrideWith(() => _FixedResdexCache([sampleResdex])),
      seekerSavedJobsProvider.overrideWith((ref) async => [sampleJob]),
      seekerApplicationsProvider.overrideWith((ref) async => [sampleApp]),
      seekerInterviewsProvider.overrideWith((ref) async => [sampleInterview]),
      seekerJobOffersProvider.overrideWith((ref) async => const []),
      seekerNvitesProvider.overrideWith((ref) async => emptyNvites ? const [] : [sampleNvite]),
      seekerConversationsProvider.overrideWith((ref) async => const []),
      seekerCompaniesProvider.overrideWith((ref) async => [sampleOrg]),
      seekerAssessmentsProvider.overrideWith((ref) async => [sampleAssessment]),
      seekerOffersProvider.overrideWith((ref) async => const []),
      cmsMinisProvider.overrideWith((ref) async => [sampleMini]),
      seekerPublicRecruitersProvider.overrideWith((ref) async => [sampleRecruiter]),
      seekerFollowedRecruitersProvider.overrideWith((ref) async => {'u-rec'}),
      recruiterCreditsProvider.overrideWith((ref) async => const CreditBalanceMap(jobPost: 5, hotVacancy: 2, resdexUnlock: 20, nvite: 30, aiMatch: 15)),
      recruiterOrgJobsProvider.overrideWith((ref) async => [sampleJob]),
      recruiterInterviewsProvider.overrideWith((ref) async => [sampleInterview]),
      recruiterTalentPoolsProvider.overrideWith((ref) async => const []),
      recruiterQrDrivesProvider.overrideWith((ref) async => const []),
      recruiterOrgFeedProvider.overrideWith((ref) async => const {'org_followers_count': 42, 'my_followers_count': 18, 'posts': <FeedPostItem>[]}),
      recruiterJobApplicationsProvider.overrideWith((ref, id) async => [sampleApp]),
      recruiterVendorLinksProvider.overrideWith((ref, id) async => const []),
      recruiterFunnelCountsProvider.overrideWith((ref, id) async => const {'total': 8, 'applied': 4, 'shortlisted': 2, 'tech_round': 1, 'offered': 1, 'hired': 0}),
      recruiterPlansProvider.overrideWith((ref) async => const [
        {'id': 1, 'name': 'Growth Hiring Suite', 'audience': 'recruiter', 'price_inr': 9999, 'is_active': true, 'features': ['20 Resdex Unlocks', '5 Job Posts']},
      ]),
      recruiterCreditLedgerProvider.overrideWith((ref, id) async => const []),
      recruiterOrgReviewsProvider.overrideWith((ref, id) async => const []),
      platformAnnouncementProvider.overrideWith((ref) async => showAnnouncement
          ? const {'enabled': true, 'title': 'Hiring Drive', 'message': 'Q4 Campus Hiring Live Now'}
          : const {'enabled': false, 'title': '', 'message': ''}),
      platformMaintenanceProvider.overrideWith((ref) async => const {'read_only_mode': false}),
      seekerSavedAlertsProvider.overrideWith((ref) async => const [
            {
              'id': 1,
              'name': 'Staff Flutter Bengaluru Alert',
              'query_text': 'Flutter Supabase',
              'frequency': 'daily',
              'filter_payload': {'city': 'Bengaluru'},
            },
          ]),
      seekerSalaryBenchmarksProvider.overrideWith((ref) async => const [
            {
              'id': 1,
              'organization_id': 7,
              'role_title': 'Staff Flutter Architect',
              'city': 'Bengaluru',
              'experience_years': 6.0,
              'fixed_ctc': 3600000,
              'variable_ctc': 400000,
              'total_ctc': 4000000,
              'organizations': {'name': 'Arkio Technologies Pvt Ltd'},
            },
          ]),
      seekerMyReferralProfileProvider.overrideWith((ref) async => null),
      seekerMyReferralRequestsProvider.overrideWith((ref) async => const []),
      recruiterSavedResdexSearchesProvider.overrideWith((ref) async => const [
            {
              'id': 1,
              'name': 'Senior Flutter Immediate',
              'boolean_query': 'Flutter AND Supabase',
              'filters': {'city': 'Bengaluru', 'exp_min_yrs': 3, 'notice_max': 30},
            },
          ]),
      recruiterScorecardsProvider.overrideWith((ref) async => const []),
      recruiterConversationsProvider.overrideWith((ref) async => const []),
      recruiterTeamMembersProvider.overrideWith((ref) async => const []),
      recruiterOffersProvider.overrideWith((ref) async => const []),
      adminStatsProvider.overrideWith((ref) async => const {
        'total_users': 140,
        'total_seekers': 110,
        'total_orgs': 18,
        'verified_orgs': 14,
        'pending_kyc': 4,
        'active_jobs': 32,
        'flagged_jobs': 2,
        'total_applications': 210,
        'open_fraud_reports': 1,
        'revenue_inr': 84000,
      }),
      adminOrgsProvider.overrideWith((ref) async => const []),
      adminJobsProvider.overrideWith((ref) async => const []),
      adminCreditLedgerProvider.overrideWith((ref) async => const []),
      adminUsersProvider.overrideWith((ref) async => const []),
      adminSkillsProvider.overrideWith((ref) async => const []),
      adminLocationsProvider.overrideWith((ref) async => const []),
      adminIndustriesProvider.overrideWith((ref) async => const []),
      adminDepartmentsProvider.overrideWith((ref) async => const []),
      adminRolesMasterProvider.overrideWith((ref) async => const []),
      adminInstitutesProvider.overrideWith((ref) async => const []),
      adminAssessmentsProvider.overrideWith((ref) async => const []),
      adminCmsMinisProvider.overrideWith((ref) async => const []),
      adminFeatureFlagsProvider.overrideWith((ref) async => const {'ai_ats_match': true, 'anti_ghost_pulse': true}),
      adminAnnouncementProvider.overrideWith((ref) async => const {'enabled': false, 'title': '', 'message': ''}),
      adminPlansProvider.overrideWith((ref) async => const []),
      adminPromoCodesProvider.overrideWith((ref) async => const []),
      adminFraudReportsProvider.overrideWith((ref) async => const []),
      adminReviewsProvider.overrideWith((ref) async => const []),
      adminSalariesProvider.overrideWith((ref) async => const []),
      adminFeedPostsProvider.overrideWith((ref) async => const []),
      adminAuditLogsProvider.overrideWith((ref) async => const []),
      adminLivePulseProvider.overrideWith((ref) async => const {
            'latency_ms': 24,
            'candidates_80_plus': 85,
            'total_candidates_sampled': 100,
            'resumes_total': 90,
            'resumes_pending_parse': 3,
            'interviews_total': 18,
            'active_jobs_sampled': 32,
            'liquidity_ratio': 3.4,
            'city_breakdown': [
              {'city': 'Bengaluru', 'jobs': 16, 'candidates': 48},
              {'city': 'Remote', 'jobs': 10, 'candidates': 22},
            ],
          }),
      adminCandidatesDeepProvider.overrideWith((ref) async => const []),
      adminWalkinDrivesProvider.overrideWith((ref) async => const []),
      adminSystemSettingProvider.overrideWith((ref, key) async => const {}),
    ];
  }

  final personas = <_PersonaSpec>[
    const _PersonaSpec(name: 'Sven_iPhoneSE_320_1.6x', size: Size(320, 640), textScale: 1.6),
    const _PersonaSpec(name: 'Grace_Pixel7_390_2.0x', size: Size(390, 844), textScale: 2.0),
    const _PersonaSpec(name: 'Layla_Arabic_RTL_390', size: Size(390, 844), textScale: 1.15, textDirection: TextDirection.rtl),
    const _PersonaSpec(name: 'Lucia_Tablet_800', size: Size(800, 1280), textScale: 1.0),
    const _PersonaSpec(name: 'Desktop_Wide_1280', size: Size(1280, 800), textScale: 1.0),
  ];

  final screens = <(String, AuthSessionState, Widget Function())>[
    ('AuthPortalPage', const AuthSessionState(isLoading: false), () => const AuthPortalPage(initialMode: 'register')),
    ('SeekerOnboardingWizard', seekerAuth, () => const SeekerOnboardingWizard()),
    ('RecruiterOnboardingPage', recruiterAuth, () => const RecruiterOnboardingPage()),
    ('SeekerHomePage', seekerAuth, () => const SeekerHomePage()),
    ('JobSearchPage', seekerAuth, () => const JobSearchPage()),
    ('JobDetailPanel', seekerAuth, () => SingleChildScrollView(padding: const EdgeInsets.all(14), child: JobDetailPanel(job: sampleJob))),
    ('SeekerProfilePage', seekerAuth, () => const SeekerProfilePage()),
    ('SeekerApplicationsPage', seekerAuth, () => const SeekerApplicationsPage()),
    ('SeekerInboxPage', seekerAuth, () => const SeekerInboxPage()),
    ('CompaniesDirectoryPage', seekerAuth, () => const CompaniesDirectoryPage()),
    ('SkillAssessmentsPage', seekerAuth, () => const SkillAssessmentsPage()),
    ('OfferVaultPage', seekerAuth, () => const OfferVaultPage()),
    ('CampusPathfinderPage', seekerAuth, () => const CampusPathfinderPage()),
    ('RecruiterDashboardPage', recruiterAuth, () => const RecruiterDashboardPage()),
    ('PostJobPage', recruiterAuth, () => const PostJobPage()),
    ('ResdexSearchPage', recruiterAuth, () => const ResdexSearchPage()),
    ('RecruiterAtsPage', recruiterAuth, () => const RecruiterAtsPage()),
    ('RecruiterInboxOffersPage', recruiterAuth, () => const RecruiterInboxOffersPage()),
    ('TalentPoolsVendorsQrPage', recruiterAuth, () => const TalentPoolsVendorsQrPage()),
    ('RecruiterBillingAnalyticsPage', recruiterAuth, () => const RecruiterBillingAnalyticsPage()),
    ('AdminCommandCenterPage', adminAuth, () => const AdminCommandCenterPage()),
    ('AdminOrgsKycPage', adminAuth, () => const AdminOrgsKycPage()),
    ('AdminJobsModerationPage', adminAuth, () => const AdminJobsModerationPage()),
    ('AdminUsersGovernancePage', adminAuth, () => const AdminUsersGovernancePage()),
    ('AdminBillingLedgerPage', adminAuth, () => const AdminBillingLedgerPage()),
    ('AdminTaxonomyCmsPage', adminAuth, () => const AdminTaxonomyCmsPage()),
    ('AdminAssessmentsCmsPage', adminAuth, () => const AdminAssessmentsCmsPage()),
    ('AdminModerationInboxPage', adminAuth, () => const AdminModerationInboxPage()),
    ('AdminCommsEnginePage', adminAuth, () => const AdminCommsEnginePage()),
    ('AdminRbacSecurityPage', adminAuth, () => const AdminRbacSecurityPage()),
    ('AdminSettingsAuditPage', adminAuth, () => const AdminSettingsAuditPage()),
  ];

  testWidgets('Admin console is completely hidden & blocked for non-admin sessions', (tester) async {
    expect(resolvePortalRedirect(auth: const AuthSessionState(isLoading: false), matchedLocation: '/admin'), '/auth');
    expect(resolvePortalRedirect(auth: seekerAuth, matchedLocation: '/admin'), '/seeker');
    expect(resolvePortalRedirect(auth: seekerAuth, matchedLocation: '/admin/comms'), '/seeker');
    expect(resolvePortalRedirect(auth: recruiterAuth, matchedLocation: '/admin/rbac'), '/recruiter');
    expect(resolvePortalRedirect(auth: recruiterAuth, matchedLocation: '/admin/billing'), '/recruiter');
    expect(resolvePortalRedirect(auth: adminAuth, matchedLocation: '/seeker'), '/admin');
    expect(resolvePortalRedirect(auth: adminAuth, matchedLocation: '/admin/billing'), isNull);
    expect(resolvePortalRedirect(auth: adminAuth, matchedLocation: '/admin/comms'), isNull);
    expect(resolvePortalRedirect(auth: adminAuth, matchedLocation: '/admin/rbac'), isNull);

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(const AuthSessionState(isLoading: false)),
        child: const MaterialApp(home: AuthPortalPage(initialMode: 'login')),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Admin'), findsNothing);
    expect(find.textContaining('ADMIN CONSOLE'), findsNothing);
  });

  testWidgets('Google sign-in is hidden on Android', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(const AuthSessionState(isLoading: false)),
        child: const MaterialApp(home: AuthPortalPage(initialMode: 'login')),
      ),
    );
    await tester.pump();

    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.text('Login to Naukri Next'), findsOneWidget);
  });

  testWidgets('Mobile Inbox empty states are centered & tabs do not clip horizontally', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(seekerAuth, emptyNvites: true),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: AdaptivePortalShell(
            portalName: 'JOB SEEKER',
            currentRoute: '/seeker/inbox',
            destinations: const [
              AdaptiveNavDestination(label: 'Home', icon: LucideIcons.briefcase, route: '/seeker'),
              AdaptiveNavDestination(label: 'Inbox', icon: LucideIcons.mailCheck, route: '/seeker/inbox'),
            ],
            child: const SeekerInboxPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    final emptyFinder = find.text('No NVites Yet');
    expect(emptyFinder, findsOneWidget);
    final center = tester.getCenter(emptyFinder);
    expect(center.dx, closeTo(195.0, 24.0));
    expect(center.dy, greaterThan(250.0));
    expect(tester.getBottomRight(find.text('Messages')).dx, lessThanOrEqualTo(390.0));
  });

  testWidgets('Multi-persona mobile-agent-testers matrix across all 30 screens (320px/2.0x/RTL/Tablet/Desktop)', (tester) async {
    final errorsFound = <String>[];

    for (final persona in personas) {
      tester.view.physicalSize = persona.size;
      tester.view.devicePixelRatio = 1.0;

      for (final (screenName, session, builder) in screens) {
        final captured = <String>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          final full = details.toString();
          final widgetLine = RegExp(r'file:///[^\n\r]+\.dart:\d+:\d+').firstMatch(full)?.group(0) ?? '';
          final head = details.exceptionAsString().split('\n').first;
          captured.add('$head ${widgetLine.isEmpty ? "" : "@ $widgetLine"}');
        };

        try {
          final isAdminSession = session.profile?.activeRole == 'admin';
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: buildOverrides(session),
              child: MaterialApp(
                theme: NaukriTheme.light,
                builder: (ctx, child) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(persona.textScale)),
                  child: Directionality(textDirection: persona.textDirection, child: child!),
                ),
                home: isAdminSession
                    ? AdminDashboardShell(
                        currentRoute: '/admin',
                        child: builder(),
                      )
                    : AdaptivePortalShell(
                        portalName: 'TEST',
                        currentRoute: session.profile?.activeRole == 'recruiter' ? '/recruiter' : '/seeker',
                        destinations: const [
                          AdaptiveNavDestination(label: 'Home', icon: LucideIcons.house, route: '/seeker'),
                          AdaptiveNavDestination(label: 'Profile', icon: LucideIcons.user, route: '/seeker/profile'),
                        ],
                        child: builder(),
                      ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
        } finally {
          FlutterError.onError = prevOnError;
        }

        if (captured.isNotEmpty) {
          for (final msg in captured) {
            errorsFound.add('[${persona.name}] $screenName -> $msg');
          }
        }
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    }

    if (errorsFound.isNotEmpty) {
      fail('Found ${errorsFound.length} layout/runtime issue(s):\n${errorsFound.join('\n')}');
    }
  });

  testWidgets('New Naukri parity features work cleanly (Stealth Sheet, Alerts, Market Salary, AI Mock Interview, Announcement)', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Stealth Sheet Mode on JobSearchPage + Global Broadcast Banner
    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(seekerAuth, showAnnouncement: true),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: AdaptivePortalShell(
            portalName: 'JOB SEEKER',
            currentRoute: '/seeker/search',
            destinations: const [
              AdaptiveNavDestination(label: 'Jobs', icon: LucideIcons.search, route: '/seeker/search'),
            ],
            child: const JobSearchPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.textContaining('Q4 Campus Hiring Live Now'), findsOneWidget);
    expect(find.text('Stealth Sheet'), findsOneWidget);
    await tester.tap(find.text('Stealth Sheet'));
    await tester.pump();
    expect(find.text('Role Title'), findsOneWidget);
    expect(find.text('J-101'), findsOneWidget);

    // 2. Saved Jobs & Job Alerts Tabs on SeekerApplicationsPage
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: SeekerApplicationsPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Saved (1)'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);
    await tester.tap(find.text('Alerts'));
    await tester.pumpAndSettle();
    expect(find.text('Staff Flutter Bengaluru Alert'), findsOneWidget);

    // 3. AmbitionBox Market Salary Insights on OfferVaultPage
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: OfferVaultPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Market Salary Insights & Role Benchmarks'), findsOneWidget);
    expect(find.text('Market Average'), findsOneWidget);

    // 4. Skill-Gap Pathfinder & AI Mock Interview Evaluator
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: CampusPathfinderPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('AI Mock Interview Practice Coach'), findsOneWidget);
    expect(find.textContaining('Profile Skill Readiness:'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'We used Riverpod select, const leaf widgets, LayoutBuilder split views, Sliver virtualization, and reduced frame latency by 45 ms.',
    );
    await tester.ensureVisible(find.text('Evaluate Answer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Evaluate Answer'));
    await tester.pump();
    expect(find.textContaining('Mock Interview Rubric Score:'), findsOneWidget);

    // 5. Recruiter Resdex Saved Searches Pill Strip & Filters
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: ResdexSearchPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('Save Search'), findsOneWidget);
    expect(find.text('Senior Flutter Immediate'), findsOneWidget);
  });

  testWidgets('Pure-white Admin suite renders all 11 modules & interactive tabs cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: buildOverrides(adminAuth),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: const AdminDashboardShell(
            currentRoute: '/admin',
            child: AdminCommandCenterPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('ALLOCATED ADMIN OPERATIONS'), findsOneWidget);
    expect(find.text('Live Operational Pulse & Conversion Funnel'), findsOneWidget);
    expect(find.text('Command & Telemetry'), findsWidgets);
    expect(find.text('Comms & DLT Engine'), findsOneWidget);
    expect(find.text('RBAC & Maker-Checker'), findsOneWidget);

    // Check narrow mobile tabs across upgraded Admin modules
    tester.view.physicalSize = const Size(390, 844);
    for (final (widget, tabLabel) in <(Widget, String)>[
      (const AdminOrgsKycPage(), 'Domains, Hierarchy & SSO'),
      (const AdminJobsModerationPage(), 'Walk-In Drives & ATS Sync'),
      (const AdminUsersGovernancePage(), 'BGV & Subsidiary Blocklist'),
      (const AdminCommsEnginePage(), 'Throttling & Suppression'),
      (const AdminRbacSecurityPage(), 'Maker-Checker Queue'),
      (const AdminSettingsAuditPage(), 'B2B API Keys & Webhooks'),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: buildOverrides(adminAuth),
          child: MaterialApp(
            theme: NaukriTheme.light,
            home: AdminDashboardShell(currentRoute: '/admin', child: widget),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text(tabLabel), findsOneWidget);
      await tester.ensureVisible(find.text(tabLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tabLabel));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Saved Jobs entry points & Withdraw/Delete confirmation dialogs work cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. JobSearchPage displays prominent Saved (1) toggle beside Stealth Sheet & filters to saved jobs
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: JobSearchPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Saved (1)'), findsOneWidget);
    await tester.tap(find.text('Saved (1)'));
    await tester.pump();
    expect(find.text('1 Job Saved'), findsOneWidget);

    // 2. SeekerApplicationsPage(initialTabIndex: 1) lands directly on Saved Jobs tab
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: SeekerApplicationsPage(initialTabIndex: 1))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Applied (1)'), findsOneWidget);
    expect(find.text('Saved (1)'), findsOneWidget);
    expect(find.byTooltip('Remove from Saved'), findsOneWidget);

    // Remove from Saved asks confirmation dialog
    await tester.tap(find.byTooltip('Remove from Saved'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Saved Job?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Remove Saved Job?'), findsNothing);

    // Withdraw on Applied tab asks confirmation dialog before acting
    await tester.tap(find.text('Applied (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Withdraw'), findsOneWidget);
    await tester.tap(find.text('Withdraw'));
    await tester.pumpAndSettle();
    expect(find.text('Withdraw Application?'), findsOneWidget);
    expect(find.text('Withdraw Application'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Withdraw Application?'), findsNothing);
  });

  testWidgets('Upgraded Recruiter RMS Studio shell, role blueprints, Resdex presets & ATS confirmations work cleanly', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. RecruiterDashboardShell + RecruiterDashboardPage renders pure-white sidebar nav & KPI workspace
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: RecruiterDashboardShell(
            currentRoute: '/recruiter',
            child: const RecruiterDashboardPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('RMS STUDIO'), findsOneWidget);
    expect(find.text('Workspace Home'), findsWidgets);
    expect(find.text('Managed Job Requisitions'), findsOneWidget);
    expect(find.text('Clone'), findsOneWidget);
    expect(find.text('Bump Rank'), findsOneWidget);

    // 2. PostJobPage 1-Click Role Blueprint auto-fills title cleanly
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: PostJobPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('1-Click Role Blueprints (Fast Start)'), findsOneWidget);
    await tester.tap(find.text('Flutter Architect'));
    await tester.pumpAndSettle();
    expect(find.text('Staff Flutter & Supabase Architect'), findsOneWidget);

    // 3. ResdexSearchPage displays Quick Presets & asks confirmation before spending Resdex Credit
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: ResdexSearchPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Immediate Joiners'), findsOneWidget);
    expect(find.text('Unlock Contact (1 Cr)'), findsOneWidget);
    await tester.tap(find.text('Unlock Contact (1 Cr)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Unlock '), findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // 4. RecruiterAtsPage renders AI Shortlist >=80%, Copy CSV, and Mark Hired confirm
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: RecruiterAtsPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('AI Shortlist >=80%'), findsOneWidget);
    expect(find.text('Copy CSV'), findsOneWidget);

    // 5. RecruiterInboxOffersPage renders Chat, Offers & Team tabs cleanly
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(theme: NaukriTheme.light, home: const Scaffold(body: RecruiterInboxOffersPage())),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Candidate Chat (0)'), findsOneWidget);
    expect(find.text('Released Offers (0)'), findsOneWidget);
    expect(find.text('Hiring Team (0)'), findsOneWidget);
  });

  testWidgets('Recruiter Mobile shell avoids status-bar overlap & shows Royal Blue Home hero + clean Analytics', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Mobile sub-route (/recruiter/ats) shifts _RecruiterTopHeader below status bar top inset (44px)
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 44)),
          child: MaterialApp(
            theme: NaukriTheme.light,
            home: const RecruiterDashboardShell(
              currentRoute: '/recruiter/ats',
              child: RecruiterAtsPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('RMS ATS Pipeline'), findsOneWidget);
    expect(tester.getTopLeft(find.text('RMS ATS Pipeline')).dy, greaterThanOrEqualTo(44.0));
    expect(find.text('AI Shortlist >=80%'), findsOneWidget);

    // 2. Mobile Home (/recruiter) hides _RecruiterTopHeader and renders Royal Blue Hero inside SafeArea
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 44)),
          child: MaterialApp(
            theme: NaukriTheme.light,
            home: const RecruiterDashboardShell(
              currentRoute: '/recruiter',
              child: RecruiterDashboardPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('HIRING COMMAND'), findsNothing);
    expect(find.text('NaukriNext', findRichText: true), findsOneWidget);
    expect(tester.getTopLeft(find.text('NaukriNext', findRichText: true)).dy, greaterThanOrEqualTo(44.0));
    expect(find.text('Managed Job Requisitions'), findsOneWidget);

    // 3. Mobile Analytics & Billing renders clean single-line TabBar + 2-column KPI grid
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(recruiterAuth),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: const Scaffold(body: RecruiterBillingAnalyticsPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('Hiring Funnel'), findsOneWidget);
    expect(find.text('Plans & Credit Ledger'), findsOneWidget);
    expect(find.text('Microsite & Reviews'), findsOneWidget);
    expect(find.text('Live Organization Hiring Funnel'), findsOneWidget);
    expect(find.text('Total Applicants'), findsOneWidget);
  });

  testWidgets('Admin Mobile shell avoids status-bar overlap, renders Bottom NavigationBar & Royal Blue Home Hero', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Mobile Admin sub-route (/admin/orgs) shifts _AdminTopHeader below 44px status bar inset + shows 5-tab NavigationBar
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(adminAuth),
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 44)),
          child: MaterialApp(
            theme: NaukriTheme.light,
            home: const AdminDashboardShell(
              currentRoute: '/admin/orgs',
              child: AdminOrgsKycPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('Employers & KYC'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Employers & KYC')).dy, greaterThanOrEqualTo(44.0));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Orgs'), findsOneWidget);
    expect(find.text('Jobs'), findsOneWidget);
    expect(find.text('Billing'), findsOneWidget);
    expect(find.text('Trust'), findsOneWidget);

    // 2. Mobile Admin Home (/admin) hides _AdminTopHeader, keeps Bottom NavigationBar & renders Royal Blue Hero in SafeArea
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(adminAuth),
        child: MediaQuery(
          data: const MediaQueryData(size: Size(390, 844), padding: EdgeInsets.only(top: 44)),
          child: MaterialApp(
            theme: NaukriTheme.light,
            home: const AdminDashboardShell(
              currentRoute: '/admin',
              child: AdminCommandCenterPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('1. EXECUTIVE'), findsNothing);
    expect(find.text('NaukriNext', findRichText: true), findsOneWidget);
    expect(tester.getTopLeft(find.text('NaukriNext', findRichText: true)).dy, greaterThanOrEqualTo(44.0));
    expect(find.text('ALLOCATED ADMIN OPERATIONS'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('Seeker Mobile JobSearchPage & JobDetailPage render single AppBar, horizontal filter rail & sticky Apply bar', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. Mobile JobSearchPage renders sleek horizontal filter pills (Filters, Remote, Saved, Save Alert, Stealth Sheet)
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: AdaptivePortalShell(
            portalName: 'JOB SEEKER & CAMPUS',
            currentRoute: '/seeker/search',
            destinations: const [
              AdaptiveNavDestination(label: 'Home', icon: LucideIcons.house, route: '/seeker'),
              AdaptiveNavDestination(label: 'Jobs', icon: LucideIcons.briefcase, route: '/seeker/search'),
              AdaptiveNavDestination(label: 'Applies', icon: LucideIcons.fileCheck, route: '/seeker/applications'),
              AdaptiveNavDestination(label: 'Inbox', icon: LucideIcons.messageSquare, route: '/seeker/inbox'),
              AdaptiveNavDestination(label: 'Profile', icon: LucideIcons.user, route: '/seeker/profile'),
            ],
            child: const JobSearchPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('Remote'), findsOneWidget);
    expect(find.text('Saved (1)'), findsOneWidget);
    expect(find.text('Save Alert'), findsOneWidget);
    expect(find.text('Stealth Sheet'), findsOneWidget);

    // 2. Mobile JobDetailPage inside AdaptivePortalShell renders ONLY 1 AppBar (no double header) & sticky bottom Apply CTA
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: buildOverrides(seekerAuth),
        child: MaterialApp(
          theme: NaukriTheme.light,
          home: AdaptivePortalShell(
            portalName: 'JOB SEEKER & CAMPUS',
            currentRoute: '/seeker/jobs/${sampleJob.id}',
            showHeaderSearch: true,
            destinations: const [
              AdaptiveNavDestination(label: 'Home', icon: LucideIcons.house, route: '/seeker'),
              AdaptiveNavDestination(label: 'Jobs', icon: LucideIcons.briefcase, route: '/seeker/search'),
              AdaptiveNavDestination(label: 'Applies', icon: LucideIcons.fileCheck, route: '/seeker/applications'),
              AdaptiveNavDestination(label: 'Inbox', icon: LucideIcons.messageSquare, route: '/seeker/inbox'),
              AdaptiveNavDestination(label: 'Profile', icon: LucideIcons.user, route: '/seeker/profile'),
            ],
            child: JobDetailPage(jobId: sampleJob.id, initialJob: sampleJob),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byIcon(LucideIcons.arrowLeft), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Apply Now'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('AI ATS Resume Diff'), findsOneWidget);
  });
}
