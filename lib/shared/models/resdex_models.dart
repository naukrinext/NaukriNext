class ResdexCandidateItem {
  const ResdexCandidateItem({
    required this.userId,
    required this.displayName,
    this.headline = '',
    this.currentDesignation = '',
    this.currentCompany = '',
    this.totalExperienceMonths = 0,
    this.currentCtcAmount = 0,
    this.expectedCtcAmount = 0,
    this.noticePeriodDays = 30,
    this.isServingNotice = false,
    this.lastWorkingDay,
    this.noticeBuyoutNegotiable = false,
    this.currentCityName = '',
    this.preferredCityNames = const [],
    this.skillsFlat = '',
    this.completenessScore = 10,
    this.isSpotlightActive = false,
    this.hasVideoIntro = false,
    this.hasVerifiedBadge = false,
    this.isTier1Edu = false,
    this.profileRefreshedAt,
    this.isUnlocked = false,
    this.unlockedEmail,
    this.unlockedPhone,
    this.relevanceScore = 1.0,
  });

  final String userId;
  final String displayName;
  final String headline;
  final String currentDesignation;
  final String currentCompany;
  final int totalExperienceMonths;
  final num currentCtcAmount;
  final num expectedCtcAmount;
  final int noticePeriodDays;
  final bool isServingNotice;
  final DateTime? lastWorkingDay;
  final bool noticeBuyoutNegotiable;
  final String currentCityName;
  final List<String> preferredCityNames;
  final String skillsFlat;
  final int completenessScore;
  final bool isSpotlightActive;
  final bool hasVideoIntro;
  final bool hasVerifiedBadge;
  final bool isTier1Edu;
  final DateTime? profileRefreshedAt;
  final bool isUnlocked;
  final String? unlockedEmail;
  final String? unlockedPhone;
  final num relevanceScore;

  factory ResdexCandidateItem.fromMap(Map<String, dynamic> m) => ResdexCandidateItem(
        userId: m['user_id']?.toString() ?? '',
        displayName: m['display_name']?.toString() ?? 'Candidate ***',
        headline: m['headline']?.toString() ?? '',
        currentDesignation: m['current_designation']?.toString() ?? '',
        currentCompany: m['current_company']?.toString() ?? '',
        totalExperienceMonths: (m['total_experience_months'] as num?)?.toInt() ?? 0,
        currentCtcAmount: (m['current_ctc_amount'] as num?) ?? 0,
        expectedCtcAmount: (m['expected_ctc_amount'] as num?) ?? 0,
        noticePeriodDays: (m['notice_period_days'] as num?)?.toInt() ?? 30,
        isServingNotice: m['is_serving_notice'] == true,
        lastWorkingDay: DateTime.tryParse(m['last_working_day']?.toString() ?? ''),
        noticeBuyoutNegotiable: m['notice_buyout_negotiable'] == true,
        currentCityName: m['current_city_name']?.toString() ?? '',
        preferredCityNames: List<String>.from(m['preferred_city_names'] ?? const []),
        skillsFlat: m['skills_flat']?.toString() ?? '',
        completenessScore: (m['completeness_score'] as num?)?.toInt() ?? 10,
        isSpotlightActive: m['is_spotlight_active'] == true,
        hasVideoIntro: m['has_video_intro'] == true,
        hasVerifiedBadge: m['has_verified_badge'] == true,
        isTier1Edu: m['is_tier1_edu'] == true,
        profileRefreshedAt: DateTime.tryParse(m['profile_refreshed_at']?.toString() ?? ''),
        isUnlocked: m['is_unlocked'] == true,
        unlockedEmail: m['unlocked_email']?.toString(),
        unlockedPhone: m['unlocked_phone']?.toString(),
        relevanceScore: (m['relevance_score'] as num?) ?? 1.0,
      );
}

class ConversationItem {
  const ConversationItem({
    required this.id,
    required this.organizationId,
    required this.recruiterId,
    required this.candidateId,
    this.jobId,
    this.lastMessagePreview = '',
    required this.lastMessageAt,
    this.orgName = 'Employer',
    this.jobTitle = '',
    this.counterpartName = 'Contact',
  });

  final int id;
  final int organizationId;
  final String recruiterId;
  final String candidateId;
  final int? jobId;
  final String lastMessagePreview;
  final DateTime lastMessageAt;
  final String orgName;
  final String jobTitle;
  final String counterpartName;

  factory ConversationItem.fromMap(Map<String, dynamic> m, {required String currentUserId}) {
    final org = m['organizations'] as Map<String, dynamic>?;
    final job = m['jobs'] as Map<String, dynamic>?;
    return ConversationItem(
      id: (m['id'] as num).toInt(),
      organizationId: (m['organization_id'] as num).toInt(),
      recruiterId: m['recruiter_id']?.toString() ?? '',
      candidateId: m['candidate_id']?.toString() ?? '',
      jobId: (m['job_id'] as num?)?.toInt(),
      lastMessagePreview: m['last_message_preview']?.toString() ?? '',
      lastMessageAt: DateTime.tryParse(m['last_message_at']?.toString() ?? '') ?? DateTime.now(),
      orgName: org?['name']?.toString() ?? 'Employer',
      jobTitle: job?['title']?.toString() ?? '',
      counterpartName: m['recruiter_id']?.toString() == currentUserId
          ? (m['candidate_name']?.toString() ?? 'Candidate')
          : (org?['name']?.toString() ?? 'Recruiter'),
    );
  }
}

class ChatMessageItem {
  const ChatMessageItem({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.messageType = 'text',
    required this.body,
    this.hasScamWarning = false,
    this.readAt,
    required this.createdAt,
  });

  final int id;
  final int conversationId;
  final String senderId;
  final String messageType;
  final String body;
  final bool hasScamWarning;
  final DateTime? readAt;
  final DateTime createdAt;

  factory ChatMessageItem.fromMap(Map<String, dynamic> m) => ChatMessageItem(
        id: (m['id'] as num).toInt(),
        conversationId: (m['conversation_id'] as num).toInt(),
        senderId: m['sender_id']?.toString() ?? '',
        messageType: m['message_type']?.toString() ?? 'text',
        body: m['body']?.toString() ?? '',
        hasScamWarning: m['has_scam_warning'] == true,
        readAt: DateTime.tryParse(m['read_at']?.toString() ?? ''),
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ?? DateTime.now(),
      );
}

class OrgMemberItem {
  const OrgMemberItem({
    required this.id,
    required this.organizationId,
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.orgRole = 'lead_recruiter',
    this.designation = '',
    this.bio = '',
    this.hiringDomains = const [],
    this.closedRolesCount = 0,
    this.followersCount = 0,
    this.isPublicRecruiter = true,
    this.orgName = '',
    this.orgKycStatus = 'verified',
    this.activeJobsCount = 0,
    this.postsCount = 0,
    this.isFollowing = false,
  });

  final int id;
  final int organizationId;
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String orgRole;
  final String designation;
  final String bio;
  final List<String> hiringDomains;
  final int closedRolesCount;
  final int followersCount;
  final bool isPublicRecruiter;
  final String orgName;
  final String orgKycStatus;
  final int activeJobsCount;
  final int postsCount;
  final bool isFollowing;

  factory OrgMemberItem.fromMap(Map<String, dynamic> m) {
    final org = m['organizations'] is Map<String, dynamic>
        ? m['organizations'] as Map<String, dynamic>
        : (m['organizations'] is Map ? Map<String, dynamic>.from(m['organizations'] as Map) : null);
    final prof = m['profiles'] is Map<String, dynamic>
        ? m['profiles'] as Map<String, dynamic>
        : (m['profiles'] is Map ? Map<String, dynamic>.from(m['profiles'] as Map) : null);
    final resolvedName = m['display_name']?.toString() ??
        prof?['full_name']?.toString() ??
        'Talent Recruiter';
    return OrgMemberItem(
      id: (m['id'] as num?)?.toInt() ?? 0,
      organizationId: (m['organization_id'] as num?)?.toInt() ?? 0,
      userId: m['user_id']?.toString() ?? '',
      displayName: resolvedName.trim().isEmpty ? 'Talent Recruiter' : resolvedName.trim(),
      avatarUrl: m['avatar_url']?.toString() ?? prof?['avatar_url']?.toString(),
      orgRole: m['org_role']?.toString() ?? 'lead_recruiter',
      designation: m['designation']?.toString() ?? '',
      bio: m['bio']?.toString() ?? '',
      hiringDomains: List<String>.from(m['hiring_domains'] ?? const []),
      closedRolesCount: (m['closed_roles_count'] as num?)?.toInt() ?? 0,
      followersCount: (m['followers_count'] as num?)?.toInt() ?? 0,
      isPublicRecruiter: m['is_public_recruiter'] != false,
      orgName: org?['name']?.toString() ?? m['org_name']?.toString() ?? '',
      orgKycStatus: org?['kyc_status']?.toString() ?? 'verified',
      activeJobsCount: (m['active_jobs_count'] as num?)?.toInt() ?? 0,
      postsCount: (m['posts_count'] as num?)?.toInt() ?? 0,
      isFollowing: m['is_following'] == true,
    );
  }
}

class FeedPostItem {
  const FeedPostItem({
    required this.id,
    required this.organizationId,
    required this.authorId,
    this.jobId,
    this.postType = 'hiring_alert',
    required this.title,
    required this.body,
    this.tags = const [],
    this.highlights = const {},
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isPinned = false,
    this.authorName = 'Talent Lead',
    this.authorDesignation = 'Recruiter',
    this.orgName = 'Verified Employer',
    this.orgKycStatus = 'verified',
    this.jobTitle,
    this.isLiked = false,
    this.isFollowingAuthor = false,
    this.isFollowingOrg = false,
    required this.createdAt,
  });

  final int id;
  final int organizationId;
  final String authorId;
  final int? jobId;
  final String postType;
  final String title;
  final String body;
  final List<String> tags;
  final Map<String, dynamic> highlights;
  final int likesCount;
  final int commentsCount;
  final bool isPinned;
  final String authorName;
  final String authorDesignation;
  final String orgName;
  final String orgKycStatus;
  final String? jobTitle;
  final bool isLiked;
  final bool isFollowingAuthor;
  final bool isFollowingOrg;
  final DateTime createdAt;

  factory FeedPostItem.fromMap(Map<String, dynamic> m) => FeedPostItem(
        id: (m['id'] as num).toInt(),
        organizationId: (m['organization_id'] as num).toInt(),
        authorId: m['author_id']?.toString() ?? '',
        jobId: (m['job_id'] as num?)?.toInt(),
        postType: m['post_type']?.toString() ?? 'hiring_alert',
        title: m['title']?.toString() ?? '',
        body: m['body']?.toString() ?? '',
        tags: List<String>.from(m['tags'] ?? const []),
        highlights: m['highlights'] is Map ? Map<String, dynamic>.from(m['highlights'] as Map) : const {},
        likesCount: (m['likes_count'] as num?)?.toInt() ?? 0,
        commentsCount: (m['comments_count'] as num?)?.toInt() ?? 0,
        isPinned: m['is_pinned'] == true,
        authorName: m['author_name']?.toString() ?? 'Talent Lead',
        authorDesignation: m['author_designation']?.toString() ?? 'Recruiter',
        orgName: m['org_name']?.toString() ?? 'Employer',
        orgKycStatus: m['org_kyc_status']?.toString() ?? 'verified',
        jobTitle: m['job_title']?.toString(),
        isLiked: m['is_liked'] == true,
        isFollowingAuthor: m['is_following_author'] == true,
        isFollowingOrg: m['is_following_org'] == true,
        createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ?? DateTime.now(),
      );
}

class FeedPostCommentItem {
  const FeedPostCommentItem({
    required this.id,
    required this.postId,
    required this.userId,
    required this.authorName,
    required this.body,
    required this.createdAt,
  });

  final int id;
  final int postId;
  final String userId;
  final String authorName;
  final String body;
  final DateTime createdAt;

  factory FeedPostCommentItem.fromMap(Map<String, dynamic> m) {
    final prof = m['profiles'] is Map ? Map<String, dynamic>.from(m['profiles'] as Map) : null;
    return FeedPostCommentItem(
      id: (m['id'] as num).toInt(),
      postId: (m['post_id'] as num).toInt(),
      userId: m['user_id']?.toString() ?? '',
      authorName: m['author_name']?.toString() ?? prof?['full_name']?.toString() ?? 'Naukri Member',
      body: m['body']?.toString() ?? '',
      createdAt: DateTime.tryParse(m['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class CreditBalanceMap {
  const CreditBalanceMap({
    this.jobPost = 0,
    this.hotVacancy = 0,
    this.resdexUnlock = 0,
    this.nvite = 0,
    this.aiMatch = 0,
  });

  final int jobPost;
  final int hotVacancy;
  final int resdexUnlock;
  final int nvite;
  final int aiMatch;
}
