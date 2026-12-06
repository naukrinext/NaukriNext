import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../data/recruiter_repository.dart';

final recruiterRepositoryProvider = Provider<RecruiterRepository>((ref) {
  return RecruiterRepository(ref.read(supabaseClientProvider));
});

final recruiterCreditsProvider = FutureProvider<CreditBalanceMap>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return const CreditBalanceMap();
  return ref.read(recruiterRepositoryProvider).fetchCreditBalances(orgId);
});

final recruiterOrgJobsProvider = FutureProvider<List<JobPosting>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgJobs(orgId);
});

final recruiterInterviewsProvider = FutureProvider<List<InterviewItem>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgInterviews(orgId);
});

final recruiterTalentPoolsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchTalentPools(orgId);
});

final recruiterQrDrivesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchQrDrives(orgId);
});

final recruiterVendorLinksProvider = FutureProvider.family<List<Map<String, dynamic>>, int>((ref, orgId) async {
  return ref.read(recruiterRepositoryProvider).fetchVendorLinks(orgId);
});

final recruiterFunnelCountsProvider = FutureProvider.family<Map<String, int>, int>((ref, orgId) async {
  return ref.read(recruiterRepositoryProvider).fetchFunnelCounts(orgId);
});

final recruiterPlansProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(recruiterRepositoryProvider).fetchRecruiterPlans();
});

final recruiterCreditLedgerProvider = FutureProvider.family<List<Map<String, dynamic>>, int>((ref, orgId) async {
  return ref.read(recruiterRepositoryProvider).fetchCreditLedger(orgId);
});

final recruiterOrgReviewsProvider = FutureProvider.family<List<Map<String, dynamic>>, int>((ref, orgId) async {
  return ref.read(recruiterRepositoryProvider).fetchOrgReviews(orgId);
});

final recruiterOrgFeedProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) {
    return const {'org_followers_count': 0, 'my_followers_count': 0, 'posts': <FeedPostItem>[]};
  }
  return ref.read(recruiterRepositoryProvider).fetchOrgFeedAndFollowers(orgId);
});

final recruiterJobApplicationsProvider = FutureProvider.family<List<JobApplicationItem>, int>((ref, jobId) async {
  return ref.read(recruiterRepositoryProvider).fetchJobApplications(jobId);
});

class ResdexCacheNotifier extends Notifier<List<ResdexCandidateItem>> {
  @override
  List<ResdexCandidateItem> build() {
    ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
    return const [];
  }

  void setResults(List<ResdexCandidateItem> results) {
    state = results;
  }
}

final resdexCacheProvider = NotifierProvider<ResdexCacheNotifier, List<ResdexCandidateItem>>(ResdexCacheNotifier.new);

final recruiterSavedResdexSearchesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchSavedResdexSearches(orgId);
});

final recruiterScorecardsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgScorecards(orgId);
});

final recruiterConversationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgConversations(orgId);
});

final recruiterTeamMembersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgTeamMembers(orgId);
});

final recruiterOffersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final orgId = ref.watch(authControllerProvider.select((a) => a.activeOrg?.id));
  if (orgId == null) return [];
  return ref.read(recruiterRepositoryProvider).fetchOrgReleasedOffers(orgId);
});
