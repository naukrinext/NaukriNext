import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/admin_providers.dart';

class AdminNavItem {
  const AdminNavItem({
    required this.group,
    required this.label,
    required this.mobileLabel,
    required this.route,
    required this.icon,
    this.badgeKey,
  });

  final String group;
  final String label;
  final String mobileLabel;
  final String route;
  final IconData icon;
  final String? badgeKey;
}

const kAdminNavItems = <AdminNavItem>[
  AdminNavItem(
    group: '1. EXECUTIVE',
    label: 'Command & Telemetry',
    mobileLabel: 'Home',
    route: '/admin',
    icon: LucideIcons.layoutDashboard,
  ),
  AdminNavItem(
    group: '2. MARKETPLACE OPS',
    label: 'Employers & KYC',
    mobileLabel: 'Orgs',
    route: '/admin/orgs',
    icon: LucideIcons.building2,
    badgeKey: 'pending_kyc',
  ),
  AdminNavItem(
    group: '2. MARKETPLACE OPS',
    label: 'Jobs & Lifecycle',
    mobileLabel: 'Jobs',
    route: '/admin/jobs',
    icon: LucideIcons.briefcase,
    badgeKey: 'flagged_jobs',
  ),
  AdminNavItem(
    group: '2. MARKETPLACE OPS',
    label: 'Seekers & BGV',
    mobileLabel: 'Seekers',
    route: '/admin/users',
    icon: LucideIcons.users,
  ),
  AdminNavItem(
    group: '3. SEARCH & REVENUE',
    label: 'Taxonomy & AI Search',
    mobileLabel: 'Taxonomy',
    route: '/admin/taxonomy',
    icon: LucideIcons.layers,
  ),
  AdminNavItem(
    group: '3. SEARCH & REVENUE',
    label: 'Billing, Sales & Tax',
    mobileLabel: 'Billing',
    route: '/admin/billing',
    icon: LucideIcons.wallet,
  ),
  AdminNavItem(
    group: '4. TRUST, COMMS & CMS',
    label: 'Trust, Fraud & DPDP',
    mobileLabel: 'Trust',
    route: '/admin/moderation',
    icon: LucideIcons.shieldAlert,
    badgeKey: 'open_fraud_reports',
  ),
  AdminNavItem(
    group: '4. TRUST, COMMS & CMS',
    label: 'Comms & DLT Engine',
    mobileLabel: 'Comms',
    route: '/admin/comms',
    icon: LucideIcons.send,
  ),
  AdminNavItem(
    group: '4. TRUST, COMMS & CMS',
    label: 'CMS, Ads & SEO',
    mobileLabel: 'CMS',
    route: '/admin/cms',
    icon: LucideIcons.sparkles,
  ),
  AdminNavItem(
    group: '5. SECURITY & DEV',
    label: 'RBAC & Maker-Checker',
    mobileLabel: 'RBAC',
    route: '/admin/rbac',
    icon: LucideIcons.lock,
  ),
  AdminNavItem(
    group: '5. SECURITY & DEV',
    label: 'Developer & Platform',
    mobileLabel: 'Settings',
    route: '/admin/settings',
    icon: LucideIcons.settings,
  ),
];

/// Dedicated Side-Nav Dashboard Shell matching the pure-white Naukri crisp UI system,
/// exclusively rendered for authenticated Admin staff.
class AdminDashboardShell extends ConsumerWidget {
  const AdminDashboardShell({
    super.key,
    required this.currentRoute,
    required this.child,
  });

  final String currentRoute;
  final Widget child;

  int get _selectedIndex {
    final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
    int best = 0;
    int bestLen = -1;
    for (int i = 0; i < kAdminNavItems.length; i++) {
      final r = kAdminNavItems[i].route;
      if (path == r || path.startsWith('$r/')) {
        if (r.length > bestLen) {
          bestLen = r.length;
          best = i;
        }
      }
    }
    return best;
  }

  void _refreshAll(WidgetRef ref) {
    ref.invalidate(adminStatsProvider);
    ref.invalidate(adminOrgsProvider);
    ref.invalidate(adminJobsProvider);
    ref.invalidate(adminUsersProvider);
    ref.invalidate(adminFraudReportsProvider);
    ref.invalidate(adminAuditLogsProvider);
    ref.invalidate(adminFeatureFlagsProvider);
    ref.invalidate(adminSkillsProvider);
    ref.invalidate(adminLocationsProvider);
    ref.invalidate(adminIndustriesProvider);
    ref.invalidate(adminDepartmentsProvider);
    ref.invalidate(adminRolesMasterProvider);
    ref.invalidate(adminInstitutesProvider);
    ref.invalidate(adminCmsMinisProvider);
    ref.invalidate(adminPlansProvider);
    ref.invalidate(adminPromoCodesProvider);
    ref.invalidate(adminCreditLedgerProvider);
    ref.invalidate(adminAssessmentsProvider);
    ref.invalidate(adminReviewsProvider);
    ref.invalidate(adminSalariesProvider);
    ref.invalidate(adminFeedPostsProvider);
    ref.invalidate(adminLivePulseProvider);
    ref.invalidate(adminCandidatesDeepProvider);
    ref.invalidate(adminWalkinDrivesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = Breakpoints.of(context);
    final auth = ref.watch(authControllerProvider);
    final stats = ref.watch(adminStatsProvider).value ?? const <String, dynamic>{};
    final activeIdx = _selectedIndex;
    final activeItem = kAdminNavItems[activeIdx];
    final isMobile = tier == ScreenTier.mobile;
    final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
    final isMobileAdminHome = isMobile && path == '/admin';
    final sideWidth = tier == ScreenTier.desktop ? 268.0 : 236.0;

    final mobileNavItems = [
      kAdminNavItems[0],
      kAdminNavItems[1],
      kAdminNavItems[2],
      kAdminNavItems[5],
      kAdminNavItems[6],
    ];
    final matchedMobileIdx = mobileNavItems.indexWhere((item) => item.route == activeItem.route);
    final mobileSelectedIdx = matchedMobileIdx >= 0 ? matchedMobileIdx : 0;

    return Scaffold(
      backgroundColor: NaukriColors.canvas,
      drawer: isMobile
          ? Drawer(
              backgroundColor: NaukriColors.card,
              surfaceTintColor: Colors.transparent,
              child: SafeArea(
                child: _AdminSidebarBody(
                  currentRoute: currentRoute,
                  stats: stats,
                  auth: auth,
                  closeDrawerOnTap: true,
                ),
              ),
            )
          : null,
      body: Row(
        children: [
          if (!isMobile)
            Container(
              width: sideWidth,
              decoration: const BoxDecoration(
                color: NaukriColors.card,
                border: Border(right: BorderSide(color: NaukriColors.hairline)),
              ),
              child: SafeArea(
                child: _AdminSidebarBody(
                  currentRoute: currentRoute,
                  stats: stats,
                  auth: auth,
                  closeDrawerOnTap: false,
                ),
              ),
            ),
          Expanded(
            child: Column(
              children: [
                if (!isMobileAdminHome)
                  _AdminTopHeader(
                    title: activeItem.label,
                    group: activeItem.group,
                    showMenuButton: isMobile,
                    auth: auth,
                    onRefresh: () => _refreshAll(ref),
                  ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isMobile
          ? NavigationBar(
              selectedIndex: mobileSelectedIdx,
              height: 64,
              backgroundColor: NaukriColors.card,
              indicatorColor: NaukriColors.primaryBlueTint,
              onDestinationSelected: (i) => context.go(mobileNavItems[i].route),
              destinations: mobileNavItems.map((item) {
                final badge = item.badgeKey == null ? 0 : ((stats[item.badgeKey] as num?)?.toInt() ?? 0);
                return NavigationDestination(
                  icon: Badge(
                    isLabelVisible: badge > 0,
                    backgroundColor: NaukriColors.coralAccent,
                    label: Text('$badge'),
                    child: Icon(item.icon, size: 19),
                  ),
                  label: item.mobileLabel,
                );
              }).toList(),
            )
          : null,
    );
  }
}

class _AdminTopHeader extends ConsumerStatefulWidget {
  const _AdminTopHeader({
    required this.title,
    required this.group,
    required this.showMenuButton,
    required this.auth,
    required this.onRefresh,
  });

  final String title;
  final String group;
  final bool showMenuButton;
  final AuthSessionState auth;
  final VoidCallback onRefresh;

  @override
  ConsumerState<_AdminTopHeader> createState() => _AdminTopHeaderState();
}

class _AdminTopHeaderState extends ConsumerState<_AdminTopHeader> {
  double _refreshTurns = 0;

  @override
  Widget build(BuildContext context) {
    final prof = widget.auth.profile;
    final name = prof?.fullName.trim().isNotEmpty == true ? prof!.fullName : 'Administrator';
    final initials = name.split(' ').where((e) => e.isNotEmpty).take(2).map((e) => e[0].toUpperCase()).join();
    final title = widget.title;
    final group = widget.group;
    final showMenuButton = widget.showMenuButton;
    final onRefresh = widget.onRefresh;

    return Material(
      color: NaukriColors.card,
      child: SafeArea(
        bottom: false,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: NaukriColors.card,
              border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
            children: [
              if (showMenuButton)
                Builder(
                  builder: (ctx) => IconButton(
                    tooltip: 'Open Admin Navigation',
                    icon: const Icon(LucideIcons.menu, size: 22, color: NaukriColors.navyInk),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: NaukriColors.mutedText,
                      ),
                    ),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: NaukriColors.navyInk,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh Live Metrics',
                onPressed: () {
                  setState(() => _refreshTurns += 1.0);
                  onRefresh();
                },
                icon: AnimatedRotation(
                  turns: _refreshTurns,
                  duration: NaukriMotion.durationOf(context, NaukriMotion.counter),
                  curve: NaukriMotion.curve,
                  child: const Icon(LucideIcons.refreshCw, size: 18, color: NaukriColors.slateText),
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                tooltip: 'Administrator Menu',
                offset: const Offset(0, 48),
                onSelected: (val) async {
                  if (val == 'sign_out') {
                    final ok = await showNaukriConfirmDialog(
                      context,
                      title: 'Sign Out of Admin Suite?',
                      message: 'You are about to lock and sign out of the allocated Admin Command Center.',
                      confirmLabel: 'Sign Out',
                      destructive: true,
                      icon: LucideIcons.logOut,
                    );
                    if (!ok) return;
                    await ref.read(authControllerProvider.notifier).signOut();
                    if (context.mounted) context.go('/auth');
                  } else if (val.startsWith('/admin')) {
                    context.go(val);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: '/admin',
                    child: ListTile(leading: Icon(LucideIcons.layoutDashboard, size: 18), title: Text('Command Overview'), dense: true),
                  ),
                  PopupMenuItem(
                    value: '/admin/settings',
                    child: ListTile(leading: Icon(LucideIcons.settings, size: 18), title: Text('Settings & Audit Trail'), dense: true),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'sign_out',
                    child: ListTile(
                      leading: Icon(LucideIcons.logOut, size: 18, color: NaukriColors.rose),
                      title: Text('Sign Out', style: TextStyle(color: NaukriColors.rose)),
                      dense: true,
                    ),
                  ),
                ],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: NaukriColors.primaryBlueTint,
                      child: Text(
                        initials.isEmpty ? 'A' : initials,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                      ),
                    ),
                    if (Breakpoints.isDesktop(context)) ...[
                      const SizedBox(width: 9),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
                          const Text('ALLOCATED ADMIN', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                        ],
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: NaukriColors.mutedText),
                    ],
                  ],
                ),
              ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}

class _AdminSidebarBody extends ConsumerWidget {
  const _AdminSidebarBody({
    required this.currentRoute,
    required this.stats,
    required this.auth,
    required this.closeDrawerOnTap,
  });

  final String currentRoute;
  final Map<String, dynamic> stats;
  final AuthSessionState auth;
  final bool closeDrawerOnTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
    final groups = <String, List<AdminNavItem>>{};
    for (final item in kAdminNavItems) {
      groups.putIfAbsent(item.group, () => []).add(item);
    }
    final prof = auth.profile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: NaukriBrandLogo(portalLabel: 'ADMIN SUITE', compact: true),
        ),
        const Divider(color: NaukriColors.hairline, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            children: groups.entries.map((entry) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 14, 10, 6),
                    child: Text(
                      entry.key,
                      style: const TextStyle(
                        color: NaukriColors.mutedText,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  ...entry.value.map((item) {
                    final active = path == item.route || (item.route != '/admin' && path.startsWith('${item.route}/'));
                    final badgeCount = item.badgeKey == null ? 0 : ((stats[item.badgeKey] as num?)?.toInt() ?? 0);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: AnimatedContainer(
                        duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                        curve: NaukriMotion.curve,
                        decoration: BoxDecoration(
                          color: active ? NaukriColors.primaryBlueTint : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: active ? NaukriColors.primaryBlue.withValues(alpha: 0.25) : Colors.transparent,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          hoverColor: active ? Colors.transparent : NaukriColors.surfaceSoft,
                          onTap: () {
                            if (closeDrawerOnTap) Navigator.pop(context);
                            context.go(item.route);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                Icon(
                                  item.icon,
                                  size: 17,
                                  color: active ? NaukriColors.primaryBlue : NaukriColors.slateText,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                      color: active ? NaukriColors.primaryBlue : NaukriColors.navyInk,
                                    ),
                                  ),
                                ),
                                if (badgeCount > 0)
                                  NaukriCountBadge(
                                    count: badgeCount,
                                    backgroundColor: active ? NaukriColors.primaryBlue : NaukriColors.coralAccent,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              );
            }).toList(),
          ),
        ),
        const Divider(color: NaukriColors.hairline, height: 1),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 15,
                backgroundColor: NaukriColors.emeraldTint,
                child: Icon(LucideIcons.shieldCheck, size: 16, color: NaukriColors.emerald),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prof?.email ?? 'Admin Session',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: NaukriColors.navyInk, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      prof?.roles.join(', ') ?? 'admin',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: NaukriColors.mutedText, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign Out',
                icon: const Icon(LucideIcons.logOut, size: 17, color: NaukriColors.rose),
                onPressed: () async {
                  final ok = await showNaukriConfirmDialog(
                    context,
                    title: 'Sign Out of Admin Suite?',
                    message: 'You are about to lock and sign out of the allocated Admin Command Center.',
                    confirmLabel: 'Sign Out',
                    destructive: true,
                    icon: LucideIcons.logOut,
                  );
                  if (!ok) return;
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go('/auth');
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
