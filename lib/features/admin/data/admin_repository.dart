import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRepository {
  const AdminRepository(this._client);
  final SupabaseClient _client;

  static String _slugify(String raw) {
    final cleaned = raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return cleaned.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<Map<String, dynamic>> fetchPlatformStats() async {
    final res = await _client.rpc('admin_get_platform_stats');
    if (res == null) return const {};
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> fetchOrganizationsForKyc() async {
    final rows = await _client
        .from('organizations')
        .select('*, org_kyc_documents(*)')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> reviewKyc({
    required int orgId,
    required String decision,
    required String note,
  }) async {
    await _client.rpc('admin_review_kyc', params: {
      'p_org_id': orgId,
      'p_decision': decision,
      'p_note': note,
    });
  }

  Future<String> createKycSignedUrl(String path) async {
    return _client.storage.from('kyc-documents').createSignedUrl(path, 180);
  }

  Future<List<Map<String, dynamic>>> fetchJobsForModeration() async {
    final rows = await _client
        .from('jobs')
        .select('*, organizations(name, kyc_status, official_domain)')
        .order('moderation_risk_score', ascending: false)
        .order('created_at', ascending: false)
        .limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> moderateJob({
    required int jobId,
    required String status,
    required String note,
  }) async {
    await _client.rpc('admin_moderate_job', params: {
      'p_job_id': jobId,
      'p_status': status,
      'p_note': note,
    });
  }

  Future<int> adjustOrgCredits({
    required int orgId,
    required String creditType,
    required int delta,
    required String reason,
  }) async {
    final res = await _client.rpc('admin_adjust_org_credits', params: {
      'p_org_id': orgId,
      'p_credit_type': creditType,
      'p_delta': delta,
      'p_reason': reason,
    });
    return (res as num).toInt();
  }

  Future<List<Map<String, dynamic>>> fetchCreditLedger() async {
    final rows = await _client
        .from('credit_ledger')
        .select('*, organizations(name)')
        .order('created_at', ascending: false)
        .limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchUsers({String query = ''}) async {
    final raw = await _client.rpc('admin_list_users_with_roles', params: {'p_limit': 150});
    final list = (raw as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (query.trim().isEmpty) return list;
    final q = query.trim().toLowerCase();
    return list.where((u) {
      return (u['full_name']?.toString().toLowerCase().contains(q) ?? false) ||
          (u['email']?.toString().toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Future<void> invokeGovernance({
    required String action,
    String? targetUserId,
    String? status,
    String? reason,
    String? role,
    bool? grant,
  }) async {
    final res = await _client.functions.invoke('admin-governance', body: {
      'action': action,
      'target_user_id': ?targetUserId,
      'status': ?status,
      'reason': ?reason,
      'role': ?role,
      'grant': ?grant,
    });
    if (res.status >= 400) {
      throw Exception(res.data?['error'] ?? 'Governance action failed (${res.status})');
    }
  }

  Future<List<Map<String, dynamic>>> fetchSkills() async {
    final rows = await _client.from('skills_master').select().order('name').limit(150);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addSkill({
    required String name,
    required String category,
    required List<String> aliases,
  }) async {
    await _client.from('skills_master').insert({
      'name': name.trim(),
      'slug': _slugify(name),
      'category': category.trim().isEmpty ? 'Technical' : category.trim(),
      'aliases': aliases,
    });
  }

  Future<List<Map<String, dynamic>>> fetchLocations() async {
    final rows = await _client.from('locations_master').select().order('city').limit(150);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addLocation({
    required String city,
    required String state,
    required bool isPopular,
  }) async {
    await _client.from('locations_master').insert({
      'city': city.trim(),
      'state': state.trim(),
      'country': 'India',
      'is_popular': isPopular,
    });
  }

  Future<void> toggleLocationPopular(int id, bool isPopular) async {
    await _client.from('locations_master').update({'is_popular': isPopular}).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> fetchIndustries() async {
    final rows = await _client.from('industries_master').select().order('name').limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addIndustry(String name) async {
    await _client.from('industries_master').insert({
      'name': name.trim(),
      'slug': _slugify(name),
    });
  }

  Future<List<Map<String, dynamic>>> fetchDepartments() async {
    final rows = await _client.from('departments_master').select().order('name').limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addDepartment(String name) async {
    await _client.from('departments_master').insert({
      'name': name.trim(),
      'slug': _slugify(name),
    });
  }

  Future<List<Map<String, dynamic>>> fetchRolesMaster() async {
    final rows = await _client.from('roles_master').select('*, departments_master(name)').order('name').limit(150);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addRoleMaster({int? departmentId, required String name}) async {
    await _client.from('roles_master').insert({
      'department_id': ?departmentId,
      'name': name.trim(),
      'slug': _slugify(name),
    });
  }

  Future<List<Map<String, dynamic>>> fetchInstitutes() async {
    final rows = await _client.from('institutes_master').select().order('name').limit(150);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> addInstitute({
    required String name,
    required String city,
    required String tier,
  }) async {
    await _client.from('institutes_master').insert({
      'name': name.trim(),
      'city': city.trim(),
      'tier': tier,
    });
  }

  static const Set<String> _allowedTaxonomyTables = {
    'skills_master',
    'locations_master',
    'industries_master',
    'departments_master',
    'roles_master',
    'institutes_master',
  };

  Future<void> toggleTaxonomyActive(String tableName, int id, bool isActive) async {
    if (!_allowedTaxonomyTables.contains(tableName)) {
      throw ArgumentError.value(tableName, 'tableName', 'Unsupported taxonomy table');
    }
    await _client.from(tableName).update({'is_active': isActive}).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> fetchAssessments() async {
    final rows = await _client.from('skill_assessments').select().order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> createAssessment({
    required String title,
    required String skillName,
    required String difficulty,
    required int durationMinutes,
    required int passScorePct,
    required String description,
  }) async {
    await _client.from('skill_assessments').insert({
      'title': title.trim(),
      'skill_name': skillName.trim(),
      'difficulty': difficulty,
      'duration_minutes': durationMinutes,
      'pass_score_pct': passScorePct,
      'description': description.trim(),
      'is_active': true,
    });
  }

  Future<void> toggleAssessment(int id, bool isActive) async {
    await _client.from('skill_assessments').update({'is_active': isActive}).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> fetchCmsMinis() async {
    final rows = await _client.from('cms_minis_banners').select().order('sort_order').order('published_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> createCmsMini({
    required String kind,
    required String title,
    required String subtitle,
    required String tag,
    required String bodyMd,
  }) async {
    await _client.from('cms_minis_banners').insert({
      'kind': kind,
      'title': title.trim(),
      'subtitle': subtitle.trim(),
      'tag': tag.trim(),
      'body_md': bodyMd.trim(),
      'is_published': true,
    });
  }

  Future<void> toggleCmsMini(int id, bool published) async {
    await _client.from('cms_minis_banners').update({'is_published': published}).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> fetchPlans() async {
    final rows = await _client.from('subscription_plans').select().order('audience').order('sort_order');
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> updatePlanPrice(int planId, num priceInr, bool isActive) async {
    if (priceInr < 0) {
      throw ArgumentError.value(priceInr, 'priceInr', 'Plan price cannot be negative');
    }
    await _client.from('subscription_plans').update({'price_inr': priceInr, 'is_active': isActive}).eq('id', planId);
  }

  Future<void> createPlan({
    required String code,
    required String name,
    required String audience,
    required String tier,
    required num priceInr,
    required int durationDays,
    required List<String> features,
  }) async {
    await _client.from('subscription_plans').insert({
      'code': code.trim().toLowerCase().replaceAll(' ', '_'),
      'name': name.trim(),
      'audience': audience,
      'tier': tier.trim().isEmpty ? 'pro' : tier.trim(),
      'price_inr': priceInr,
      'duration_days': durationDays,
      'features': features,
      'is_active': true,
    });
  }

  Future<List<Map<String, dynamic>>> fetchPromoCodes() async {
    final rows = await _client.from('promo_codes').select().order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> createPromoCode({
    required String code,
    required num discountPct,
    required String audience,
    required int maxUses,
  }) async {
    if (discountPct <= 0 || discountPct > 100) {
      throw ArgumentError.value(discountPct, 'discountPct', 'Discount percentage must be between 1 and 100');
    }
    if (maxUses < 1) {
      throw ArgumentError.value(maxUses, 'maxUses', 'Max uses must be positive');
    }
    await _client.from('promo_codes').insert({
      'code': code.trim().toUpperCase(),
      'discount_pct': discountPct,
      'audience': audience,
      'max_uses': maxUses,
      'is_active': true,
    });
  }

  Future<void> togglePromoCode(int id, bool isActive) async {
    await _client.from('promo_codes').update({'is_active': isActive}).eq('id', id);
  }

  Future<Map<String, dynamic>> fetchFeatureFlags() async {
    final row = await _client.from('system_settings').select('value').eq('key', 'feature_flags').maybeSingle();
    return Map<String, dynamic>.from(row?['value'] ?? const {});
  }

  Future<void> saveFeatureFlags(Map<String, dynamic> flags) async {
    await _client.from('system_settings').upsert({
      'key': 'feature_flags',
      'value': flags,
      'updated_by': _client.auth.currentUser?.id,
    });
  }

  Future<Map<String, dynamic>> fetchPlatformAnnouncement() async {
    final row = await _client.from('system_settings').select('value').eq('key', 'platform_announcement').maybeSingle();
    return Map<String, dynamic>.from(row?['value'] ?? const {'enabled': false, 'title': '', 'message': ''});
  }

  Future<void> savePlatformAnnouncement({
    required bool enabled,
    required String title,
    required String message,
  }) async {
    await _client.from('system_settings').upsert({
      'key': 'platform_announcement',
      'value': {
        'enabled': enabled,
        'title': title.trim(),
        'message': message.trim(),
      },
      'description': 'Global portal banner broadcast managed by Admin',
      'updated_by': _client.auth.currentUser?.id,
    });
  }

  Future<List<Map<String, dynamic>>> fetchFraudReports() async {
    final rows = await _client.from('fraud_reports').select().order('created_at', ascending: false).limit(80);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> resolveFraudReport(int id, String status, String note) async {
    await _client.from('fraud_reports').update({
      'status': status,
      'resolution_note': note,
      'resolved_by': _client.auth.currentUser?.id,
      'resolved_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
  }

  Future<List<Map<String, dynamic>>> fetchReviewsForModeration() async {
    final rows = await _client
        .from('company_reviews')
        .select('*, organizations(name)')
        .order('created_at', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> moderateReview(int reviewId, String status) async {
    await _client.from('company_reviews').update({'moderation_status': status}).eq('id', reviewId);
  }

  Future<List<Map<String, dynamic>>> fetchSalariesForModeration() async {
    final rows = await _client
        .from('company_salaries')
        .select('*, organizations(name)')
        .order('created_at', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> moderateSalary(int salaryId, String status) async {
    await _client.from('company_salaries').update({'moderation_status': status}).eq('id', salaryId);
  }

  Future<List<Map<String, dynamic>>> fetchFeedPostsForModeration() async {
    final rows = await _client
        .from('feed_posts')
        .select('*, organizations(name)')
        .order('created_at', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> moderateFeedPost(int postId, bool isPublished) async {
    await _client.from('feed_posts').update({'is_published': isPublished}).eq('id', postId);
  }

  Future<void> deleteFeedPost(int postId) async {
    await _client.from('feed_posts').delete().eq('id', postId);
  }

  Future<List<Map<String, dynamic>>> fetchAuditLogs() async {
    final rows = await _client.from('admin_audit_logs').select().order('created_at', ascending: false).limit(100);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<Map<String, dynamic>> fetchSystemSetting(String key) async {
    final row = await _client.from('system_settings').select('value').eq('key', key).maybeSingle();
    final val = row?['value'];
    if (val is Map) return Map<String, dynamic>.from(val);
    return const {};
  }

  Future<void> saveSystemSetting(
    String key,
    Map<String, dynamic> value, {
    String? description,
  }) async {
    await _client.from('system_settings').upsert({
      'key': key,
      'value': value,
      'description': ?description,
      'updated_by': _client.auth.currentUser?.id,
    });
  }

  Future<void> logAdminAudit({
    required String action,
    required String entityType,
    required String entityId,
    required String reason,
    Map<String, dynamic>? diffAfter,
  }) async {
    try {
      await _client.from('admin_audit_logs').insert({
        'actor_id': _client.auth.currentUser?.id,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'reason': reason,
        'diff_after': ?diffAfter,
      });
    } catch (_) {}
  }

  Future<Map<String, dynamic>> fetchLiveOperationalPulse() async {
    final sw = Stopwatch()..start();
    final [
      cpRows,
      resumeRows,
      interviewRows,
      activeJobsRows,
    ] = await Future.wait<List<dynamic>>([
      _client
          .from('candidate_profiles')
          .select('user_id, completeness_score, current_city_name, total_experience_months')
          .limit(300),
      _client.from('candidate_resumes').select('id, parsed_text').limit(300),
      _client.from('interviews').select('id, status').limit(300),
      _client.from('jobs').select('id, city_names, industry_name, applicants_count, status').eq('status', 'active').limit(300),
    ]);
    sw.stop();

    final cands = cpRows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final resumes = resumeRows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final ivs = interviewRows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final jobs = activeJobsRows.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    final profile80Count = cands.where((c) => ((c['completeness_score'] as num?) ?? 0) >= 80).length;
    final pendingParseCount = resumes.where((r) => (r['parsed_text']?.toString().trim().length ?? 0) < 30).length;

    final cityStats = <String, ({int jobs, int candidates})>{};
    for (final c in cands) {
      final city = (c['current_city_name']?.toString().trim().isNotEmpty == true)
          ? c['current_city_name'].toString().trim()
          : 'Remote / Other';
      final cur = cityStats[city] ?? (jobs: 0, candidates: 0);
      cityStats[city] = (jobs: cur.jobs, candidates: cur.candidates + 1);
    }
    for (final j in jobs) {
      final list = List<String>.from(j['city_names'] ?? const []);
      for (final rawC in list.isEmpty ? ['Remote'] : list) {
        final cur = cityStats[rawC] ?? (jobs: 0, candidates: 0);
        cityStats[rawC] = (jobs: cur.jobs + 1, candidates: cur.candidates);
      }
    }

    return {
      'latency_ms': sw.elapsedMilliseconds,
      'candidates_80_plus': profile80Count,
      'total_candidates_sampled': cands.length,
      'resumes_total': resumes.length,
      'resumes_pending_parse': pendingParseCount,
      'interviews_total': ivs.length,
      'active_jobs_sampled': jobs.length,
      'liquidity_ratio': jobs.isEmpty ? 0.0 : (cands.length / jobs.length),
      'city_breakdown': cityStats.entries
          .map((e) => {
                'city': e.key,
                'jobs': e.value.jobs,
                'candidates': e.value.candidates,
              })
          .toList()
        ..sort((a, b) => (((b['jobs'] as int) + (b['candidates'] as int))).compareTo((a['jobs'] as int) + (a['candidates'] as int))),
    };
  }

  Future<List<Map<String, dynamic>>> fetchCandidatesDeep() async {
    final rows = await _client
        .from('candidate_profiles')
        .select('*, profiles!candidate_profiles_user_id_fkey(id, full_name, email, phone, account_status, created_at)')
        .order('updated_at', ascending: false)
        .limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<List<Map<String, dynamic>>> fetchWalkinDrivesAdmin() async {
    final rows = await _client
        .from('qr_walkin_drives')
        .select('*, organizations(name), jobs(title)')
        .order('id', ascending: false)
        .limit(60);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> toggleWalkinDriveActive(int driveId, bool isActive) async {
    await _client.from('qr_walkin_drives').update({'is_active': isActive}).eq('id', driveId);
  }

  Future<void> updateJobAdminOverride(
    int jobId,
    Map<String, dynamic> patch, {
    String reason = 'Admin job lifecycle override',
  }) async {
    await _client.from('jobs').update(patch).eq('id', jobId);
    await logAdminAudit(
      action: 'admin_job_override',
      entityType: 'job',
      entityId: '$jobId',
      reason: reason,
      diffAfter: patch,
    );
  }

  Future<void> updateOrgEntityType(int orgId, String companyType, {String reason = 'Updated entity classification'}) async {
    await _client.from('organizations').update({'company_type': companyType}).eq('id', orgId);
    await logAdminAudit(
      action: 'update_org_type',
      entityType: 'organization',
      entityId: '$orgId',
      reason: reason,
      diffAfter: {'company_type': companyType},
    );
  }
}
