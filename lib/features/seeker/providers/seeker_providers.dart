import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/cache/local_cache.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/models/user_models.dart';
import '../data/seeker_repository.dart';

final seekerRepositoryProvider = Provider<SeekerRepository>((ref) {
  return SeekerRepository(ref.read(supabaseClientProvider));
});

class SeekerProfileBundleNotifier extends AsyncNotifier<SeekerProfileBundle?> {
  bool _hydratedFromDisk = false;
  String? _lastUid;

  @override
  Future<SeekerProfileBundle?> build() async {
    final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
    if (uid == null || uid.isEmpty) {
      _lastUid = null;
      _hydratedFromDisk = false;
      return null;
    }
    if (_lastUid != uid) {
      _lastUid = uid;
      _hydratedFromDisk = false;
    }
    final repo = ref.read(seekerRepositoryProvider);
    if (!_hydratedFromDisk) {
      _hydratedFromDisk = true;
      final cachedRaw = LocalAppCache.getSeekerBundle(uid);
      if (cachedRaw != null) {
        Future.microtask(() async {
          try {
            final fresh = await repo.fetchMyFullProfile();
            if (ref.mounted && fresh != null) {
              state = AsyncData(fresh);
            }
          } catch (_) {}
        });
        return SeekerRepository.parseProfileBundle(uid, cachedRaw);
      }
    }
    return repo.fetchMyFullProfile();
  }
}

final seekerProfileBundleProvider =
    AsyncNotifierProvider<SeekerProfileBundleNotifier, SeekerProfileBundle?>(SeekerProfileBundleNotifier.new);

class SeekerDashboardJobsNotifier extends AsyncNotifier<List<JobPosting>> {
  bool _hydratedFromDisk = false;
  String? _lastUid;

  @override
  Future<List<JobPosting>> build() async {
    final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
    if (_lastUid != uid) {
      _lastUid = uid;
      _hydratedFromDisk = false;
    }
    final repo = ref.read(seekerRepositoryProvider);
    if (!_hydratedFromDisk) {
      _hydratedFromDisk = true;
      final cached = LocalAppCache.getDashboardJobs();
      if (cached != null && cached.isNotEmpty) {
        Future.microtask(() async {
          try {
            final fresh = await repo.searchJobs(limit: 25);
            if (ref.mounted) {
              state = AsyncData(fresh);
            }
          } catch (_) {}
        });
        return cached.map(JobPosting.fromMap).toList();
      }
    }
    return repo.searchJobs(limit: 25);
  }
}

final seekerDashboardJobsProvider =
    AsyncNotifierProvider<SeekerDashboardJobsNotifier, List<JobPosting>>(SeekerDashboardJobsNotifier.new);

final seekerSavedJobsProvider = FutureProvider<List<JobPosting>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchSavedJobs();
});

final seekerApplicationsProvider = FutureProvider<List<JobApplicationItem>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchMyApplications();
});

final seekerNvitesProvider = FutureProvider<List<NviteItem>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchMyNvites();
});

final seekerInterviewsProvider = FutureProvider<List<InterviewItem>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchMyInterviews();
});

final seekerConversationsProvider = FutureProvider<List<ConversationItem>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchConversations();
});

final seekerCompaniesProvider = FutureProvider<List<OrganizationSummary>>((ref) async {
  return ref.read(seekerRepositoryProvider).fetchCompanies();
});

final seekerAssessmentsProvider = FutureProvider<List<SkillAssessmentItem>>((ref) async {
  return ref.read(seekerRepositoryProvider).fetchAssessments();
});

final seekerOffersProvider = FutureProvider<List<OfferVaultItem>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchOfferVault();
});

final cmsMinisProvider = FutureProvider<List<CmsMiniItem>>((ref) async {
  return ref.read(seekerRepositoryProvider).fetchCmsMinis();
});

final seekerJobOffersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchMyJobOffers();
});

final seekerPublicRecruitersProvider = FutureProvider<List<OrgMemberItem>>((ref) async {
  return ref.read(seekerRepositoryProvider).fetchPublicRecruiters();
});

final seekerFollowedRecruitersProvider = FutureProvider<Set<String>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return {};
  return ref.read(seekerRepositoryProvider).fetchFollowedRecruiterIds();
});

final seekerCompanyDetailsProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, orgId) async {
  return ref.read(seekerRepositoryProvider).fetchCompanyDetails(orgId);
});

class JobSearchCacheNotifier extends Notifier<List<JobPosting>> {
  @override
  List<JobPosting> build() {
    ref.watch(authControllerProvider.select((a) => a.profile?.id));
    return const [];
  }

  void setResults(List<JobPosting> jobs) {
    state = jobs;
  }
}

final jobSearchCacheProvider = NotifierProvider<JobSearchCacheNotifier, List<JobPosting>>(JobSearchCacheNotifier.new);

final seekerFollowingFeedProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(authControllerProvider.select((a) => a.profile?.id));
  return ref.read(seekerRepositoryProvider).fetchFollowingFeed();
});

final recruiterVCardDetailsProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, uid) async {
  return ref.read(seekerRepositoryProvider).fetchRecruiterVCardDetails(uid);
});

final seekerSavedAlertsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchSavedAlerts();
});

final seekerSalaryBenchmarksProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(seekerRepositoryProvider).fetchSalaryBenchmarks();
});

final seekerMyReferralProfileProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return null;
  return ref.read(seekerRepositoryProvider).fetchMyReferralProfile();
});

final seekerMyReferralRequestsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
  if (uid == null || uid.isEmpty) return [];
  return ref.read(seekerRepositoryProvider).fetchMyReferralRequests();
});
