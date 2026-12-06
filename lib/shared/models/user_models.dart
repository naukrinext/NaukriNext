class AppProfile {
  const AppProfile({
    required this.id,
    required this.fullName,
    required this.email,
    this.phone,
    this.phoneVerified = false,
    this.emailVerified = false,
    this.avatarUrl,
    this.activeRole = 'seeker',
    this.accountStatus = 'active',
    this.roles = const ['seeker'],
  });

  final String id;
  final String fullName;
  final String email;
  final String? phone;
  final bool phoneVerified;
  final bool emailVerified;
  final String? avatarUrl;
  final String activeRole;
  final String accountStatus;
  final List<String> roles;

  bool get isAdmin => roles.any((r) => [
        'super_admin',
        'admin',
        'kyc_officer',
        'moderator',
        'finance_admin',
        'taxonomy_editor',
        'support_agent',
      ].contains(r));

  bool get isRecruiter => roles.contains('recruiter');

  factory AppProfile.fromMap(Map<String, dynamic> m, {List<String> roles = const ['seeker']}) {
    return AppProfile(
      id: m['id']?.toString() ?? '',
      fullName: m['full_name']?.toString() ?? '',
      email: m['email']?.toString() ?? '',
      phone: m['phone']?.toString(),
      phoneVerified: m['phone_verified'] == true,
      emailVerified: m['email_verified'] == true,
      avatarUrl: m['avatar_url']?.toString(),
      activeRole: m['active_role']?.toString() ?? 'seeker',
      accountStatus: m['account_status']?.toString() ?? 'active',
      roles: roles,
    );
  }
}

class CandidateProfile {
  const CandidateProfile({
    required this.userId,
    this.workStatus = 'experienced',
    this.headline = '',
    this.summary = '',
    this.currentDesignation = '',
    this.currentCompany = '',
    this.totalExperienceMonths = 0,
    this.currentCtcAmount = 0,
    this.expectedCtcAmount = 0,
    this.ctcCurrency = 'INR',
    this.noticePeriodDays = 30,
    this.isServingNotice = false,
    this.lastWorkingDay,
    this.noticeBuyoutNegotiable = false,
    this.currentCityName = '',
    this.preferredCityNames = const [],
    this.preferredWorkModes = const ['wfo', 'hybrid', 'wfh'],
    this.openToRelocate = true,
    this.jobSearchStatus = 'active',
    this.visibilityMode = 'public',
    this.maskContactDetails = true,
    this.isSpotlightActive = false,
    this.priorityCredits = 3,
    this.recruiterConnectCredits = 2,
    this.videoIntroPath,
    this.completenessScore = 10,
    this.careerPrefs = const {},
    this.personalDetails = const {},
    this.campusDetails = const {},
    this.skillsFlat = '',
    this.profileRefreshedAt,
  });

  final String userId;
  final String workStatus;
  final String headline;
  final String summary;
  final String currentDesignation;
  final String currentCompany;
  final int totalExperienceMonths;
  final num currentCtcAmount;
  final num expectedCtcAmount;
  final String ctcCurrency;
  final int noticePeriodDays;
  final bool isServingNotice;
  final DateTime? lastWorkingDay;
  final bool noticeBuyoutNegotiable;
  final String currentCityName;
  final List<String> preferredCityNames;
  final List<String> preferredWorkModes;
  final bool openToRelocate;
  final String jobSearchStatus;
  final String visibilityMode;
  final bool maskContactDetails;
  final bool isSpotlightActive;
  final int priorityCredits;
  final int recruiterConnectCredits;
  final String? videoIntroPath;
  final int completenessScore;
  final Map<String, dynamic> careerPrefs;
  final Map<String, dynamic> personalDetails;
  final Map<String, dynamic> campusDetails;
  final String skillsFlat;
  final DateTime? profileRefreshedAt;

  factory CandidateProfile.fromMap(Map<String, dynamic> m) {
    return CandidateProfile(
      userId: m['user_id']?.toString() ?? '',
      workStatus: m['work_status']?.toString() ?? 'experienced',
      headline: m['headline']?.toString() ?? '',
      summary: m['summary']?.toString() ?? '',
      currentDesignation: m['current_designation']?.toString() ?? '',
      currentCompany: m['current_company']?.toString() ?? '',
      totalExperienceMonths: (m['total_experience_months'] as num?)?.toInt() ?? 0,
      currentCtcAmount: (m['current_ctc_amount'] as num?) ?? 0,
      expectedCtcAmount: (m['expected_ctc_amount'] as num?) ?? 0,
      ctcCurrency: m['ctc_currency']?.toString() ?? 'INR',
      noticePeriodDays: (m['notice_period_days'] as num?)?.toInt() ?? 30,
      isServingNotice: m['is_serving_notice'] == true,
      lastWorkingDay: DateTime.tryParse(m['last_working_day']?.toString() ?? ''),
      noticeBuyoutNegotiable: m['notice_buyout_negotiable'] == true,
      currentCityName: m['current_city_name']?.toString() ?? '',
      preferredCityNames: List<String>.from(m['preferred_city_names'] ?? const []),
      preferredWorkModes: List<String>.from(m['preferred_work_modes'] ?? const ['wfo', 'hybrid', 'wfh']),
      openToRelocate: m['open_to_relocate'] != false,
      jobSearchStatus: m['job_search_status']?.toString() ?? 'active',
      visibilityMode: m['visibility_mode']?.toString() ?? 'public',
      maskContactDetails: m['mask_contact_details'] != false,
      isSpotlightActive: m['is_spotlight_active'] == true,
      priorityCredits: (m['priority_credits'] as num?)?.toInt() ?? 0,
      recruiterConnectCredits: (m['recruiter_connect_credits'] as num?)?.toInt() ?? 0,
      videoIntroPath: m['video_intro_path']?.toString(),
      completenessScore: (m['completeness_score'] as num?)?.toInt() ?? 10,
      careerPrefs: Map<String, dynamic>.from(m['career_prefs'] ?? const {}),
      personalDetails: Map<String, dynamic>.from(m['personal_details'] ?? const {}),
      campusDetails: Map<String, dynamic>.from(m['campus_details'] ?? const {}),
      skillsFlat: m['skills_flat']?.toString() ?? '',
      profileRefreshedAt: DateTime.tryParse(m['profile_refreshed_at']?.toString() ?? ''),
    );
  }
}

class CandidateSkill {
  const CandidateSkill({
    required this.id,
    required this.skillName,
    this.proficiency = 'intermediate',
    this.experienceMonths = 12,
    this.lastUsedYear,
    this.isVerifiedBadge = false,
    this.verifiedPercentile,
  });

  final int id;
  final String skillName;
  final String proficiency;
  final int experienceMonths;
  final int? lastUsedYear;
  final bool isVerifiedBadge;
  final num? verifiedPercentile;

  factory CandidateSkill.fromMap(Map<String, dynamic> m) => CandidateSkill(
        id: (m['id'] as num).toInt(),
        skillName: m['skill_name']?.toString() ?? '',
        proficiency: m['proficiency']?.toString() ?? 'intermediate',
        experienceMonths: (m['experience_months'] as num?)?.toInt() ?? 12,
        lastUsedYear: (m['last_used_year'] as num?)?.toInt(),
        isVerifiedBadge: m['is_verified_badge'] == true,
        verifiedPercentile: m['verified_percentile'] as num?,
      );
}

class CandidateItSkill {
  const CandidateItSkill({
    required this.id,
    required this.skillName,
    this.version = '',
    this.lastUsedYear,
    this.experienceMonths = 12,
  });

  final int id;
  final String skillName;
  final String version;
  final int? lastUsedYear;
  final int experienceMonths;

  factory CandidateItSkill.fromMap(Map<String, dynamic> m) => CandidateItSkill(
        id: (m['id'] as num).toInt(),
        skillName: m['skill_name']?.toString() ?? '',
        version: m['version']?.toString() ?? '',
        lastUsedYear: (m['last_used_year'] as num?)?.toInt(),
        experienceMonths: (m['experience_months'] as num?)?.toInt() ?? 12,
      );
}

class CandidateCertification {
  const CandidateCertification({
    required this.id,
    this.kind = 'certification',
    required this.title,
    this.issuer = '',
    this.credentialId,
    this.url,
    this.issuedAt,
    this.expiresAt,
    this.description = '',
  });

  final int id;
  final String kind;
  final String title;
  final String issuer;
  final String? credentialId;
  final String? url;
  final DateTime? issuedAt;
  final DateTime? expiresAt;
  final String description;

  factory CandidateCertification.fromMap(Map<String, dynamic> m) => CandidateCertification(
        id: (m['id'] as num).toInt(),
        kind: m['kind']?.toString() ?? 'certification',
        title: m['title']?.toString() ?? '',
        issuer: m['issuer']?.toString() ?? '',
        credentialId: m['credential_id']?.toString(),
        url: m['url']?.toString(),
        issuedAt: DateTime.tryParse(m['issued_at']?.toString() ?? ''),
        expiresAt: DateTime.tryParse(m['expires_at']?.toString() ?? ''),
        description: m['description']?.toString() ?? '',
      );
}

class CandidateExperience {
  const CandidateExperience({
    required this.id,
    required this.companyName,
    required this.designation,
    this.employmentType = 'full_time',
    this.departmentName = '',
    this.industryName = '',
    this.annualCtcAmount = 0,
    this.isCurrent = false,
    required this.startDate,
    this.endDate,
    this.noticePeriodDays,
    this.description = '',
    this.skillsUsed = const [],
  });

  final int id;
  final String companyName;
  final String designation;
  final String employmentType;
  final String departmentName;
  final String industryName;
  final num annualCtcAmount;
  final bool isCurrent;
  final DateTime startDate;
  final DateTime? endDate;
  final int? noticePeriodDays;
  final String description;
  final List<String> skillsUsed;

  factory CandidateExperience.fromMap(Map<String, dynamic> m) => CandidateExperience(
        id: (m['id'] as num).toInt(),
        companyName: m['company_name']?.toString() ?? '',
        designation: m['designation']?.toString() ?? '',
        employmentType: m['employment_type']?.toString() ?? 'full_time',
        departmentName: m['department_name']?.toString() ?? '',
        industryName: m['industry_name']?.toString() ?? '',
        annualCtcAmount: (m['annual_ctc_amount'] as num?) ?? 0,
        isCurrent: m['is_current'] == true,
        startDate: DateTime.tryParse(m['start_date']?.toString() ?? '') ?? DateTime.now(),
        endDate: DateTime.tryParse(m['end_date']?.toString() ?? ''),
        noticePeriodDays: (m['notice_period_days'] as num?)?.toInt(),
        description: m['description']?.toString() ?? '',
        skillsUsed: List<String>.from(m['skills_used'] ?? const []),
      );
}

class CandidateCareerBreak {
  const CandidateCareerBreak({
    required this.id,
    required this.reason,
    required this.startDate,
    this.endDate,
    this.isOngoing = false,
    this.description = '',
    this.isReturnerEligible = true,
  });

  final int id;
  final String reason;
  final DateTime startDate;
  final DateTime? endDate;
  final bool isOngoing;
  final String description;
  final bool isReturnerEligible;

  factory CandidateCareerBreak.fromMap(Map<String, dynamic> m) => CandidateCareerBreak(
        id: (m['id'] as num).toInt(),
        reason: m['reason']?.toString() ?? 'education_upskilling',
        startDate: DateTime.tryParse(m['start_date']?.toString() ?? '') ?? DateTime.now(),
        endDate: DateTime.tryParse(m['end_date']?.toString() ?? ''),
        isOngoing: m['is_ongoing'] == true || m['is_current'] == true,
        description: m['description']?.toString() ?? '',
        isReturnerEligible: m['is_returner_eligible'] != false,
      );
}

class CandidateEducation {
  const CandidateEducation({
    required this.id,
    required this.level,
    required this.degreeName,
    this.specialization = '',
    required this.instituteName,
    this.isTier1Institute = false,
    this.courseType = 'full_time',
    this.startYear,
    this.passingYear,
    this.boardName = '',
    this.medium = '',
    this.gradeType = 'cgpa',
    this.gradeValue = '',
  });

  final int id;
  final String level;
  final String degreeName;
  final String specialization;
  final String instituteName;
  final bool isTier1Institute;
  final String courseType;
  final int? startYear;
  final int? passingYear;
  final String boardName;
  final String medium;
  final String gradeType;
  final String gradeValue;

  factory CandidateEducation.fromMap(Map<String, dynamic> m) => CandidateEducation(
        id: (m['id'] as num).toInt(),
        level: m['level']?.toString() ?? 'graduation',
        degreeName: m['degree_name']?.toString() ?? '',
        specialization: m['specialization']?.toString() ?? '',
        instituteName: m['institute_name']?.toString() ?? '',
        isTier1Institute: m['is_tier1_institute'] == true,
        courseType: m['course_type']?.toString() ?? 'full_time',
        startYear: (m['start_year'] as num?)?.toInt(),
        passingYear: (m['passing_year'] as num?)?.toInt(),
        boardName: m['board_name']?.toString() ?? '',
        medium: m['medium']?.toString() ?? '',
        gradeType: m['grade_type']?.toString() ?? 'cgpa',
        gradeValue: m['grade_value']?.toString() ?? '',
      );
}

class CandidateProject {
  const CandidateProject({
    required this.id,
    required this.title,
    this.roleName = '',
    this.clientName = '',
    this.associatedWith = '',
    this.teamSize = '1',
    this.startDate,
    this.endDate,
    this.status = 'finished',
    this.description = '',
    this.techStack = const [],
    this.projectUrl,
  });

  final int id;
  final String title;
  final String roleName;
  final String clientName;
  final String associatedWith;
  final String teamSize;
  final DateTime? startDate;
  final DateTime? endDate;
  final String status;
  final String description;
  final List<String> techStack;
  final String? projectUrl;

  factory CandidateProject.fromMap(Map<String, dynamic> m) => CandidateProject(
        id: (m['id'] as num).toInt(),
        title: m['title']?.toString() ?? '',
        roleName: m['role_name']?.toString() ?? '',
        clientName: m['client_name']?.toString() ?? '',
        associatedWith: m['associated_with']?.toString() ?? '',
        teamSize: m['team_size']?.toString() ?? '1',
        startDate: DateTime.tryParse(m['start_date']?.toString() ?? ''),
        endDate: DateTime.tryParse(m['end_date']?.toString() ?? ''),
        status: m['status']?.toString() ?? 'finished',
        description: m['description']?.toString() ?? '',
        techStack: List<String>.from(m['tech_stack'] ?? const []),
        projectUrl: m['project_url']?.toString(),
      );
}

class CandidateResume {
  const CandidateResume({
    required this.id,
    required this.title,
    required this.storagePath,
    required this.fileName,
    this.fileSizeBytes = 0,
    this.parsedText = '',
    this.parsedJson = const {},
    this.isDefault = false,
    this.createdAt,
  });

  final int id;
  final String title;
  final String storagePath;
  final String fileName;
  final int fileSizeBytes;
  final String parsedText;
  final Map<String, dynamic> parsedJson;
  final bool isDefault;
  final DateTime? createdAt;

  factory CandidateResume.fromMap(Map<String, dynamic> m) => CandidateResume(
        id: (m['id'] as num).toInt(),
        title: m['title']?.toString() ?? 'Resume',
        storagePath: m['storage_path']?.toString() ?? '',
        fileName: m['file_name']?.toString() ?? '',
        fileSizeBytes: (m['file_size_bytes'] as num?)?.toInt() ?? 0,
        parsedText: m['parsed_text']?.toString() ?? '',
        parsedJson: Map<String, dynamic>.from(m['parsed_json'] ?? const {}),
        isDefault: m['is_default'] == true,
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? ''),
      );
}

class OfferVaultItem {
  const OfferVaultItem({
    required this.id,
    required this.companyName,
    required this.roleTitle,
    this.location = '',
    this.fixedCtc = 0,
    this.variableCtc = 0,
    this.joiningBonus = 0,
    this.esopValue = 0,
    this.taxRegime = 'new',
    this.joiningDate,
    this.status = 'evaluating',
    this.notes = '',
  });

  final int id;
  final String companyName;
  final String roleTitle;
  final String location;
  final num fixedCtc;
  final num variableCtc;
  final num joiningBonus;
  final num esopValue;
  final String taxRegime;
  final DateTime? joiningDate;
  final String status;
  final String notes;

  factory OfferVaultItem.fromMap(Map<String, dynamic> m) => OfferVaultItem(
        id: (m['id'] as num).toInt(),
        companyName: m['company_name']?.toString() ?? '',
        roleTitle: m['role_title']?.toString() ?? '',
        location: m['location']?.toString() ?? '',
        fixedCtc: (m['fixed_ctc'] as num?) ?? 0,
        variableCtc: (m['variable_ctc'] as num?) ?? 0,
        joiningBonus: (m['joining_bonus'] as num?) ?? 0,
        esopValue: (m['esop_value'] as num?) ?? 0,
        taxRegime: m['tax_regime']?.toString() ?? 'new',
        joiningDate: DateTime.tryParse(m['joining_date']?.toString() ?? ''),
        status: m['status']?.toString() ?? 'evaluating',
        notes: m['notes']?.toString() ?? '',
      );
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.type,
    required this.title,
    this.body = '',
    this.actionRoute,
    this.isRead = false,
    required this.createdAt,
  });

  final int id;
  final String type;
  final String title;
  final String body;
  final String? actionRoute;
  final bool isRead;
  final DateTime createdAt;

  factory NotificationItem.fromMap(Map<String, dynamic> m) => NotificationItem(
        id: (m['id'] as num).toInt(),
        type: m['type']?.toString() ?? '',
        title: m['title']?.toString() ?? '',
        body: m['body']?.toString() ?? '',
        actionRoute: m['action_route']?.toString(),
        isRead: m['is_read'] == true,
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ?? DateTime.now(),
      );
}
