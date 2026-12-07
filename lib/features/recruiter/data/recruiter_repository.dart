import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/security/security_validators.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/services/file_compression_service.dart';

class RecruiterRepository {
  RecruiterRepository(this._client);

  final SupabaseClient _client;
  String? get _uid => _client.auth.currentUser?.id;

  Future<CreditBalanceMap> fetchCreditBalances(int orgId) async {
    final raw = await _client.rpc('get_org_credit_balances', params: {'p_org_id': orgId});
    final m = Map<String, dynamic>.from(raw as Map);
    return CreditBalanceMap(
      jobPost: (m['job_post'] as num?)?.toInt() ?? 0,
      hotVacancy: (m['hot_vacancy'] as num?)?.toInt() ?? 0,
      resdexUnlock: (m['resdex_unlock'] as num?)?.toInt() ?? 0,
      nvite: (m['nvite'] as num?)?.toInt() ?? 0,
      aiMatch: (m['ai_match'] as num?)?.toInt() ?? 0,
    );
  }

  Future<List<Map<String, dynamic>>> fetchCreditLedger(int orgId) async {
    final rows = await _client
        .from('credit_ledger')
        .select()
        .eq('organization_id', orgId)
        .order('id', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<JobPosting>> fetchOrgJobs(int orgId) async {
    final rows = await _client
        .from('jobs')
        .select('*, organizations(*)')
        .eq('organization_id', orgId)
        .order('published_at', ascending: false)
        .limit(50);
    return (rows as List).map((e) => JobPosting.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<int> postJobWithCredits(Map<String, dynamic> params) async {
    final res = await _client.rpc('post_job_with_credits', params: params);
    return (res as num).toInt();
  }

  Future<int> updateRecruiterJob(Map<String, dynamic> params) async {
    final res = await _client.rpc('update_recruiter_job', params: params);
    return (res as num).toInt();
  }

  static const Set<String> _allowedJobStatuses = {'active', 'paused', 'closed', 'draft'};

  Future<void> updateJobStatus(int jobId, String status) async {
    final clean = status.trim().toLowerCase();
    if (!_allowedJobStatuses.contains(clean)) {
      throw ArgumentError.value(status, 'status', 'Unsupported job status');
    }
    await _client.from('jobs').update({'status': clean}).eq('id', jobId);
  }

  Future<void> refreshJobFreshness(int jobId) async {
    await _client.from('jobs').update({'last_recruiter_activity_at': DateTime.now().toIso8601String()}).eq('id', jobId);
  }

  Future<JobPosting?> fetchJobById(int jobId) async {
    final row = await _client.from('jobs').select('*, organizations(*)').eq('id', jobId).maybeSingle();
    if (row == null) return null;
    return JobPosting.fromMap(Map<String, dynamic>.from(row as Map));
  }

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
  }) async {
    final res = await _client.rpc('search_resdex_candidates', params: {
      'p_org_id': orgId,
      'p_query': query,
      'p_must_skills': mustSkills,
      'p_exp_min_months': expMinMonths,
      'p_exp_max_months': expMaxMonths,
      'p_ctc_max': ctcMax,
      'p_notice_max_days': noticeMaxDays,
      'p_serving_notice_only': servingNoticeOnly,
      'p_buyout_only': buyoutOnly,
      'p_active_days': activeDays,
      'p_city': city,
      'p_tier1_only': tier1Only,
      'p_verified_skill_only': verifiedSkillOnly,
      'p_has_video_only': hasVideoOnly,
      'p_limit': 35,
    });
    return (res as List).map((e) => ResdexCandidateItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<Map<String, dynamic>> unlockResdexCandidate(int orgId, String candidateId) async {
    final res = await _client.rpc('unlock_resdex_candidate', params: {
      'p_org_id': orgId,
      'p_candidate_id': candidateId,
    });
    return Map<String, dynamic>.from(res as Map);
  }

  Future<int> sendBulkNvites({
    required int orgId,
    required int jobId,
    required List<String> candidateIds,
    required String message,
  }) async {
    final res = await _client.rpc('send_bulk_nvites', params: {
      'p_org_id': orgId,
      'p_job_id': jobId,
      'p_candidate_ids': candidateIds,
      'p_message': message,
    });
    return (res as num).toInt();
  }

  Future<void> saveResdexSearch({required int orgId, required String name, required String booleanQuery, required Map<String, dynamic> filters}) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('resdex_saved_searches').insert({
      'organization_id': orgId,
      'recruiter_id': uid,
      'name': name,
      'boolean_query': booleanQuery,
      'filters': filters,
    });
  }

  Future<List<JobApplicationItem>> fetchJobApplications(int jobId) async {
    final rows = await _client
        .from('job_applications')
        .select(
          '*, jobs(title, blind_hiring), '
          'organizations!job_applications_organization_id_fkey(name), '
          'candidate_profiles!job_applications_candidate_id_fkey(headline, current_city_name, total_experience_months, notice_period_days, current_ctc_amount, profiles!candidate_profiles_user_id_fkey(full_name))',
        )
        .eq('job_id', jobId)
        .order('is_priority_applicant', ascending: false)
        .order('match_score', ascending: false)
        .limit(100);
    return (rows as List).map((e) => JobApplicationItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> transitionStage({
    required int applicationId,
    required String toStage,
    String note = '',
    String? rejectionCode,
    String? rejectionNote,
  }) async {
    await _client.rpc('transition_application_stage', params: {
      'p_application_id': applicationId,
      'p_to_stage': toStage,
      'p_note': note,
      'p_rejection_code': rejectionCode,
      'p_rejection_note': rejectionNote,
    });
  }

  Future<List<Map<String, dynamic>>> fetchInternalNotes(int applicationId) async {
    final rows = await _client
        .from('application_internal_notes')
        .select('*, profiles(full_name)')
        .eq('application_id', applicationId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addInternalNote({required int applicationId, required int orgId, required String body}) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('application_internal_notes').insert({
      'application_id': applicationId,
      'organization_id': orgId,
      'author_id': uid,
      'body': body,
    });
  }

  Future<void> updateApplicationRating(int applicationId, int rating) async {
    await _client.from('job_applications').update({'recruiter_rating': rating}).eq('id', applicationId);
  }

  Future<void> proposeInterviewSlots({
    required int applicationId,
    required int jobId,
    required int orgId,
    required String candidateId,
    required String roundTitle,
    required String mode,
    required String meetingLinkOrVenue,
    required List<Map<String, dynamic>> slots,
  }) async {
    final uid = _uid;
    await _client.from('interviews').insert({
      'application_id': applicationId,
      'job_id': jobId,
      'organization_id': orgId,
      'candidate_id': candidateId,
      'round_title': roundTitle,
      'mode': mode,
      'meeting_link_or_venue': meetingLinkOrVenue,
      'proposed_slots': slots,
      'status': 'slots_proposed',
      'created_by': uid,
    });
    await transitionStage(applicationId: applicationId, toStage: 'tech_round', note: 'Proposed $roundTitle interview slots');
  }

  Future<List<InterviewItem>> fetchOrgInterviews(int orgId) async {
    final rows = await _client
        .from('interviews')
        .select('*, jobs(title), organizations(name)')
        .eq('organization_id', orgId)
        .order('created_at', ascending: false)
        .limit(60);
    return (rows as List).map((e) => InterviewItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> submitScorecard({
    required int interviewId,
    required Map<String, dynamic> criteriaScores,
    required String recommendation,
    required String strengths,
    required String concerns,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('interview_scorecards').upsert({
      'interview_id': interviewId,
      'interviewer_id': uid,
      'criteria_scores': criteriaScores,
      'overall_recommendation': recommendation,
      'strengths': strengths,
      'concerns': concerns,
    }, onConflict: 'interview_id,interviewer_id');
    await _client.from('interviews').update({'status': 'completed'}).eq('id', interviewId);
  }

  Future<void> releaseDigitalOffer({
    required int applicationId,
    required int orgId,
    required String candidateId,
    required String roleTitle,
    required num fixedCtc,
    required num variableCtc,
    required num joiningBonus,
    required num esopValue,
    required DateTime joiningDate,
  }) async {
    final uid = _uid;
    await _client.from('job_offers').insert({
      'application_id': applicationId,
      'organization_id': orgId,
      'candidate_id': candidateId,
      'role_title': roleTitle,
      'fixed_ctc': fixedCtc,
      'variable_ctc': variableCtc,
      'joining_bonus': joiningBonus,
      'esop_value': esopValue,
      'joining_date': joiningDate.toIso8601String().split('T').first,
      'expiry_date': DateTime.now().add(const Duration(days: 7)).toIso8601String().split('T').first,
      'approval_chain': [
        {'stage': 'HR & Finance Approved', 'by': uid, 'at': DateTime.now().toIso8601String()}
      ],
      'status': 'released',
      'created_by': uid,
    });
    await transitionStage(applicationId: applicationId, toStage: 'offered', note: 'Digital Offer Letter released');
  }

  Future<List<Map<String, dynamic>>> fetchTalentPools(int orgId) async {
    final rows = await _client
        .from('talent_pools')
        .select('*, talent_pool_members(candidate_id, tag, note)')
        .eq('organization_id', orgId)
        .order('id', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> createTalentPool(int orgId, String name, String description) async {
    await _client.from('talent_pools').insert({
      'organization_id': orgId,
      'name': name,
      'description': description,
      'created_by': _uid,
    });
  }

  Future<void> addToTalentPool({required int poolId, required String candidateId, String tag = 'Silver Medalist', String note = ''}) async {
    await _client.from('talent_pool_members').upsert({
      'pool_id': poolId,
      'candidate_id': candidateId,
      'added_by': _uid,
      'tag': tag,
      'note': note,
    });
  }

  Future<List<Map<String, dynamic>>> fetchQrDrives(int orgId) async {
    final rows = await _client
        .from('qr_walkin_drives')
        .select('*, jobs(title), walkin_checkins(*)')
        .eq('organization_id', orgId)
        .order('id', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> createQrDrive({required int jobId, required int orgId, required String title, required String driveCode, required String venue}) async {
    await _client.from('qr_walkin_drives').insert({
      'job_id': jobId,
      'organization_id': orgId,
      'title': title,
      'drive_code': driveCode.trim().toUpperCase(),
      'venue': venue,
      'drive_date': DateTime.now().add(const Duration(days: 3)).toIso8601String().split('T').first,
      'created_by': _uid,
    });
  }

  Future<void> updateCheckinStatus(int checkinId, String status, String room) async {
    await _client.from('walkin_checkins').update({'status': status, 'assigned_room': room}).eq('id', checkinId);
  }

  Future<List<Map<String, dynamic>>> fetchVendorLinks(int orgId) async {
    final rows = await _client
        .from('org_vendor_links')
        .select('*, agency:organizations!org_vendor_links_agency_org_id_fkey(name, hq_city)')
        .eq('client_org_id', orgId);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> updateRecruiterVcard({
    required int orgId,
    required String designation,
    required String bio,
    required bool isPublic,
    List<String>? hiringDomains,
  }) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('org_members').update({
      'designation': designation,
      'bio': bio,
      'is_public_recruiter': isPublic,
      'hiring_domains': ?hiringDomains,
    }).eq('organization_id', orgId).eq('user_id', uid);
  }

  Future<String?> uploadOrgLogo({required int orgId, required String fileName, required Uint8List bytes}) async {
    final compressed = await FileCompressionService.compressForUpload(
      bytes: bytes,
      fileName: fileName,
      kind: UploadKind.image,
    );
    final path = SecurityValidators.safeStorageObjectKey('$orgId', 'logo_${compressed.fileName}');
    await _client.storage.from('company-logos').uploadBinary(
          path,
          compressed.bytes,
          fileOptions: FileOptions(upsert: true, contentType: compressed.contentType),
        );
    final publicUrl = _client.storage.from('company-logos').getPublicUrl(path);
    await _client.from('organizations').update({'logo_url': publicUrl}).eq('id', orgId);
    return publicUrl;
  }

  Future<void> updateOrganizationBranding({
    required int orgId,
    required String name,
    required String websiteUrl,
    required String companyType,
    required String industryName,
    required String headcountRange,
    required String hqCity,
    required String about,
    required List<String> perks,
  }) async {
    await _client.from('organizations').update({
      'name': name.trim(),
      'website_url': websiteUrl.trim().isEmpty ? null : websiteUrl.trim(),
      'company_type': companyType,
      'industry_name': industryName,
      'headcount_range': headcountRange,
      'hq_city': hqCity.trim(),
      'about': about.trim(),
      'perks': perks,
    }).eq('id', orgId);
  }

  Future<Map<String, dynamic>> fetchOrgFeedAndFollowers(int orgId) async {
    final raw = await _client.rpc('get_recruiter_org_feed_and_followers', params: {'p_org_id': orgId});
    final m = Map<String, dynamic>.from(raw as Map);
    final posts = (m['posts'] as List? ?? const [])
        .map((e) => FeedPostItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    return {
      'org_followers_count': (m['org_followers_count'] as num?)?.toInt() ?? 0,
      'my_followers_count': (m['my_followers_count'] as num?)?.toInt() ?? 0,
      'posts': posts,
    };
  }

  Future<void> createFeedPost({
    required int orgId,
    required String postType,
    required String title,
    required String body,
    int? jobId,
    List<String> tags = const [],
    bool isPinned = false,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _client.from('feed_posts').insert({
      'organization_id': orgId,
      'author_id': uid,
      'job_id': jobId,
      'post_type': postType,
      'title': title.trim(),
      'body': body.trim(),
      'tags': tags,
      'is_pinned': isPinned,
      'is_published': true,
    });
  }

  Future<void> togglePinPost(int postId, bool nextPinned) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _client.from('feed_posts').update({'is_pinned': nextPinned}).eq('id', postId).eq('author_id', uid);
  }

  Future<void> deleteFeedPost(int postId) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _client.from('feed_posts').delete().eq('id', postId).eq('author_id', uid);
  }

  Future<int> openChatWithCandidate({required int orgId, required String candidateId, required int jobId, required String initialMessage}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    final conv = await _client.from('conversations').upsert({
      'organization_id': orgId,
      'recruiter_id': uid,
      'candidate_id': candidateId,
      'job_id': jobId,
    }, onConflict: 'organization_id,recruiter_id,candidate_id,job_id').select().single();
    if (initialMessage.trim().isNotEmpty) {
      await _client.from('messages').insert({
        'conversation_id': conv['id'],
        'sender_id': uid,
        'message_type': 'text',
        'body': initialMessage.trim(),
      });
    }
    return (conv['id'] as num).toInt();
  }

  Stream<List<ChatMessageItem>> streamConversationMessages(int conversationId) {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true)
        .map((rows) => rows.map(ChatMessageItem.fromMap).toList());
  }

  Future<void> sendConversationMessage(int conversationId, String body) async {
    final uid = _uid;
    if (uid == null || body.trim().isEmpty) return;
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'message_type': 'text',
      'body': body.trim(),
    });
  }

  Future<List<Map<String, dynamic>>> fetchRecruiterPlans() async {
    final rows = await _client.from('subscription_plans').select().eq('audience', 'recruiter').eq('is_active', true).order('sort_order');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<Map<String, int>> fetchFunnelCounts(int orgId) async {
    final raw = await _client.rpc('get_recruiter_funnel_counts', params: {'p_org_id': orgId});
    final m = Map<String, dynamic>.from(raw as Map);
    return {
      'total': (m['total'] as num?)?.toInt() ?? 0,
      'applied': (m['applied'] as num?)?.toInt() ?? 0,
      'shortlisted': (m['shortlisted'] as num?)?.toInt() ?? 0,
      'tech_round': (m['tech_round'] as num?)?.toInt() ?? 0,
      'hr_round': (m['hr_round'] as num?)?.toInt() ?? 0,
      'offered': (m['offered'] as num?)?.toInt() ?? 0,
      'hired': (m['hired'] as num?)?.toInt() ?? 0,
    };
  }

  Future<List<Map<String, dynamic>>> fetchOrgReviews(int orgId) async {
    final rows = await _client
        .from('company_reviews')
        .select()
        .eq('organization_id', orgId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchSavedResdexSearches(int orgId) async {
    final rows = await _client
        .from('resdex_saved_searches')
        .select()
        .eq('organization_id', orgId)
        .order('created_at', ascending: false)
        .limit(20);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> deleteSavedResdexSearch(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _client.from('resdex_saved_searches').delete().eq('id', id);
  }

  Future<void> bulkAddToTalentPool({
    required int poolId,
    required List<String> candidateIds,
    String tag = 'Resdex Shortlist',
    String note = '',
  }) async {
    final uid = _uid;
    final payload = candidateIds
        .map((cid) => {
              'pool_id': poolId,
              'candidate_id': cid,
              'added_by': uid,
              'tag': tag,
              'note': note,
            })
        .toList();
    if (payload.isEmpty) return;
    await _client.from('talent_pool_members').upsert(payload, onConflict: 'pool_id,candidate_id');
  }

  Future<List<Map<String, dynamic>>> fetchOrgScorecards(int orgId) async {
    final rows = await _client
        .from('interview_scorecards')
        .select('*, interviews!inner(id, organization_id, round_title, application_id, candidate_id, jobs(title)), profiles!interview_scorecards_interviewer_id_fkey(full_name)')
        .eq('interviews.organization_id', orgId)
        .order('submitted_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchOrgConversations(int orgId) async {
    final rows = await _client
        .from('conversations')
        .select('*, jobs(title), profiles!conversations_candidate_id_fkey(full_name, email)')
        .eq('organization_id', orgId)
        .order('last_message_at', ascending: false)
        .limit(40);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchOrgTeamMembers(int orgId) async {
    final rows = await _client
        .from('org_members')
        .select('*, profiles!org_members_user_id_fkey(full_name, email)')
        .eq('organization_id', orgId)
        .order('id', ascending: true)
        .limit(40);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchOrgReleasedOffers(int orgId) async {
    final rows = await _client
        .from('job_offers')
        .select('*, candidate_profiles!job_offers_candidate_id_fkey(headline, profiles!candidate_profiles_user_id_fkey(full_name))')
        .eq('organization_id', orgId)
        .order('created_at', ascending: false)
        .limit(40);
    return List<Map<String, dynamic>>.from(rows as List);
  }
}
