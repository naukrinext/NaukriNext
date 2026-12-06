class OrganizationSummary {
  const OrganizationSummary({
    required this.id,
    required this.slug,
    required this.name,
    this.legalName = '',
    this.logoUrl,
    this.bannerUrl,
    this.websiteUrl,
    this.officialDomain = '',
    this.isAgency = false,
    this.companyType = 'startup',
    this.industryName = '',
    this.headcountRange = '',
    this.hqCity = '',
    this.about = '',
    this.perks = const [],
    this.kycStatus = 'pending',
    this.avgRating = 0,
    this.reviewsCount = 0,
    this.followersCount = 0,
    this.avgResponseHours = 24,
    this.responseRatePct = 85,
  });

  final int id;
  final String slug;
  final String name;
  final String legalName;
  final String? logoUrl;
  final String? bannerUrl;
  final String? websiteUrl;
  final String officialDomain;
  final bool isAgency;
  final String companyType;
  final String industryName;
  final String headcountRange;
  final String hqCity;
  final String about;
  final List<String> perks;
  final String kycStatus;
  final num avgRating;
  final int reviewsCount;
  final int followersCount;
  final num avgResponseHours;
  final num responseRatePct;

  bool get isVerified => kycStatus == 'verified';

  factory OrganizationSummary.fromMap(Map<String, dynamic> m) => OrganizationSummary(
        id: (m['id'] as num).toInt(),
        slug: m['slug']?.toString() ?? '',
        name: m['name']?.toString() ?? '',
        legalName: m['legal_name']?.toString() ?? '',
        logoUrl: m['logo_url']?.toString(),
        bannerUrl: m['banner_url']?.toString(),
        websiteUrl: m['website_url']?.toString(),
        officialDomain: m['official_domain']?.toString() ?? '',
        isAgency: m['is_agency'] == true,
        companyType: m['company_type']?.toString() ?? 'startup',
        industryName: m['industry_name']?.toString() ?? '',
        headcountRange: m['headcount_range']?.toString() ?? '',
        hqCity: m['hq_city']?.toString() ?? '',
        about: m['about']?.toString() ?? '',
        perks: List<String>.from(m['perks'] ?? const []),
        kycStatus: m['kyc_status']?.toString() ?? 'pending',
        avgRating: (m['avg_rating'] as num?) ?? 0,
        reviewsCount: (m['reviews_count'] as num?)?.toInt() ?? 0,
        followersCount: (m['followers_count'] as num?)?.toInt() ?? 0,
        avgResponseHours: (m['avg_response_hours'] as num?) ?? 24,
        responseRatePct: (m['response_rate_pct'] as num?) ?? 85,
      );
}

class JobPosting {
  const JobPosting({
    required this.id,
    required this.slug,
    required this.organizationId,
    required this.companyName,
    this.companyLogoUrl,
    this.companyRating = 0,
    this.companyReviewsCount = 0,
    this.companyType = 'startup',
    this.companyKycStatus = 'verified',
    this.companyIsAgency = false,
    this.avgResponseHours = 24,
    this.responseRatePct = 85,
    this.clientOrgName,
    this.postedBy,
    required this.title,
    this.departmentName = 'Engineering',
    this.industryName = 'Software Product & SaaS',
    this.roleCategory = 'Software Development',
    this.jobType = 'standard',
    this.employmentType = 'full_time',
    this.workMode = 'hybrid',
    this.expMinMonths = 0,
    this.expMaxMonths = 60,
    this.salaryMin = 0,
    this.salaryMax = 0,
    this.salaryCurrency = 'INR',
    this.hideSalary = false,
    this.openingsCount = 1,
    this.cityNames = const [],
    this.mustHaveSkills = const [],
    this.goodToHaveSkills = const [],
    this.educationReqs = const [],
    this.descriptionMd = '',
    this.responsibilitiesMd = '',
    this.perks = const [],
    this.diversityTags = const [],
    this.noticePeriodMaxDays = 90,
    this.buyoutSupported = false,
    this.blindHiring = false,
    this.externalApplyUrl,
    this.autoRefreshDays = 0,
    this.walkinDetails = const {},
    this.workShift = 'Day Shift',
    this.applicationDeadline,
    this.relocationAssistance = false,
    this.visaSponsored = false,
    this.premierInstitutesOnly = false,
    this.graduationYearMin,
    this.graduationYearMax,
    this.status = 'active',
    this.moderationRiskScore = 0,
    this.applicantsCount = 0,
    this.viewsCount = 0,
    required this.lastRecruiterActivityAt,
    required this.publishedAt,
    this.isSaved = false,
    this.hasApplied = false,
  });

  final int id;
  final String slug;
  final int organizationId;
  final String companyName;
  final String? companyLogoUrl;
  final num companyRating;
  final int companyReviewsCount;
  final String companyType;
  final String companyKycStatus;
  final bool companyIsAgency;
  final num avgResponseHours;
  final num responseRatePct;
  final String? clientOrgName;
  final String? postedBy;
  final String title;
  final String departmentName;
  final String industryName;
  final String roleCategory;
  final String jobType;
  final String employmentType;
  final String workMode;
  final int expMinMonths;
  final int expMaxMonths;
  final num salaryMin;
  final num salaryMax;
  final String salaryCurrency;
  final bool hideSalary;
  final int openingsCount;
  final List<String> cityNames;
  final List<String> mustHaveSkills;
  final List<String> goodToHaveSkills;
  final List<String> educationReqs;
  final String descriptionMd;
  final String responsibilitiesMd;
  final List<String> perks;
  final List<String> diversityTags;
  final int noticePeriodMaxDays;
  final bool buyoutSupported;
  final bool blindHiring;
  final String? externalApplyUrl;
  final int autoRefreshDays;
  final Map<String, dynamic> walkinDetails;
  final String workShift;
  final DateTime? applicationDeadline;
  final bool relocationAssistance;
  final bool visaSponsored;
  final bool premierInstitutesOnly;
  final int? graduationYearMin;
  final int? graduationYearMax;
  final String status;
  final int moderationRiskScore;
  final int applicantsCount;
  final int viewsCount;
  final DateTime lastRecruiterActivityAt;
  final DateTime publishedAt;
  final bool isSaved;
  final bool hasApplied;

  bool get isEarlyApplicant => applicantsCount < 15;
  bool get isFastHiringPulse => avgResponseHours <= 48 && responseRatePct >= 75;
  bool get isVerifiedOrg => companyKycStatus == 'verified';
  String get displayCompanyName =>
      (jobType != 'confidential' && clientOrgName != null && clientOrgName!.trim().isNotEmpty)
          ? clientOrgName!.trim()
          : companyName;

  JobPosting copyWith({bool? isSaved, bool? hasApplied, int? applicantsCount, String? status}) {
    return JobPosting(
      id: id,
      slug: slug,
      organizationId: organizationId,
      companyName: companyName,
      companyLogoUrl: companyLogoUrl,
      companyRating: companyRating,
      companyReviewsCount: companyReviewsCount,
      companyType: companyType,
      companyKycStatus: companyKycStatus,
      companyIsAgency: companyIsAgency,
      avgResponseHours: avgResponseHours,
      responseRatePct: responseRatePct,
      clientOrgName: clientOrgName,
      postedBy: postedBy,
      title: title,
      departmentName: departmentName,
      industryName: industryName,
      roleCategory: roleCategory,
      jobType: jobType,
      employmentType: employmentType,
      workMode: workMode,
      expMinMonths: expMinMonths,
      expMaxMonths: expMaxMonths,
      salaryMin: salaryMin,
      salaryMax: salaryMax,
      salaryCurrency: salaryCurrency,
      hideSalary: hideSalary,
      openingsCount: openingsCount,
      cityNames: cityNames,
      mustHaveSkills: mustHaveSkills,
      goodToHaveSkills: goodToHaveSkills,
      educationReqs: educationReqs,
      descriptionMd: descriptionMd,
      responsibilitiesMd: responsibilitiesMd,
      perks: perks,
      diversityTags: diversityTags,
      noticePeriodMaxDays: noticePeriodMaxDays,
      buyoutSupported: buyoutSupported,
      blindHiring: blindHiring,
      externalApplyUrl: externalApplyUrl,
      autoRefreshDays: autoRefreshDays,
      walkinDetails: walkinDetails,
      workShift: workShift,
      applicationDeadline: applicationDeadline,
      relocationAssistance: relocationAssistance,
      visaSponsored: visaSponsored,
      premierInstitutesOnly: premierInstitutesOnly,
      graduationYearMin: graduationYearMin,
      graduationYearMax: graduationYearMax,
      status: status ?? this.status,
      moderationRiskScore: moderationRiskScore,
      applicantsCount: applicantsCount ?? this.applicantsCount,
      viewsCount: viewsCount,
      lastRecruiterActivityAt: lastRecruiterActivityAt,
      publishedAt: publishedAt,
      isSaved: isSaved ?? this.isSaved,
      hasApplied: hasApplied ?? this.hasApplied,
    );
  }

  factory JobPosting.fromMap(Map<String, dynamic> m) {
    final org = m['organizations'] is Map<String, dynamic>
        ? m['organizations'] as Map<String, dynamic>
        : null;
    return JobPosting(
      id: (m['id'] as num).toInt(),
      slug: m['slug']?.toString() ?? '',
      organizationId: (m['organization_id'] as num).toInt(),
      companyName: m['company_name']?.toString() ??
          (m['job_type'] == 'confidential'
              ? 'Confidential Hiring Client'
              : org?['name']?.toString() ?? 'Verified Employer'),
      companyLogoUrl: m['company_logo_url']?.toString() ?? org?['logo_url']?.toString(),
      companyRating: (m['company_rating'] as num?) ?? (org?['avg_rating'] as num?) ?? 4.2,
      companyReviewsCount: (m['company_reviews_count'] as num?)?.toInt() ?? (org?['reviews_count'] as num?)?.toInt() ?? 0,
      companyType: m['company_type']?.toString() ?? org?['company_type']?.toString() ?? 'startup',
      companyKycStatus: m['company_kyc_status']?.toString() ?? org?['kyc_status']?.toString() ?? 'verified',
      companyIsAgency: m['company_is_agency'] == true || org?['is_agency'] == true,
      avgResponseHours: (m['avg_response_hours'] as num?) ?? (org?['avg_response_hours'] as num?) ?? 24,
      responseRatePct: (m['response_rate_pct'] as num?) ?? (org?['response_rate_pct'] as num?) ?? 85,
      clientOrgName: m['client_org_name']?.toString(),
      postedBy: m['posted_by']?.toString(),
      title: m['title']?.toString() ?? '',
      departmentName: m['department_name']?.toString() ?? 'Engineering',
      industryName: m['industry_name']?.toString() ?? 'Software Product & SaaS',
      roleCategory: m['role_category']?.toString() ?? 'Software Development',
      jobType: m['job_type']?.toString() ?? 'standard',
      employmentType: m['employment_type']?.toString() ?? 'full_time',
      workMode: m['work_mode']?.toString() ?? 'hybrid',
      expMinMonths: (m['exp_min_months'] as num?)?.toInt() ?? 0,
      expMaxMonths: (m['exp_max_months'] as num?)?.toInt() ?? 60,
      salaryMin: (m['salary_min'] as num?) ?? 0,
      salaryMax: (m['salary_max'] as num?) ?? 0,
      salaryCurrency: m['salary_currency']?.toString() ?? 'INR',
      hideSalary: m['hide_salary'] == true,
      openingsCount: (m['openings_count'] as num?)?.toInt() ?? 1,
      cityNames: List<String>.from(m['city_names'] ?? const []),
      mustHaveSkills: List<String>.from(m['must_have_skills'] ?? const []),
      goodToHaveSkills: List<String>.from(m['good_to_have_skills'] ?? const []),
      educationReqs: List<String>.from((m['education_reqs'] as List? ?? const []).map((e) => e.toString())),
      descriptionMd: m['description_md']?.toString() ?? '',
      responsibilitiesMd: m['responsibilities_md']?.toString() ?? '',
      perks: List<String>.from(m['perks'] ?? const []),
      diversityTags: List<String>.from(m['diversity_tags'] ?? const []),
      noticePeriodMaxDays: (m['notice_period_max_days'] as num?)?.toInt() ?? 90,
      buyoutSupported: m['buyout_supported'] == true,
      blindHiring: m['blind_hiring'] == true,
      externalApplyUrl: m['external_apply_url']?.toString(),
      autoRefreshDays: (m['auto_refresh_days'] as num?)?.toInt() ?? 0,
      walkinDetails: m['walkin_details'] is Map ? Map<String, dynamic>.from(m['walkin_details'] as Map) : const {},
      workShift: m['work_shift']?.toString() ?? 'Day Shift',
      applicationDeadline: DateTime.tryParse(m['application_deadline']?.toString() ?? ''),
      relocationAssistance: m['relocation_assistance'] == true,
      visaSponsored: m['visa_sponsored'] == true,
      premierInstitutesOnly: m['premier_institutes_only'] == true,
      graduationYearMin: (m['graduation_year_min'] as num?)?.toInt(),
      graduationYearMax: (m['graduation_year_max'] as num?)?.toInt(),
      status: m['status']?.toString() ?? 'active',
      moderationRiskScore: (m['moderation_risk_score'] as num?)?.toInt() ?? 0,
      applicantsCount: (m['applicants_count'] as num?)?.toInt() ?? 0,
      viewsCount: (m['views_count'] as num?)?.toInt() ?? 0,
      lastRecruiterActivityAt: DateTime.tryParse(m['last_recruiter_activity_at']?.toString() ?? '') ?? DateTime.now(),
      publishedAt: DateTime.tryParse(m['published_at']?.toString() ?? '') ?? DateTime.now(),
      isSaved: m['is_saved'] == true,
      hasApplied: m['has_applied'] == true,
    );
  }
}

class ScreeningQuestion {
  const ScreeningQuestion({
    required this.id,
    required this.jobId,
    required this.questionText,
    this.questionType = 'yes_no',
    this.options = const [],
    this.isKnockout = false,
  });

  final int id;
  final int jobId;
  final String questionText;
  final String questionType;
  final List<String> options;
  final bool isKnockout;

  factory ScreeningQuestion.fromMap(Map<String, dynamic> m) => ScreeningQuestion(
        id: (m['id'] as num).toInt(),
        jobId: (m['job_id'] as num).toInt(),
        questionText: m['question_text']?.toString() ?? '',
        questionType: m['question_type']?.toString() ?? 'yes_no',
        options: List<String>.from(m['options'] ?? const []),
        isKnockout: m['is_knockout'] == true,
      );
}

class JobApplicationItem {
  const JobApplicationItem({
    required this.id,
    required this.jobId,
    required this.candidateId,
    required this.organizationId,
    this.jobTitle = '',
    this.companyName = '',
    this.candidateName = '',
    this.candidateHeadline = '',
    this.candidateCity = '',
    this.candidateExpMonths = 0,
    this.candidateNoticeDays = 30,
    this.candidateCtc = 0,
    this.resumeStoragePath,
    this.coverNote = '',
    this.screeningAnswers = const [],
    this.knockoutPassed = true,
    this.isPriorityApplicant = false,
    this.matchScore = 60,
    this.matchBreakdown = const {},
    this.stage = 'applied',
    this.rejectionFeedbackCode,
    this.rejectionFeedbackNote,
    this.recruiterRating,
    this.tags = const [],
    this.blindHiring = false,
    required this.createdAt,
  });

  final int id;
  final int jobId;
  final String candidateId;
  final int organizationId;
  final String jobTitle;
  final String companyName;
  final String candidateName;
  final String candidateHeadline;
  final String candidateCity;
  final int candidateExpMonths;
  final int candidateNoticeDays;
  final num candidateCtc;
  final String? resumeStoragePath;
  final String coverNote;
  final List<dynamic> screeningAnswers;
  final bool knockoutPassed;
  final bool isPriorityApplicant;
  final int matchScore;
  final Map<String, dynamic> matchBreakdown;
  final String stage;
  final String? rejectionFeedbackCode;
  final String? rejectionFeedbackNote;
  final int? recruiterRating;
  final List<String> tags;
  final bool blindHiring;
  final DateTime createdAt;

  factory JobApplicationItem.fromMap(Map<String, dynamic> m) {
    final job = m['jobs'] as Map<String, dynamic>?;
    final org = m['organizations'] as Map<String, dynamic>?;
    final prof = m['profiles'] as Map<String, dynamic>?;
    final cp = m['candidate_profiles'] as Map<String, dynamic>?;
    final cpProf = cp?['profiles'] as Map<String, dynamic>?;
    final blind = job?['blind_hiring'] == true;
    final rawName = cpProf?['full_name']?.toString() ?? prof?['full_name']?.toString() ?? 'Candidate';
    return JobApplicationItem(
      id: (m['id'] as num).toInt(),
      jobId: (m['job_id'] as num).toInt(),
      candidateId: m['candidate_id']?.toString() ?? '',
      organizationId: (m['organization_id'] as num).toInt(),
      jobTitle: job?['title']?.toString() ?? m['job_title']?.toString() ?? 'Job Role',
      companyName: org?['name']?.toString() ?? m['company_name']?.toString() ?? '',
      candidateName: blind ? 'Candidate #${m['id']}' : rawName,
      candidateHeadline: cp?['headline']?.toString() ?? '',
      candidateCity: cp?['current_city_name']?.toString() ?? '',
      candidateExpMonths: (cp?['total_experience_months'] as num?)?.toInt() ?? 0,
      candidateNoticeDays: (cp?['notice_period_days'] as num?)?.toInt() ?? 30,
      candidateCtc: (cp?['current_ctc_amount'] as num?) ?? 0,
      resumeStoragePath: m['resume_storage_path']?.toString(),
      coverNote: m['cover_note']?.toString() ?? '',
      screeningAnswers: List<dynamic>.from(m['screening_answers'] ?? const []),
      knockoutPassed: m['knockout_passed'] != false,
      isPriorityApplicant: m['is_priority_applicant'] == true,
      matchScore: (m['match_score'] as num?)?.toInt() ?? 60,
      matchBreakdown: Map<String, dynamic>.from(m['match_breakdown'] ?? const {}),
      stage: m['stage']?.toString() ?? 'applied',
      rejectionFeedbackCode: m['rejection_feedback_code']?.toString(),
      rejectionFeedbackNote: m['rejection_feedback_note']?.toString(),
      recruiterRating: (m['recruiter_rating'] as num?)?.toInt(),
      tags: List<String>.from(m['tags'] ?? const []),
      blindHiring: blind,
      createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class NviteItem {
  const NviteItem({
    required this.id,
    required this.jobId,
    required this.organizationId,
    required this.jobTitle,
    required this.companyName,
    this.nviteType = 'direct',
    this.message = '',
    this.status = 'sent',
    required this.sentAt,
  });

  final int id;
  final int jobId;
  final int organizationId;
  final String jobTitle;
  final String companyName;
  final String nviteType;
  final String message;
  final String status;
  final DateTime sentAt;

  factory NviteItem.fromMap(Map<String, dynamic> m) {
    final j = m['jobs'] as Map<String, dynamic>?;
    final o = m['organizations'] as Map<String, dynamic>?;
    return NviteItem(
      id: (m['id'] as num).toInt(),
      jobId: (m['job_id'] as num).toInt(),
      organizationId: (m['organization_id'] as num).toInt(),
      jobTitle: j?['title']?.toString() ?? 'Opening',
      companyName: o?['name']?.toString() ?? 'Employer',
      nviteType: m['nvite_type']?.toString() ?? 'direct',
      message: m['message']?.toString() ?? '',
      status: m['status']?.toString() ?? 'sent',
      sentAt: DateTime.tryParse(m['sent_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class InterviewItem {
  const InterviewItem({
    required this.id,
    required this.applicationId,
    required this.jobId,
    required this.organizationId,
    required this.candidateId,
    this.roundNumber = 1,
    this.roundTitle = 'Technical Round',
    this.mode = 'video',
    this.meetingLinkOrVenue = '',
    this.proposedSlots = const [],
    this.confirmedStartAt,
    this.status = 'slots_proposed',
    this.jobTitle = '',
    this.companyName = '',
  });

  final int id;
  final int applicationId;
  final int jobId;
  final int organizationId;
  final String candidateId;
  final int roundNumber;
  final String roundTitle;
  final String mode;
  final String meetingLinkOrVenue;
  final List<Map<String, dynamic>> proposedSlots;
  final DateTime? confirmedStartAt;
  final String status;
  final String jobTitle;
  final String companyName;

  factory InterviewItem.fromMap(Map<String, dynamic> m) {
    final j = m['jobs'] as Map<String, dynamic>?;
    final o = m['organizations'] as Map<String, dynamic>?;
    return InterviewItem(
      id: (m['id'] as num).toInt(),
      applicationId: (m['application_id'] as num).toInt(),
      jobId: (m['job_id'] as num).toInt(),
      organizationId: (m['organization_id'] as num).toInt(),
      candidateId: m['candidate_id']?.toString() ?? '',
      roundNumber: (m['round_number'] as num?)?.toInt() ?? 1,
      roundTitle: m['round_title']?.toString() ?? 'Technical Discussion',
      mode: m['mode']?.toString() ?? 'video',
      meetingLinkOrVenue: m['meeting_link_or_venue']?.toString() ?? '',
      proposedSlots: List<Map<String, dynamic>>.from(
        (m['proposed_slots'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
      ),
      confirmedStartAt: DateTime.tryParse(m['confirmed_start_at']?.toString() ?? ''),
      status: m['status']?.toString() ?? 'slots_proposed',
      jobTitle: j?['title']?.toString() ?? '',
      companyName: o?['name']?.toString() ?? '',
    );
  }
}

class SkillAssessmentItem {
  const SkillAssessmentItem({
    required this.id,
    required this.skillName,
    required this.title,
    this.description = '',
    this.difficulty = 'intermediate',
    this.durationMinutes = 10,
    this.passScorePct = 70,
    this.questions = const [],
  });

  final int id;
  final String skillName;
  final String title;
  final String description;
  final String difficulty;
  final int durationMinutes;
  final int passScorePct;
  final List<Map<String, dynamic>> questions;

  factory SkillAssessmentItem.fromMap(Map<String, dynamic> m) => SkillAssessmentItem(
        id: (m['id'] as num).toInt(),
        skillName: m['skill_name']?.toString() ?? '',
        title: m['title']?.toString() ?? '',
        description: m['description']?.toString() ?? '',
        difficulty: m['difficulty']?.toString() ?? 'intermediate',
        durationMinutes: (m['duration_minutes'] as num?)?.toInt() ?? 10,
        passScorePct: (m['pass_score_pct'] as num?)?.toInt() ?? 70,
        questions: List<Map<String, dynamic>>.from(
          (m['questions'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
        ),
      );
}

class CmsMiniItem {
  const CmsMiniItem({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.bodyMd = '',
    this.tag = '',
    this.actionRoute,
  });

  final int id;
  final String kind;
  final String title;
  final String subtitle;
  final String bodyMd;
  final String tag;
  final String? actionRoute;

  factory CmsMiniItem.fromMap(Map<String, dynamic> m) => CmsMiniItem(
        id: (m['id'] as num).toInt(),
        kind: m['kind']?.toString() ?? 'mini_news',
        title: m['title']?.toString() ?? '',
        subtitle: m['subtitle']?.toString() ?? '',
        bodyMd: m['body_md']?.toString() ?? '',
        tag: m['tag']?.toString() ?? '',
        actionRoute: m['action_route']?.toString(),
      );
}
