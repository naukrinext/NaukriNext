import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class RecruiterNavItem {
  const RecruiterNavItem({
    required this.group,
    required this.label,
    required this.mobileLabel,
    required this.route,
    required this.icon,
    this.badgeType,
  });

  final String group;
  final String label;
  final String mobileLabel;
  final String route;
  final IconData icon;
  final String? badgeType;
}

const kRecruiterNavItems = <RecruiterNavItem>[
  RecruiterNavItem(
    group: 'HIRING COMMAND',
    label: 'Workspace Home',
    mobileLabel: 'Home',
    route: '/recruiter',
    icon: LucideIcons.layoutDashboard,
  ),
  RecruiterNavItem(
    group: 'HIRING COMMAND',
    label: 'Post & Clone Job',
    mobileLabel: 'Post Job',
    route: '/recruiter/post-job',
    icon: LucideIcons.plusCircle,
  ),
  RecruiterNavItem(
    group: 'SOURCING & PIPELINE',
    label: 'Resdex Talent Radar',
    mobileLabel: 'Resdex',
    route: '/recruiter/resdex',
    icon: LucideIcons.radar,
  ),
  RecruiterNavItem(
    group: 'SOURCING & PIPELINE',
    label: 'RMS ATS Pipeline',
    mobileLabel: 'ATS',
    route: '/recruiter/ats',
    icon: LucideIcons.columns3,
    badgeType: 'applicants',
  ),
  RecruiterNavItem(
    group: 'SOURCING & PIPELINE',
    label: 'Inbox, Offers & Team',
    mobileLabel: 'Inbox',
    route: '/recruiter/inbox',
    icon: LucideIcons.messagesSquare,
    badgeType: 'conversations',
  ),
  RecruiterNavItem(
    group: 'POOLS & GROWTH',
    label: 'Talent Pools & QR',
    mobileLabel: 'Pools',
    route: '/recruiter/pools',
    icon: LucideIcons.qrCode,
  ),
  RecruiterNavItem(
    group: 'POOLS & GROWTH',
    label: 'Analytics & Plans',
    mobileLabel: 'Plans',
    route: '/recruiter/billing',
    icon: LucideIcons.barChart3,
  ),
];

/// Pure-white `#FFFFFF` Recruiter RMS Studio side-nav shell aligned with Admin Suite design tokens,
/// with crisp hairline dividers, quick credits bar, live pipeline badges, and responsive drawer/bottom-nav.
class RecruiterDashboardShell extends ConsumerWidget {
  const RecruiterDashboardShell({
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
    for (int i = 0; i < kRecruiterNavItems.length; i++) {
      final r = kRecruiterNavItems[i].route;
      if (path == r || path.startsWith('$r/')) {
        if (r.length > bestLen) {
          bestLen = r.length;
          best = i;
        }
      }
    }
    return best;
  }

  void _refreshWorkspace(WidgetRef ref) {
    final orgId = ref.read(authControllerProvider).activeOrg?.id;
    ref.invalidate(recruiterCreditsProvider);
    ref.invalidate(recruiterOrgJobsProvider);
    ref.invalidate(recruiterInterviewsProvider);
    ref.invalidate(recruiterScorecardsProvider);
    ref.invalidate(recruiterOrgFeedProvider);
    ref.invalidate(recruiterConversationsProvider);
    ref.invalidate(recruiterTeamMembersProvider);
    ref.invalidate(recruiterOffersProvider);
    ref.invalidate(recruiterTalentPoolsProvider);
    ref.invalidate(recruiterQrDrivesProvider);
    ref.invalidate(recruiterSavedResdexSearchesProvider);
    if (orgId != null) {
      ref.invalidate(recruiterFunnelCountsProvider(orgId));
      ref.invalidate(recruiterCreditLedgerProvider(orgId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = Breakpoints.of(context);
    final auth = ref.watch(authControllerProvider);
    final activeIdx = _selectedIndex;
    final activeItem = kRecruiterNavItems[activeIdx];
    final isMobile = tier == ScreenTier.mobile;
    final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
    final isMobileRecruiterHome = isMobile && path == '/recruiter';
    final sideWidth = tier == ScreenTier.desktop ? 268.0 : 236.0;

    final jobs = ref.watch(recruiterOrgJobsProvider).value ?? const [];
    final convs = ref.watch(recruiterConversationsProvider).value ?? const [];
    final totalApplicants = jobs.fold<int>(0, (sum, j) => sum + j.applicantsCount);
    final badges = <String, int>{
      'applicants': totalApplicants,
      'conversations': convs.length,
    };

    final mobileNavItems = kRecruiterNavItems.take(5).toList();
    final mobileSelectedIdx = activeIdx < mobileNavItems.length ? activeIdx : 0;

    return Scaffold(
      backgroundColor: NaukriColors.canvas,
      drawer: isMobile
          ? Drawer(
              backgroundColor: NaukriColors.card,
              surfaceTintColor: Colors.transparent,
              child: SafeArea(
                child: _RecruiterSidebarBody(
                  currentRoute: currentRoute,
                  badges: badges,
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
                child: _RecruiterSidebarBody(
                  currentRoute: currentRoute,
                  badges: badges,
                  auth: auth,
                  closeDrawerOnTap: false,
                ),
              ),
            ),
          Expanded(
            child: Column(
              children: [
                if (!isMobileRecruiterHome)
                  _RecruiterTopHeader(
                    title: activeItem.label,
                    group: activeItem.group,
                    showMenuButton: isMobile,
                    auth: auth,
                    onRefresh: () => _refreshWorkspace(ref),
                  ),
                Expanded(child: NaukriAnnouncementHost(child: child)),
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
                final badge = item.badgeType == null ? 0 : (badges[item.badgeType] ?? 0);
                return NavigationDestination(
                  icon: Badge(
                    isLabelVisible: badge > 0,
                    backgroundColor: NaukriColors.primaryBlue,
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

class _RecruiterTopHeader extends ConsumerStatefulWidget {
  const _RecruiterTopHeader({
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
  ConsumerState<_RecruiterTopHeader> createState() => _RecruiterTopHeaderState();
}

class _RecruiterTopHeaderState extends ConsumerState<_RecruiterTopHeader> {
  double _refreshTurns = 0;

  @override
  Widget build(BuildContext context) {
    final credits = ref.watch(recruiterCreditsProvider).value;
    final tier = Breakpoints.of(context);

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
              if (widget.showMenuButton)
                Builder(
                  builder: (ctx) => IconButton(
                    tooltip: 'Open Recruiter Navigation',
                    icon: const Icon(LucideIcons.menu, size: 22, color: NaukriColors.navyInk),
                    onPressed: () => Scaffold.of(ctx).openDrawer(),
                  ),
                ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.group,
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
                      widget.title,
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
              if (tier == ScreenTier.desktop && credits != null) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => context.go('/recruiter/billing'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: NaukriColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: NaukriColors.hairline),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.wallet, size: 14, color: NaukriColors.primaryBlue),
                        const SizedBox(width: 6),
                        Text(
                          'Jobs ${credits.jobPost} · Resdex ${credits.resdexUnlock} · NVite ${credits.nvite}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              IconButton(
                tooltip: 'Refresh Recruiter Metrics',
                onPressed: () {
                  setState(() => _refreshTurns += 1.0);
                  widget.onRefresh();
                },
                icon: AnimatedRotation(
                  turns: _refreshTurns,
                  duration: NaukriMotion.durationOf(context, NaukriMotion.counter),
                  curve: NaukriMotion.curve,
                  child: const Icon(LucideIcons.refreshCw, size: 18, color: NaukriColors.slateText),
                ),
              ),
              if (widget.auth.isSignedIn) const NaukriNotificationsBellButton(),
              NaukriAccountMenuButton(auth: widget.auth),
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }
}

class _RecruiterSidebarBody extends ConsumerWidget {
  const _RecruiterSidebarBody({
    required this.currentRoute,
    required this.badges,
    required this.auth,
    required this.closeDrawerOnTap,
  });

  final String currentRoute;
  final Map<String, int> badges;
  final AuthSessionState auth;
  final bool closeDrawerOnTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
    final groups = <String, List<RecruiterNavItem>>{};
    for (final item in kRecruiterNavItems) {
      groups.putIfAbsent(item.group, () => []).add(item);
    }
    final org = auth.activeOrg;
    final prof = auth.profile;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, 12),
          child: NaukriBrandLogo(portalLabel: 'RMS STUDIO', compact: true),
        ),
        if (org != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: NaukriColors.canvas,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: NaukriColors.hairline),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: NaukriColors.primaryBlueTint,
                    child: Text(
                      org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          org.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              org.isVerified ? LucideIcons.badgeCheck : LucideIcons.clock3,
                              size: 12,
                              color: org.isVerified ? NaukriColors.emerald : NaukriColors.amber,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                org.isVerified ? 'KYC Verified' : 'KYC ${org.kycStatus.toUpperCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: org.isVerified ? NaukriColors.emerald : NaukriColors.amber,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: FilledButton.icon(
            onPressed: () {
              if (closeDrawerOnTap) Navigator.pop(context);
              context.go('/recruiter/post-job');
            },
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Post New Job'),
          ),
        ),
        const SizedBox(height: 8),
        const Divider(color: NaukriColors.hairline, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            children: groups.entries.map((entry) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 6),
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
                    final active = path == item.route || (item.route != '/recruiter' && path.startsWith('${item.route}/'));
                    final badgeCount = item.badgeType == null ? 0 : (badges[item.badgeType] ?? 0);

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
                backgroundColor: NaukriColors.primaryBlueTint,
                child: Icon(LucideIcons.briefcaseBusiness, size: 15, color: NaukriColors.primaryBlue),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prof?.email ?? 'Recruiter Session',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: NaukriColors.navyInk, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      (auth.orgRole ?? 'recruiter').replaceAll('_', ' ').toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: NaukriColors.mutedText, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Sign Out',
                onPressed: () async {
                  final ok = await showNaukriConfirmDialog(
                    context,
                    title: 'Sign Out of RMS Studio?',
                    message: 'You will be signed out of your current Recruiter session.',
                    confirmLabel: 'Sign Out',
                    destructive: true,
                    icon: LucideIcons.logOut,
                  );
                  if (!ok) return;
                  if (closeDrawerOnTap && context.mounted) Navigator.pop(context);
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go('/auth');
                },
                icon: const Icon(LucideIcons.logOut, size: 17, color: NaukriColors.rose),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
