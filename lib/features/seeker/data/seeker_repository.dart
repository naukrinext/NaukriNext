import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/cache/local_cache.dart';
import '../../../core/security/security_validators.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/models/user_models.dart';
import '../../../shared/services/file_compression_service.dart';
import '../../../shared/services/resume_smart_parser.dart';

class SeekerProfileBundle {
  const SeekerProfileBundle({
    required this.profile,
    required this.skills,
    this.itSkills = const [],
    required this.experiences,
    required this.careerBreaks,
    required this.educations,
    required this.projects,
    this.certifications = const [],
    required this.resumes,
    required this.blockedCompanies,
    required this.profileViewsCount,
    required this.recentViewers,
    this.followedOrgsCount = 0,
    this.followedRecruitersCount = 0,
  });

  final CandidateProfile profile;
  final List<CandidateSkill> skills;
  final List<CandidateItSkill> itSkills;
  final List<CandidateExperience> experiences;
  final List<CandidateCareerBreak> careerBreaks;
  final List<CandidateEducation> educations;
  final List<CandidateProject> projects;
  final List<CandidateCertification> certifications;
  final List<CandidateResume> resumes;
  final List<Map<String, dynamic>> blockedCompanies;
  final int profileViewsCount;
  final List<Map<String, dynamic>> recentViewers;
  final int followedOrgsCount;
  final int followedRecruitersCount;
}

class SeekerRepository {
  SeekerRepository(this._client);

  final SupabaseClient _client;

  String? get _uid => _client.auth.currentUser?.id;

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
  }) async {
    final res = await _client.rpc('search_jobs_cursor', params: {
      'p_query': query,
      'p_city': city,
      'p_exp_months': expMonths,
      'p_work_modes': workModes,
      'p_salary_min': salaryMin,
      'p_hide_undisclosed': hideUndisclosed,
      'p_freshness_days': freshnessDays,
      'p_industries': industries,
      'p_departments': departments,
      'p_company_types': companyTypes,
      'p_job_types': jobTypes,
      'p_notice_max_days': noticeMaxDays,
      'p_buyout_only': buyoutOnly,
      'p_sort': sort,
      'p_cursor_published_at': cursorPublishedAt?.toIso8601String(),
      'p_cursor_id': cursorId,
      'p_limit': limit,
    });
    final rawList = (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final isDefaultFeed = query == null &&
        city == null &&
        expMonths == null &&
        workModes == null &&
        salaryMin == null &&
        !hideUndisclosed &&
        freshnessDays == null &&
        industries == null &&
        departments == null &&
        companyTypes == null &&
        jobTypes == null &&
        noticeMaxDays == null &&
        !buyoutOnly &&
        sort == 'date' &&
        cursorPublishedAt == null &&
        cursorId == null;
    if (isDefaultFeed && rawList.isNotEmpty) {
      LocalAppCache.saveDashboardJobs(rawList);
    }
    return rawList.map(JobPosting.fromMap).toList();
  }

  Future<void> _ensureCandidateProfile(String uid) async {
    await _client.from('candidate_profiles').upsert({'user_id': uid}, onConflict: 'user_id');
  }

  Future<bool> toggleSaveJob(int jobId, bool currentlySaved) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please log in to save jobs');
    if (currentlySaved) {
      await _client.from('saved_jobs').delete().eq('candidate_id', uid).eq('job_id', jobId);
      return false;
    } else {
      await _ensureCandidateProfile(uid);
      await _client.from('saved_jobs').upsert({'candidate_id': uid, 'job_id': jobId});
      return true;
    }
  }

  Future<List<JobPosting>> fetchSavedJobs() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('saved_jobs')
        .select('jobs(*, organizations(*))')
        .eq('candidate_id', uid)
        .order('created_at', ascending: false)
        .limit(50);
    return (rows as List)
        .where((r) => r['jobs'] != null)
        .map((r) => JobPosting.fromMap(Map<String, dynamic>.from(r['jobs'] as Map)).copyWith(isSaved: true))
        .toList();
  }

  Future<List<ScreeningQuestion>> fetchScreeningQuestions(int jobId) async {
    final rows = await _client
        .from('job_screening_questions')
        .select()
        .eq('job_id', jobId)
        .order('sort_order');
    return (rows as List).map((e) => ScreeningQuestion.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<int> submitJobApplication({
    required int jobId,
    int? resumeId,
    String coverNote = '',
    List<Map<String, dynamic>> screeningAnswers = const [],
    bool usePriority = false,
    String sourceChannel = 'organic',
  }) async {
    final res = await _client.rpc('submit_job_application', params: {
      'p_job_id': jobId,
      'p_resume_id': resumeId,
      'p_cover_note': coverNote,
      'p_screening_answers': screeningAnswers,
      'p_use_priority': usePriority,
      'p_source_channel': sourceChannel,
    });
    return (res as num).toInt();
  }

  Future<Map<String, dynamic>> analyzeAtsMatch(int jobId, {int? resumeId, String? customText}) async {
    final resp = await _client.functions.invoke('analyze-ats-match', body: {
      'job_id': jobId,
      'resume_id': resumeId,
      'custom_resume_text': customText,
    });
    return Map<String, dynamic>.from(resp.data as Map);
  }

  Future<SeekerProfileBundle?> fetchMyFullProfile() async {
    final uid = _uid;
    if (uid == null || _client.auth.currentSession == null) return null;

    final raw = await _client.rpc('get_seeker_profile_bundle');
    if (raw == null) return null;
    final bundle = Map<String, dynamic>.from(raw as Map);
    final compactForDisk = Map<String, dynamic>.from(bundle);
    if (compactForDisk['resumes'] is List) {
      compactForDisk['resumes'] = (compactForDisk['resumes'] as List).map((r) {
        if (r is Map) {
          final copy = Map<String, dynamic>.from(r);
          copy.remove('parsed_text');
          return copy;
        }
        return r;
      }).toList();
    }
    LocalAppCache.saveSeekerBundle(uid, compactForDisk);
    return parseProfileBundle(uid, bundle);
  }

  static SeekerProfileBundle parseProfileBundle(String uid, Map<String, dynamic> bundle) {
    final cpMap = bundle['profile'] is Map
        ? Map<String, dynamic>.from(bundle['profile'] as Map)
        : <String, dynamic>{'user_id': uid};
    final viewsList = (bundle['recent_viewers'] as List? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final followingCounts = bundle['following_counts'] is Map
        ? Map<String, dynamic>.from(bundle['following_counts'] as Map)
        : const <String, dynamic>{};

    return SeekerProfileBundle(
      profile: CandidateProfile.fromMap(cpMap),
      skills: (bundle['skills'] as List? ?? const [])
          .map((e) => CandidateSkill.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      itSkills: (bundle['it_skills'] as List? ?? const [])
          .map((e) => CandidateItSkill.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      experiences: (bundle['experiences'] as List? ?? const [])
          .map((e) => CandidateExperience.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      careerBreaks: (bundle['career_breaks'] as List? ?? const [])
          .map((e) => CandidateCareerBreak.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      educations: (bundle['educations'] as List? ?? const [])
          .map((e) => CandidateEducation.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      projects: (bundle['projects'] as List? ?? const [])
          .map((e) => CandidateProject.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      certifications: (bundle['certifications'] as List? ?? const [])
          .map((e) => CandidateCertification.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      resumes: (bundle['resumes'] as List? ?? const [])
          .map((e) => CandidateResume.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      blockedCompanies: (bundle['blocked_companies'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      profileViewsCount: viewsList.length,
      recentViewers: viewsList,
      followedOrgsCount: (followingCounts['orgs'] as num?)?.toInt() ?? 0,
      followedRecruitersCount: (followingCounts['recruiters'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> updateCandidateProfile(Map<String, dynamic> patch) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_profiles').upsert({
      'user_id': uid,
      ...patch,
      'profile_refreshed_at': DateTime.now().toIso8601String(),
    }, onConflict: 'user_id');
  }

  Future<void> updateBasicAccountProfile({required String fullName, String? phone}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('profiles').update({
      'full_name': fullName.trim(),
      if (phone != null) 'phone': phone.trim().isEmpty ? null : phone.trim(),
    }).eq('id', uid);
  }

  Future<String> uploadAvatar({required String fileName, required Uint8List bytes}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    final compressed = await FileCompressionService.compressForUpload(
      bytes: bytes,
      fileName: fileName,
      kind: UploadKind.image,
    );
    final path = SecurityValidators.safeStorageObjectKey(uid, 'avatar_${compressed.fileName}');
    await _client.storage.from('avatars').uploadBinary(
          path,
          compressed.bytes,
          fileOptions: FileOptions(upsert: true, contentType: compressed.contentType),
        );
    final publicUrl = _client.storage.from('avatars').getPublicUrl(path);
    await _client.from('profiles').update({'avatar_url': publicUrl}).eq('id', uid);
    return publicUrl;
  }

  Future<Map<String, dynamic>> uploadResume({
    required String title,
    required String fileName,
    required Uint8List bytes,
    String parsedText = '',
    bool applyToProfile = true,
    List<String> skillCatalog = const [],
    List<String> cityCatalog = const [],
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    final check = SecurityValidators.validateUploadFile(
      fileName: fileName,
      bytes: bytes,
      kind: UploadKind.resume,
    );
    if (!check.isValid) throw Exception(check.error!);
    await _ensureCandidateProfile(uid);

    // 1. EXTRACT & PARSE FULL RESUME DATA FIRST (from untouched raw bytes)
    final extracted = await ResumeSmartParser.extractFromBytes(bytes, fileName: fileName);
    var combinedText = parsedText.trim().length >= extracted.text.trim().length
        ? parsedText.trim()
        : extracted.text.trim();

    Map<String, dynamic> serverData = const {};
    try {
      final resp = await _client.functions.invoke('parse-resume', body: {
        if (combinedText.trim().isNotEmpty) 'raw_text': combinedText,
        'apply_to_profile': false,
      });
      if (resp.data is Map) {
        serverData = Map<String, dynamic>.from(resp.data as Map);
      }
    } catch (_) {}

    final serverPreview = serverData['extracted_preview']?.toString() ?? '';
    if (combinedText.trim().length < 40 && serverPreview.length > combinedText.trim().length) {
      combinedText = serverPreview;
    }

    final mergedCatalog = <String>{
      ...skillCatalog,
      ...List<String>.from(serverData['detected_skills'] ?? const []),
    }.toList();

    final parsed = ResumeSmartParser.parse(
      combinedText,
      extractedLinks: extracted.links,
      skillCatalog: mergedCatalog,
      cityCatalog: cityCatalog,
    );
    final jsonPayload = parsed.toParsedJson();

    // 2. GATHER & STORE ALL EXTRACTED DATA INTO PROFILE BEFORE UPLOADING COMPRESSED BINARY
    Map<String, int> importedCounts = const {};
    if (applyToProfile) {
      importedCounts = await applyParsedResumeToProfile(parsed);
    }

    // 3. COMPRESS DOCUMENT TOWARD ~30 KB BEFORE STORAGE UPLOAD
    final compressed = await FileCompressionService.compressForUpload(
      bytes: bytes,
      fileName: fileName,
      kind: UploadKind.resume,
      extractedText: parsed.rawText.isNotEmpty ? parsed.rawText : combinedText,
    );

    // 4. UPLOAD COMPRESSED BINARY TO SUPABASE STORAGE & SAVE RECORD
    final path = SecurityValidators.safeStorageObjectKey(uid, compressed.fileName);
    await _client.storage.from('resumes').uploadBinary(
          path,
          compressed.bytes,
          fileOptions: FileOptions(upsert: true, contentType: compressed.contentType),
        );
    await _client.from('candidate_resumes').update({'is_default': false}).eq('user_id', uid);
    final storedText = parsed.rawText.isNotEmpty ? parsed.rawText : combinedText;
    final inserted = await _client
        .from('candidate_resumes')
        .insert({
          'user_id': uid,
          'title': title.isEmpty ? 'Resume' : title,
          'storage_path': path,
          'file_name': compressed.fileName,
          'file_size_bytes': compressed.bytes.length,
          'parsed_text': storedText.length > 30000 ? storedText.substring(0, 30000) : storedText,
          'parsed_json': jsonPayload,
          'is_default': true,
        })
        .select()
        .single();

    final resumeId = (inserted['id'] as num).toInt();
    return {
      ...jsonPayload,
      'resume_id': resumeId,
      'parsed_data': parsed,
      'imported_counts': importedCounts,
      'original_bytes': compressed.originalBytesCount,
      'compressed_bytes': compressed.compressedBytesCount,
      'compression_label': compressed.summaryLabel,
    };
  }

  Future<Map<String, dynamic>> reparseResume({
    required int resumeId,
    required String storagePath,
    bool applyToProfile = true,
    List<String> skillCatalog = const [],
    List<String> cityCatalog = const [],
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    final row = await _client
        .from('candidate_resumes')
        .select('storage_path, file_name, parsed_text')
        .eq('id', resumeId)
        .eq('user_id', uid)
        .maybeSingle();

    final resolvedPath = storagePath.isNotEmpty ? storagePath : (row?['storage_path']?.toString() ?? '');
    final fileName = row?['file_name']?.toString() ?? 'resume.pdf';
    var bestText = row?['parsed_text']?.toString() ?? '';
    var extractedLinks = <String>[];

    if (resolvedPath.isNotEmpty) {
      try {
        final rawBytes = await _client.storage.from('resumes').download(resolvedPath);
        final ext = await ResumeSmartParser.extractFromBytes(rawBytes, fileName: fileName);
        extractedLinks = ext.links;
        if (ext.text.trim().length > bestText.trim().length || (!bestText.contains('\n') && ext.text.contains('\n'))) {
          bestText = ext.text;
        }
      } catch (_) {}
    }

    return _finalizeResumeParse(
      uid: uid,
      resumeId: resumeId,
      storagePath: resolvedPath,
      seedText: bestText,
      seedLinks: extractedLinks,
      applyToProfile: applyToProfile,
      skillCatalog: skillCatalog,
      cityCatalog: cityCatalog,
    );
  }

  Future<Map<String, dynamic>> _finalizeResumeParse({
    required String uid,
    required int resumeId,
    required String storagePath,
    required String seedText,
    required List<String> seedLinks,
    required bool applyToProfile,
    required List<String> skillCatalog,
    required List<String> cityCatalog,
  }) async {
    Map<String, dynamic> serverData = const {};
    try {
      final resp = await _client.functions.invoke('parse-resume', body: {
        'resume_id': resumeId,
        'storage_path': storagePath,
        if (seedText.trim().isNotEmpty) 'raw_text': seedText,
        'apply_to_profile': false,
      });
      if (resp.data is Map) {
        serverData = Map<String, dynamic>.from(resp.data as Map);
      }
    } catch (_) {}

    // Pick richest extracted text
    var richText = seedText;
    final serverPreview = serverData['extracted_preview']?.toString() ?? '';
    if (richText.trim().length < 40 && serverPreview.length > richText.trim().length) {
      richText = serverPreview;
    }
    if (richText.trim().length < 40) {
      try {
        final dbRow = await _client.from('candidate_resumes').select('parsed_text').eq('id', resumeId).maybeSingle();
        final dbText = dbRow?['parsed_text']?.toString() ?? '';
        if (dbText.length > richText.trim().length) richText = dbText;
      } catch (_) {}
    }

    final mergedCatalog = <String>{
      ...skillCatalog,
      ...List<String>.from(serverData['detected_skills'] ?? const []),
    }.toList();

    final parsed = ResumeSmartParser.parse(
      richText,
      extractedLinks: seedLinks,
      skillCatalog: mergedCatalog,
      cityCatalog: cityCatalog,
    );

    final jsonPayload = parsed.toParsedJson();
    try {
      await _client
          .from('candidate_resumes')
          .update({
            if (parsed.rawText.isNotEmpty)
              'parsed_text': parsed.rawText.length > 30000 ? parsed.rawText.substring(0, 30000) : parsed.rawText,
            'parsed_json': jsonPayload,
          })
          .eq('id', resumeId)
          .eq('user_id', uid);
    } catch (_) {}

    Map<String, int> importedCounts = const {};
    if (applyToProfile) {
      importedCounts = await applyParsedResumeToProfile(parsed);
    }

    return {
      ...jsonPayload,
      'resume_id': resumeId,
      'parsed_data': parsed,
      'imported_counts': importedCounts,
    };
  }

  /// Imports all selected structured resume sections into candidate tables without creating duplicates.
  Future<Map<String, int>> applyParsedResumeToProfile(
    ParsedResumeData data, {
    bool applyIdentity = true,
    bool applySummary = true,
    bool applySkills = true,
    bool applyExperiences = true,
    bool applyProjects = true,
    bool applyEducations = true,
    bool applyCertifications = true,
    bool applyLinks = true,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Not signed in');
    await _ensureCandidateProfile(uid);

    int addedSkills = 0;
    int addedExps = 0;
    int addedProjects = 0;
    int addedEdus = 0;
    int addedCerts = 0;
    int addedLinks = 0;

    // 1. Identity & Core Profile Details
    if (applyIdentity) {
      final profPatch = <String, dynamic>{};
      if ((data.fullName ?? '').trim().length >= 3) {
        profPatch['full_name'] = data.fullName!.trim();
      }
      if ((data.phone ?? '').trim().length >= 7) {
        profPatch['phone'] = data.phone!.trim();
      }
      if (profPatch.isNotEmpty) {
        await _client.from('profiles').update(profPatch).eq('id', uid);
      }
    }

    final existingCp = await _client
        .from('candidate_profiles')
        .select('headline, summary, current_designation, current_company, current_city_name, total_experience_months, career_prefs')
        .eq('user_id', uid)
        .maybeSingle();

    final cpPatch = <String, dynamic>{
      'profile_refreshed_at': DateTime.now().toIso8601String(),
    };
    if (applyIdentity) {
      if ((data.headline ?? '').trim().isNotEmpty) cpPatch['headline'] = data.headline!.trim();
      if ((data.currentDesignation ?? '').trim().isNotEmpty) cpPatch['current_designation'] = data.currentDesignation!.trim();
      if ((data.currentCompany ?? '').trim().isNotEmpty) cpPatch['current_company'] = data.currentCompany!.trim();
      if ((data.city ?? '').trim().isNotEmpty) cpPatch['current_city_name'] = data.city!.trim();
      if (data.detectedYears != null && data.detectedYears! > 0) {
        cpPatch['total_experience_months'] = (data.detectedYears! * 12).round();
        cpPatch['work_status'] = 'experienced';
      } else if (data.experiences.isEmpty && data.educations.isNotEmpty) {
        cpPatch['work_status'] = 'fresher';
      }
      if (data.languages.isNotEmpty) {
        final prefs = Map<String, dynamic>.from((existingCp?['career_prefs'] as Map?) ?? const {});
        prefs['languages'] = data.languages;
        cpPatch['career_prefs'] = prefs;
      }
    }
    if (applySummary && (data.summary ?? '').trim().isNotEmpty) {
      cpPatch['summary'] = data.summary!.trim();
    }
    await _client.from('candidate_profiles').update(cpPatch).eq('user_id', uid);

    // 2. Skills (Upsert without duplication)
    if (applySkills && data.skills.isNotEmpty) {
      for (final sk in data.skills.take(30)) {
        await _client.from('candidate_skills').upsert(
          {
            'user_id': uid,
            'skill_name': sk.trim(),
            'proficiency': 'intermediate',
          },
          onConflict: 'user_id,skill_name',
        );
        addedSkills++;
      }
    }

    // 3. Work Experience Entries (Dedup by company + designation)
    if (applyExperiences && data.experiences.isNotEmpty) {
      final existingRows = await _client.from('candidate_experiences').select('company_name, designation').eq('user_id', uid);
      final seen = (existingRows as List)
          .map((e) => '${(e['company_name'] ?? '').toString().toLowerCase()}|${(e['designation'] ?? '').toString().toLowerCase()}')
          .toSet();
      for (final exp in data.experiences) {
        final key = '${exp.companyName.toLowerCase()}|${exp.designation.toLowerCase()}';
        if (seen.contains(key)) continue;
        seen.add(key);
        await _client.from('candidate_experiences').insert({...exp.toMap(), 'user_id': uid});
        addedExps++;
      }
    }

    // 4. Education / Studies (Dedup by degree + institute)
    if (applyEducations && data.educations.isNotEmpty) {
      final existingRows = await _client.from('candidate_educations').select('degree_name, institute_name').eq('user_id', uid);
      final seen = (existingRows as List)
          .map((e) => '${(e['degree_name'] ?? '').toString().toLowerCase()}|${(e['institute_name'] ?? '').toString().toLowerCase()}')
          .toSet();
      for (final ed in data.educations) {
        final key = '${ed.degreeName.toLowerCase()}|${ed.instituteName.toLowerCase()}';
        if (seen.contains(key)) continue;
        seen.add(key);
        await _client.from('candidate_educations').insert({...ed.toMap(), 'user_id': uid});
        addedEdus++;
      }
    }

    // 5. Projects (Dedup by project title)
    if (applyProjects && data.projects.isNotEmpty) {
      final existingRows = await _client.from('candidate_projects').select('title').eq('user_id', uid);
      final seen = (existingRows as List).map((e) => (e['title'] ?? '').toString().toLowerCase()).toSet();
      for (final p in data.projects) {
        final key = p.title.toLowerCase();
        if (seen.contains(key)) continue;
        seen.add(key);
        await _client.from('candidate_projects').insert({...p.toMap(), 'user_id': uid});
        addedProjects++;
      }
    }

    // 6. Certifications, Achievements, Awards & Online Profile Links
    if ((applyCertifications || applyLinks) && data.certifications.isNotEmpty) {
      final existingRows = await _client.from('candidate_certifications').select('kind, title, url').eq('user_id', uid);
      final seenTitles = (existingRows as List)
          .map((e) => '${(e['kind'] ?? '').toString().toLowerCase()}|${(e['title'] ?? '').toString().toLowerCase()}')
          .toSet();
      final seenUrls = (existingRows)
          .map((e) => (e['url'] ?? '').toString().toLowerCase().trim())
          .where((u) => u.isNotEmpty)
          .toSet();

      for (final c in data.certifications) {
        final isOnlineProfile = c.kind == 'online_profile';
        if (isOnlineProfile && !applyLinks) continue;
        if (!isOnlineProfile && !applyCertifications) continue;
        final urlKey = (c.url ?? '').toLowerCase().trim();
        final titleKey = '${c.kind.toLowerCase()}|${c.title.toLowerCase()}';
        if (urlKey.isNotEmpty && seenUrls.contains(urlKey)) continue;
        if (!isOnlineProfile && seenTitles.contains(titleKey)) continue;
        seenTitles.add(titleKey);
        if (urlKey.isNotEmpty) seenUrls.add(urlKey);
        await _client.from('candidate_certifications').insert({...c.toMap(), 'user_id': uid});
        if (isOnlineProfile) {
          addedLinks++;
        } else {
          addedCerts++;
        }
      }
    }

    return {
      'skills': addedSkills,
      'experiences': addedExps,
      'projects': addedProjects,
      'educations': addedEdus,
      'certifications': addedCerts,
      'links': addedLinks,
    };
  }

  Future<String> getResumeSignedUrl(String storagePath) async {
    return _client.storage.from('resumes').createSignedUrl(storagePath, 180);
  }

  Future<void> setDefaultResume(int resumeId) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('candidate_resumes').update({'is_default': false}).eq('user_id', uid);
    await _client.from('candidate_resumes').update({'is_default': true}).eq('id', resumeId).eq('user_id', uid);
  }

  Future<void> deleteResume(int resumeId, {String? storagePath}) async {
    final uid = _uid;
    if (uid == null) return;
    await _client.from('candidate_resumes').delete().eq('id', resumeId).eq('user_id', uid);
    if (storagePath != null && storagePath.isNotEmpty) {
      try {
        await _client.storage.from('resumes').remove([storagePath]);
      } catch (_) {}
    }
  }

  Future<void> addSkill(String skillName, String proficiency) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_skills').upsert(
      {'user_id': uid, 'skill_name': skillName.trim(), 'proficiency': proficiency},
      onConflict: 'user_id,skill_name',
    );
  }

  Future<void> deleteSkill(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_skills').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addItSkill(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_it_skills').insert({...payload, 'user_id': uid});
  }

  Future<void> updateItSkill(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_it_skills').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteItSkill(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_it_skills').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addCertification(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_certifications').insert({...payload, 'user_id': uid});
  }

  Future<void> updateCertification(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_certifications').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteCertification(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_certifications').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addExperience(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_experiences').insert({...payload, 'user_id': uid});
  }

  Future<void> updateExperience(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_experiences').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteExperience(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_experiences').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addCareerBreak(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_career_breaks').insert({...payload, 'user_id': uid});
  }

  Future<void> updateCareerBreak(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_career_breaks').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteCareerBreak(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_career_breaks').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addEducation(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_educations').insert({...payload, 'user_id': uid});
  }

  Future<void> updateEducation(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_educations').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteEducation(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_educations').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addProject(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _ensureCandidateProfile(uid);
    await _client.from('candidate_projects').insert({...payload, 'user_id': uid});
  }

  Future<void> updateProject(int id, Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_projects').update(payload).eq('id', id).eq('user_id', uid);
  }

  Future<void> deleteProject(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('candidate_projects').delete().eq('id', id).eq('user_id', uid);
  }

  Future<void> addBlockedCompany(String term) async {
    final uid = _uid;
    if (uid == null) return;
    await _ensureCandidateProfile(uid);
    await _client.from('blocked_companies').upsert({'candidate_id': uid, 'blocked_term': term.trim()}, onConflict: 'candidate_id,blocked_term');
  }

  Future<void> deleteBlockedCompany(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please sign in first');
    await _client.from('blocked_companies').delete().eq('id', id).eq('candidate_id', uid);
  }

  Future<List<JobApplicationItem>> fetchMyApplications() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('job_applications')
        .select('*, jobs(title, blind_hiring), organizations!job_applications_organization_id_fkey(name)')
        .eq('candidate_id', uid)
        .order('created_at', ascending: false)
        .limit(50);
    return (rows as List).map((e) => JobApplicationItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<Map<String, dynamic>>> fetchApplicationEvents(int appId) async {
    final rows = await _client
        .from('application_events')
        .select()
        .eq('application_id', appId)
        .eq('is_candidate_visible', true)
        .order('created_at', ascending: true);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> withdrawApplication(int appId) async {
    await _client.rpc('transition_application_stage', params: {
      'p_application_id': appId,
      'p_to_stage': 'withdrawn',
      'p_note': 'Candidate withdrew application',
    });
  }

  Future<List<InterviewItem>> fetchMyInterviews() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('interviews')
        .select('*, jobs(title), organizations(name)')
        .eq('candidate_id', uid)
        .order('created_at', ascending: false)
        .limit(40);
    return (rows as List).map((e) => InterviewItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> pickInterviewSlot(int interviewId, int slotIndex) async {
    await _client.rpc('pick_interview_slot', params: {
      'p_interview_id': interviewId,
      'p_slot_index': slotIndex,
    });
  }

  Future<List<Map<String, dynamic>>> fetchMyJobOffers() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('job_offers')
        .select('*, organizations(name)')
        .eq('candidate_id', uid)
        .neq('status', 'pending_approval')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> respondToJobOffer(int offerId, String status, String note) async {
    await _client.from('job_offers').update({
      'status': status,
      'candidate_response_note': note,
    }).eq('id', offerId);
  }

  Future<List<NviteItem>> fetchMyNvites() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('nvites')
        .select('*, jobs(title), organizations(name)')
        .eq('candidate_id', uid)
        .order('sent_at', ascending: false)
        .limit(40);
    return (rows as List).map((e) => NviteItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> declineNvite(int nviteId, String reason) async {
    await _client.from('nvites').update({
      'status': 'declined',
      'decline_reason': reason,
      'responded_at': DateTime.now().toIso8601String(),
    }).eq('id', nviteId);
  }

  Future<List<OrgMemberItem>> fetchPublicRecruiters() async {
    final raw = await _client.rpc('get_discover_recruiters', params: {'p_limit': 30});
    return (raw as List? ?? const [])
        .map((e) => OrgMemberItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> toggleFollowOrg(int orgId, bool currentlyFollowing) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please log in to follow companies');
    if (currentlyFollowing) {
      await _client.from('org_followers').delete().eq('organization_id', orgId).eq('user_id', uid);
    } else {
      await _client.from('org_followers').upsert({'organization_id': orgId, 'user_id': uid});
    }
  }

  Future<Map<String, dynamic>> fetchFollowingFeed({int limit = 30}) async {
    final raw = await _client.rpc('get_following_feed', params: {'p_limit': limit});
    final m = Map<String, dynamic>.from(raw as Map);
    return {
      'followed_orgs': (m['followed_orgs'] as List? ?? const [])
          .map((e) => OrganizationSummary.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'followed_recruiters': (m['followed_recruiters'] as List? ?? const [])
          .map((e) => OrgMemberItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'following_posts': (m['following_posts'] as List? ?? const [])
          .map((e) => FeedPostItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'following_jobs': (m['following_jobs'] as List? ?? const [])
          .map((e) => JobPosting.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'discover_posts': (m['discover_posts'] as List? ?? const [])
          .map((e) => FeedPostItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
    };
  }

  Future<Map<String, dynamic>> fetchRecruiterVCardDetails(String recruiterUserId) async {
    final raw = await _client.rpc('get_recruiter_vcard_details', params: {'p_recruiter_user_id': recruiterUserId});
    final m = Map<String, dynamic>.from(raw as Map);
    return {
      'vcard': m['vcard'] is Map ? OrgMemberItem.fromMap(Map<String, dynamic>.from(m['vcard'] as Map)) : null,
      'is_following_recruiter': m['is_following_recruiter'] == true,
      'is_following_org': m['is_following_org'] == true,
      'jobs': (m['jobs'] as List? ?? const [])
          .map((e) => JobPosting.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'posts': (m['posts'] as List? ?? const [])
          .map((e) => FeedPostItem.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
    };
  }

  Future<void> toggleLikePost(int postId, bool currentlyLiked) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please log in to like posts');
    if (currentlyLiked) {
      await _client.from('feed_post_likes').delete().eq('post_id', postId).eq('user_id', uid);
    } else {
      await _client.from('feed_post_likes').upsert({'post_id': postId, 'user_id': uid});
    }
  }

  Future<List<FeedPostCommentItem>> fetchPostComments(int postId) async {
    final rows = await _client
        .from('feed_post_comments')
        .select('*, profiles(full_name)')
        .eq('post_id', postId)
        .order('created_at', ascending: true);
    return (rows as List)
        .map((e) => FeedPostCommentItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> addPostComment(int postId, String body) async {
    final uid = _uid;
    if (uid == null) throw Exception('Please log in to comment');
    if (body.trim().isEmpty) return;
    await _client.from('feed_post_comments').insert({
      'post_id': postId,
      'user_id': uid,
      'body': body.trim(),
    });
  }

  Future<Set<String>> fetchFollowedRecruiterIds() async {
    final uid = _uid;
    if (uid == null) return {};
    final rows = await _client.from('recruiter_followers').select('recruiter_user_id').eq('candidate_id', uid);
    return (rows as List).map((e) => e['recruiter_user_id'].toString()).toSet();
  }

  Future<void> toggleFollowRecruiter(String recruiterUserId, bool currentlyFollowing) async {
    final uid = _uid;
    if (uid == null) return;
    if (currentlyFollowing) {
      await _client.from('recruiter_followers').delete().eq('recruiter_user_id', recruiterUserId).eq('candidate_id', uid);
    } else {
      await _client.from('recruiter_followers').upsert({'recruiter_user_id': recruiterUserId, 'candidate_id': uid});
    }
  }

  Future<int> connectWithRecruiter({required int orgId, required String recruiterId, int? jobId, required String message}) async {
    final res = await _client.rpc('consume_recruiter_connect', params: {
      'p_org_id': orgId,
      'p_recruiter_id': recruiterId,
      'p_job_id': jobId,
      'p_message': message,
    });
    return (res as num).toInt();
  }

  Future<List<ConversationItem>> fetchConversations() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('conversations')
        .select('*, organizations(name), jobs(title)')
        .or('candidate_id.eq.$uid,recruiter_id.eq.$uid')
        .order('last_message_at', ascending: false)
        .limit(40);
    return (rows as List)
        .map((e) => ConversationItem.fromMap(Map<String, dynamic>.from(e as Map), currentUserId: uid))
        .toList();
  }

  Stream<List<ChatMessageItem>> streamMessages(int conversationId) {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true)
        .map((rows) => rows.map(ChatMessageItem.fromMap).toList());
  }

  Future<void> sendChatMessage(int conversationId, String body) async {
    final uid = _uid;
    if (uid == null || body.trim().isEmpty) return;
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'message_type': 'text',
      'body': body.trim(),
    });
  }

  Future<List<OrganizationSummary>> fetchCompanies() async {
    final rows = await _client
        .from('organizations')
        .select()
        .neq('kyc_status', 'suspended')
        .order('avg_rating', ascending: false)
        .limit(30);
    return (rows as List).map((e) => OrganizationSummary.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<Map<String, dynamic>> fetchCompanyDetails(int orgId) async {
    final raw = await _client.rpc('get_company_public_details', params: {'p_org_id': orgId});
    final data = Map<String, dynamic>.from(raw as Map);
    return {
      'is_following': data['is_following'] == true,
      'followers_count': (data['followers_count'] as num?)?.toInt() ?? 0,
      'reviews': (data['reviews'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      'salaries': (data['salaries'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      'interviews': (data['interviews'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      'jobs': (data['jobs'] as List? ?? const []).map((e) => JobPosting.fromMap(Map<String, dynamic>.from(e as Map))).toList(),
      'posts': (data['posts'] as List? ?? const []).map((e) => FeedPostItem.fromMap(Map<String, dynamic>.from(e as Map))).toList(),
      'referrers': (data['referrers'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    };
  }

  Future<void> submitCompanyReview(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('company_reviews').insert({...payload, 'author_id': uid});
  }

  Future<void> submitCompanySalary(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('company_salaries').insert({...payload, 'author_id': uid});
  }

  Future<void> submitInterviewExperience(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('interview_experiences').insert({...payload, 'author_id': uid});
  }

  Future<void> requestReferral({required int orgId, required String referrerUserId, int? jobId, required String pitch}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _ensureCandidateProfile(uid);
    await _client.from('referral_requests').insert({
      'organization_id': orgId,
      'job_id': jobId,
      'requester_id': uid,
      'referrer_user_id': referrerUserId,
      'pitch_note': pitch,
    });
  }

  Future<List<SkillAssessmentItem>> fetchAssessments() async {
    final rows = await _client.from('skill_assessments').select().eq('is_active', true).order('id');
    return (rows as List).map((e) => SkillAssessmentItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> submitAssessmentAttempt({
    required int assessmentId,
    required num scorePct,
    required num percentile,
    required bool passed,
    required int tabSwitches,
    required List<int?> answers,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _ensureCandidateProfile(uid);
    await _client.from('assessment_attempts').insert({
      'assessment_id': assessmentId,
      'user_id': uid,
      'score_pct': scorePct,
      'percentile': percentile,
      'passed': passed,
      'tab_switch_count': tabSwitches,
      'answers': answers,
    });
  }

  Future<List<OfferVaultItem>> fetchOfferVault() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client.from('offer_vault_items').select().eq('candidate_id', uid).order('created_at', ascending: false);
    return (rows as List).map((e) => OfferVaultItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<void> addOfferVaultItem(Map<String, dynamic> payload) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _ensureCandidateProfile(uid);
    await _client.from('offer_vault_items').insert({...payload, 'candidate_id': uid});
  }

  Future<void> deleteOfferVaultItem(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('offer_vault_items').delete().eq('id', id).eq('candidate_id', uid);
  }

  Future<List<CmsMiniItem>> fetchCmsMinis() async {
    final rows = await _client.from('cms_minis_banners').select().eq('is_published', true).order('sort_order');
    return (rows as List).map((e) => CmsMiniItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<Map<String, dynamic>>> fetchSavedAlerts() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client.from('saved_search_alerts').select().eq('candidate_id', uid).order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> saveSearchAlert({required String name, required String queryText, required Map<String, dynamic> filters, required String frequency}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _ensureCandidateProfile(uid);
    await _client.from('saved_search_alerts').insert({
      'candidate_id': uid,
      'name': name,
      'query_text': queryText,
      'filter_payload': filters,
      'frequency': frequency,
    });
  }

  Future<void> deleteSavedAlert(int id) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('saved_search_alerts').delete().eq('id', id).eq('candidate_id', uid);
  }

  Future<Map<String, dynamic>> checkInQrDrive(String driveCode) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _ensureCandidateProfile(uid);
    final drive = await _client
        .from('qr_walkin_drives')
        .select('*, jobs(title), organizations(name)')
        .eq('drive_code', driveCode.trim().toUpperCase())
        .eq('is_active', true)
        .maybeSingle();
    if (drive == null) throw Exception('No active Walk-In / Campus Drive found for code $driveCode');

    final existing = await _client
        .from('walkin_checkins')
        .select()
        .eq('drive_id', drive['id'])
        .eq('candidate_id', uid)
        .maybeSingle();
    if (existing != null) {
      return {...drive, 'checkin': existing};
    }
    final countRows = await _client.from('walkin_checkins').select('id').eq('drive_id', drive['id']);
    final tokenNo = (countRows as List).length + 101;
    final inserted = await _client
        .from('walkin_checkins')
        .insert({'drive_id': drive['id'], 'candidate_id': uid, 'token_number': tokenNo, 'status': 'checked_in'})
        .select()
        .single();
    return {...drive, 'checkin': inserted};
  }

  Future<void> reportFraud({required String targetType, required String targetId, required String reason, String details = ''}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('fraud_reports').insert({
      'reporter_id': uid,
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      'details': details,
    });
  }

  Future<List<Map<String, dynamic>>> fetchSalaryBenchmarks() async {
    final rows = await _client
        .from('company_salaries')
        .select('id, organization_id, role_title, city, experience_years, fixed_ctc, variable_ctc, total_ctc, currency, created_at, organizations(name, slug)')
        .eq('moderation_status', 'approved')
        .order('created_at', ascending: false)
        .limit(120);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<Map<String, dynamic>?> fetchMyReferralProfile() async {
    final uid = _uid;
    if (uid == null) return null;
    final row = await _client
        .from('referral_profiles')
        .select('*, organizations(name)')
        .eq('user_id', uid)
        .maybeSingle();
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  Future<void> upsertMyReferralProfile({
    required int orgId,
    required String designation,
    required List<String> departments,
    required int maxPerMonth,
    required bool isActive,
  }) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client.from('referral_profiles').upsert({
      'user_id': uid,
      'organization_id': orgId,
      'designation': designation,
      'departments': departments,
      'max_referrals_month': maxPerMonth,
      'is_active': isActive,
    }, onConflict: 'user_id');
  }

  Future<List<Map<String, dynamic>>> fetchMyReferralRequests() async {
    final uid = _uid;
    if (uid == null) return [];
    final rows = await _client
        .from('referral_requests')
        .select('*, organizations(name), jobs(title)')
        .or('requester_id.eq.$uid,referrer_user_id.eq.$uid')
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> respondReferralRequest({required int requestId, required String status}) async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    await _client
        .from('referral_requests')
        .update({'status': status})
        .eq('id', requestId)
        .eq('referrer_user_id', uid);
  }

  Future<void> deleteMyAccount() async {
    final uid = _uid;
    if (uid == null) throw Exception('Sign in required');
    final resp = await _client.functions.invoke('delete-my-account', body: {'confirm': true});
    if (resp.status >= 400) {
      throw Exception((resp.data is Map ? resp.data['error'] : null) ?? 'Account deletion failed');
    }
  }
}
