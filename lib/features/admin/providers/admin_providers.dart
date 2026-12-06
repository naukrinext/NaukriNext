import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/supabase_providers.dart';
import '../data/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository(ref.read(supabaseClientProvider));
});

final adminStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchPlatformStats();
});

final adminOrgsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchOrganizationsForKyc();
});

final adminJobsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchJobsForModeration();
});

final adminCreditLedgerProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchCreditLedger();
});

final adminFraudReportsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchFraudReports();
});

final adminReviewsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchReviewsForModeration();
});

final adminSalariesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchSalariesForModeration();
});

final adminFeedPostsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchFeedPostsForModeration();
});

final adminAuditLogsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchAuditLogs();
});

final adminFeatureFlagsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchFeatureFlags();
});

final adminAnnouncementProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchPlatformAnnouncement();
});

final adminUsersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(authControllerProvider.select((a) => a.profile?.id));
  return ref.read(adminRepositoryProvider).fetchUsers();
});

final adminSkillsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchSkills();
});

final adminLocationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchLocations();
});

final adminIndustriesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchIndustries();
});

final adminDepartmentsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchDepartments();
});

final adminRolesMasterProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchRolesMaster();
});

final adminInstitutesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchInstitutes();
});

final adminAssessmentsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchAssessments();
});

final adminCmsMinisProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchCmsMinis();
});

final adminPlansProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchPlans();
});

final adminPromoCodesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchPromoCodes();
});

final adminLivePulseProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchLiveOperationalPulse();
});

final adminCandidatesDeepProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchCandidatesDeep();
});

final adminWalkinDrivesProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.read(adminRepositoryProvider).fetchWalkinDrivesAdmin();
});

final adminSystemSettingProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, key) async {
  return ref.read(adminRepositoryProvider).fetchSystemSetting(key);
});
