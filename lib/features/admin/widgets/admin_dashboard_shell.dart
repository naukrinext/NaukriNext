import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../providers/admin_providers.dart';

class AdminNavItem {
  const AdminNavItem({
    required this.group,
    required this.label,
    required this.route,
    required this.icon,
    this.badgeKey,
  });

  final String group;
  final String label;
  final String route;
  final IconData icon;
  final String? badgeKey;
}

const kAdminNavItems = <AdminNavItem>[
  AdminNavItem(
    group: 'OVERVIEW',
    label: 'Command Overview',
    route: '/admin',
    icon: LucideIcons.layoutDashboard,
  ),
  AdminNavItem(
    group: 'OPERATIONS',
    label: 'Orgs & KYC Queue',
    route: '/admin/orgs',
    icon: LucideIcons.building2,
    badgeKey: 'pending_kyc',
  ),
  AdminNavItem(
    group: 'OPERATIONS',
    label: 'Jobs & Scam Shield',
    route: '/admin/jobs',
    icon: LucideIcons.briefcase,
    badgeKey: 'flagged_jobs',
  ),
  AdminNavItem(
    group: 'OPERATIONS',
    label: 'Users & RBAC',
    route: '/admin/users',
    icon: LucideIcons.users,
  ),
  AdminNavItem(
    group: 'CATALOG & BILLING',
    label: 'Billing, Plans & Ledger',
    route: '/admin/billing',
    icon: LucideIcons.wallet,
  ),
  AdminNavItem(
    group: 'CATALOG & BILLING',
    label: 'Taxonomy Master',
    route: '/admin/taxonomy',
    icon: LucideIcons.layers,
  ),
  AdminNavItem(
    group: 'CATALOG & BILLING',
    label: 'Assessments & CMS',
    route: '/admin/cms',
    icon: LucideIcons.sparkles,
  ),
  AdminNavItem(
    group: 'TRUST & GOVERNANCE',
    label: 'UGC, Feed & Fraud',
    route: '/admin/moderation',
    icon: LucideIcons.shieldAlert,
    badgeKey: 'open_fraud_reports',
  ),
  AdminNavItem(
    group: 'TRUST & GOVERNANCE',
    label: 'Settings & Audit Trail',
    route: '/admin/settings',
    icon: LucideIcons.settings,
  ),
];

/// Dedicated Side-Nav Dashboard Shell exclusively rendered for authenticated Admin users.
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
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = Breakpoints.of(context);
    final auth = ref.watch(authControllerProvider);
    final stats = ref.watch(adminStatsProvider).value ?? const <String, dynamic>{};
    final activeItem = kAdminNavItems[_selectedIndex];
    final isMobile = tier == ScreenTier.mobile;
    final sideWidth = tier == ScreenTier.desktop ? 268.0 : 236.0;

    return Scaffold(
      backgroundColor: NaukriColors.canvas,
      drawer: isMobile
          ? Drawer(
              backgroundColor: const Color(0xFF0F172A),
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
              color: const Color(0xFF0F172A),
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

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 66),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: NaukriColors.card,
          border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [NaukriColors.primaryBlue, Color(0xFF4F46E5)]),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const Text('n', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('naukri NEXT', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                    Text('ADMIN CONSOLE', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.9)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(color: Color(0xFF1E293B), height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            children: groups.entries.map((entry) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                    child: Text(
                      entry.key,
                      style: const TextStyle(
                        color: Color(0xFF64748B),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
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
                          color: active ? NaukriColors.primaryBlue : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          hoverColor: active ? Colors.transparent : Colors.white.withValues(alpha: 0.06),
                          onTap: () {
                            if (closeDrawerOnTap) Navigator.pop(context);
                            context.go(item.route);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            child: Row(
                              children: [
                                Icon(
                                  item.icon,
                                  size: 18,
                                  color: active ? Colors.white : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                      color: active ? Colors.white : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                ),
                                if (badgeCount > 0)
                                  NaukriCountBadge(
                                    count: badgeCount,
                                    backgroundColor: active ? Colors.white.withValues(alpha: 0.22) : NaukriColors.coralAccent,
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
        const Divider(color: Color(0xFF1E293B), height: 1),
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(LucideIcons.shieldCheck, size: 17, color: Color(0xFF34D399)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prof?.email ?? 'Admin Session',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      prof?.roles.join(', ') ?? 'admin',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign Out',
                icon: const Icon(LucideIcons.logOut, size: 17, color: Color(0xFFF87171)),
                onPressed: () async {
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
