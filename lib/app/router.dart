import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../core/providers/supabase_providers.dart';
import '../features/admin/pages/admin_pages.dart';
import '../features/admin/widgets/admin_dashboard_shell.dart';
import '../features/auth/pages/auth_portal_page.dart';
import '../features/auth/pages/recruiter_onboarding_page.dart';
import '../features/auth/pages/seeker_onboarding_wizard.dart';
import '../features/recruiter/pages/post_job_page.dart';
import '../features/recruiter/pages/recruiter_ats_page.dart';
import '../features/recruiter/pages/recruiter_dashboard_page.dart';
import '../features/recruiter/pages/recruiter_inbox_offers_page.dart';
import '../features/recruiter/pages/recruiter_ops_pages.dart';
import '../features/recruiter/pages/resdex_search_page.dart';
import '../features/recruiter/widgets/recruiter_dashboard_shell.dart';
import '../features/seeker/pages/job_detail_page.dart';
import '../features/seeker/pages/job_search_page.dart';
import '../features/seeker/pages/seeker_applications_and_inbox_pages.dart';
import '../features/seeker/pages/seeker_ecosystem_pages.dart';
import '../features/seeker/pages/seeker_home_page.dart';
import '../features/seeker/pages/seeker_profile_page.dart';
import '../shared/models/job_models.dart';
import '../shared/widgets/naukri_widgets.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

String? resolvePortalRedirect({
  required AuthSessionState auth,
  required String matchedLocation,
}) {
  final loc = matchedLocation;

  if (auth.isLoading) {
    return loc == '/' ? null : '/';
  }

  if (!auth.isSignedIn) {
    if (loc == '/' || loc == '/login-callback') return '/seeker';
    if (loc.startsWith('/recruiter') ||
        loc.startsWith('/admin') ||
        loc.startsWith('/auth/seeker-onboarding') ||
        loc.startsWith('/auth/recruiter-onboarding') ||
        loc == '/seeker/profile' ||
        loc == '/seeker/privacy' ||
        loc == '/seeker/applications' ||
        loc == '/seeker/inbox') {
      return '/auth';
    }
    return null;
  }

  final prof = auth.profile!;
  if (prof.accountStatus != 'active') {
    if (loc != '/auth') return '/auth?blocked=suspended';
    return null;
  }

  final isAdmin = prof.isAdmin || prof.activeRole == 'admin';
  final isRecruiter =
      !isAdmin && (prof.activeRole == 'recruiter' || prof.isRecruiter);

  // Strictly separate Admin, Recruiter, and Seeker workspaces
  if (isAdmin) {
    if (!loc.startsWith('/admin')) return '/admin';
    return null;
  }

  if (isRecruiter) {
    if (auth.activeOrg == null) {
      if (loc != '/auth/recruiter-onboarding') {
        return '/auth/recruiter-onboarding';
      }
      return null;
    }
    if (!loc.startsWith('/recruiter')) return '/recruiter';
    return null;
  }

  // Seeker / User role
  if (loc == '/' || loc == '/auth' || loc == '/login-callback') {
    return '/seeker';
  }
  if (loc.startsWith('/recruiter') ||
      loc.startsWith('/admin') ||
      loc == '/auth/recruiter-onboarding') {
    return '/seeker';
  }

  return null;
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthSessionState>(authControllerProvider, (prev, next) {
    final changed =
        prev == null ||
        prev.isLoading != next.isLoading ||
        prev.profile?.id != next.profile?.id ||
        prev.profile?.activeRole != next.profile?.activeRole ||
        prev.activeOrg?.id != next.activeOrg?.id ||
        (prev.profile?.roles.join(',') ?? '') !=
            (next.profile?.roles.join(',') ?? '');
    if (changed) {
      refreshNotifier.trigger();
    }
  });
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) => resolvePortalRedirect(
      auth: ref.read(authControllerProvider),
      matchedLocation: state.matchedLocation,
    ),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const _SessionBootScreen(),
      ),
      GoRoute(path: '/login-callback', redirect: (context, state) => '/'),
      GoRoute(
        path: '/auth',
        builder: (context, state) {
          final mode = state.uri.queryParameters['mode'] == 'register'
              ? 'register'
              : 'login';
          return AuthPortalPage(
            initialMode: mode,
            blockedNotice: state.uri.queryParameters['blocked'],
          );
        },
      ),
      GoRoute(
        path: '/auth/seeker-onboarding',
        builder: (context, state) => const SeekerOnboardingWizard(),
      ),
      GoRoute(
        path: '/auth/recruiter-onboarding',
        builder: (context, state) => const RecruiterOnboardingPage(),
      ),
      GoRoute(
        path: '/seeker/jobs/:id',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
          final initialJob = state.extra is JobPosting
              ? state.extra as JobPosting
              : null;
          return AdaptivePortalShell(
            portalName: 'JOB SEEKER & CAMPUS',
            currentRoute: state.uri.toString(),
            showHeaderSearch: true,
            destinations: _seekerDestinations,
            child: JobDetailPage(jobId: id, initialJob: initialJob),
          );
        },
      ),

      // 1. JOB SEEKER & CAMPUS PORTAL SHELL (Persistent tabs via IndexedStack)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdaptivePortalShell(
            portalName: 'JOB SEEKER & CAMPUS',
            currentRoute: state.uri.toString(),
            showHeaderSearch: state.matchedLocation != '/seeker/search',
            destinations: _seekerDestinations,
            child: navigationShell,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker',
                builder: (_, _) => const SeekerHomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/search',
                builder: (_, state) {
                  final q = state.uri.queryParameters;
                  return JobSearchPage(
                    initialQuery: q['q'] ?? '',
                    initialCity: q['city'] ?? '',
                    initialExpYears: int.tryParse(q['exp'] ?? ''),
                    initialMode: q['mode'],
                    initialJobType: q['type'],
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/applications',
                builder: (_, state) => SeekerApplicationsPage(
                  initialTabIndex:
                      int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/inbox',
                builder: (_, _) => const SeekerInboxPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/profile',
                builder: (_, _) => const SeekerProfilePage(),
              ),
              GoRoute(
                path: '/seeker/privacy',
                builder: (_, _) =>
                    const SeekerProfilePage(initialFocusSection: 'privacy'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/companies',
                builder: (_, state) => CompaniesDirectoryPage(
                  initialOrgId: int.tryParse(
                    state.uri.queryParameters['orgId'] ?? '',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/assessments',
                builder: (_, _) => const SkillAssessmentsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/campus',
                builder: (_, _) => const CampusPathfinderPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/seeker/offer-vault',
                builder: (_, _) => const OfferVaultPage(),
              ),
            ],
          ),
        ],
      ),

      // 2. DEDICATED PURE-WHITE RECRUITER RMS STUDIO SHELL (Persistent tabs via IndexedStack)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return RecruiterDashboardShell(
            currentRoute: state.uri.toString(),
            child: navigationShell,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter',
                builder: (_, _) => const RecruiterDashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/post-job',
                builder: (_, state) => PostJobPage(
                  editJobId: int.tryParse(
                    state.uri.queryParameters['jobId'] ?? '',
                  ),
                  cloneJobId: int.tryParse(
                    state.uri.queryParameters['cloneId'] ?? '',
                  ),
                  initialJob: state.extra is JobPosting
                      ? state.extra as JobPosting
                      : null,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/resdex',
                builder: (_, _) => const ResdexSearchPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/ats',
                builder: (_, state) => RecruiterAtsPage(
                  initialJobId: int.tryParse(
                    state.uri.queryParameters['jobId'] ?? '',
                  ),
                ),
              ),
              GoRoute(
                path: '/recruiter/ats/:jobId',
                redirect: (_, state) =>
                    '/recruiter/ats?jobId=${state.pathParameters['jobId']}',
              ),
              GoRoute(
                path: '/recruiter/interviews',
                redirect: (_, _) => '/recruiter/ats',
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/inbox',
                builder: (_, state) => RecruiterInboxOffersPage(
                  initialTabIndex:
                      int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/pools',
                builder: (_, _) => const TalentPoolsVendorsQrPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/recruiter/billing',
                builder: (_, _) => const RecruiterBillingAnalyticsPage(),
              ),
            ],
          ),
        ],
      ),

      // 3. DEDICATED PRIVATE ADMIN SIDE-NAV DASHBOARD SHELL (Allocated Admin Login Only)
      GoRoute(path: '/admin/kyc-jobs', redirect: (_, _) => '/admin/orgs'),
      GoRoute(
        path: '/admin/fraud-audit',
        redirect: (_, _) => '/admin/moderation',
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AdminDashboardShell(
            currentRoute: state.uri.toString(),
            child: navigationShell,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin',
                builder: (_, _) => const AdminCommandCenterPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/orgs',
                builder: (_, _) => const AdminOrgsKycPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/jobs',
                builder: (_, _) => const AdminJobsModerationPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/users',
                builder: (_, _) => const AdminUsersGovernancePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/taxonomy',
                builder: (_, _) => const AdminTaxonomyCmsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/billing',
                builder: (_, _) => const AdminBillingLedgerPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/moderation',
                builder: (_, _) => const AdminModerationInboxPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/comms',
                builder: (_, _) => const AdminCommsEnginePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/cms',
                builder: (_, _) => const AdminAssessmentsCmsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/rbac',
                builder: (_, _) => const AdminRbacSecurityPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/settings',
                builder: (_, _) => const AdminSettingsAuditPage(),
              ),
            ],
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: NaukriEmptyState(
            icon: LucideIcons.compass,
            title: 'Page Not Found',
            subtitle: 'That link moved or is unavailable (${state.uri.path}).',
            action: FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Go to Home'),
            ),
          ),
        ),
      ),
    ),
  );
});

const _seekerDestinations = [
  AdaptiveNavDestination(
    label: 'Home',
    icon: LucideIcons.briefcase,
    route: '/seeker',
  ),
  AdaptiveNavDestination(
    label: 'Jobs',
    icon: LucideIcons.search,
    route: '/seeker/search',
  ),
  AdaptiveNavDestination(
    label: 'Applies',
    icon: LucideIcons.fileText,
    route: '/seeker/applications',
  ),
  AdaptiveNavDestination(
    label: 'Inbox',
    icon: LucideIcons.mailCheck,
    route: '/seeker/inbox',
  ),
  AdaptiveNavDestination(
    label: 'Profile',
    icon: LucideIcons.user,
    route: '/seeker/profile',
  ),
  AdaptiveNavDestination(
    label: 'Saved',
    icon: LucideIcons.bookmark,
    route: '/seeker/applications?tab=1',
  ),
  AdaptiveNavDestination(
    label: 'Companies',
    icon: LucideIcons.building2,
    route: '/seeker/companies',
  ),
  AdaptiveNavDestination(
    label: 'Badges',
    icon: LucideIcons.sparkles,
    route: '/seeker/assessments',
  ),
  AdaptiveNavDestination(
    label: 'Campus',
    icon: LucideIcons.graduationCap,
    route: '/seeker/campus',
  ),
  AdaptiveNavDestination(
    label: 'Offers',
    icon: LucideIcons.calculator,
    route: '/seeker/offer-vault',
  ),
];

class _SessionBootScreen extends StatelessWidget {
  const _SessionBootScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NaukriBrandLogo(),
            SizedBox(height: 18),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            SizedBox(height: 12),
            Text(
              'Detecting your account & workspace...',
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
