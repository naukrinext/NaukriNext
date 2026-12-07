import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/admin_providers.dart';
import 'admin_ops_expansion_pages.dart';

export 'admin_catalog_billing_pages.dart';
export 'admin_governance_pages.dart';
export 'admin_ops_expansion_pages.dart';

// =========================================================================
// MODULE 1: EXECUTIVE COMMAND CENTER & REAL-TIME TELEMETRY
// =========================================================================
class AdminCommandCenterPage extends ConsumerWidget {
  const AdminCommandCenterPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(adminStatsProvider);
    final pulseAsync = ref.watch(adminLivePulseProvider);
    final orgs = ref.watch(adminOrgsProvider).value ?? const [];
    final jobs = ref.watch(adminJobsProvider).value ?? const [];
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final auth = ref.watch(authControllerProvider);
    final tier = Breakpoints.of(context);
    final isMobile = tier == ScreenTier.mobile;
    final hPad = isMobile ? 14.0 : 24.0;

    final pendingOrgs = orgs.where((o) => o['kyc_status'] == 'pending').take(3).toList();
    final flaggedJobs = jobs
        .where((j) => j['status'] == 'pending_moderation' || ((j['moderation_risk_score'] as num?) ?? 0) >= 40)
        .take(3)
        .toList();

    final bodySections = <Widget>[
      statsAsync.when(
        loading: () => const NaukriGridSkeleton(count: 8),
        error: (e, _) => Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Text('Stats unavailable: $e'),
                const SizedBox(height: 8),
                const Text('Restricted workspace.', style: TextStyle(color: NaukriColors.mutedText)),
              ],
            ),
          ),
        ),
        data: (s) {
          final cols = tier == ScreenTier.desktop ? 4 : 2;
          final cards = [
            ('Total Users', '${s['total_users'] ?? 0}', LucideIcons.users, NaukriColors.primaryBlue),
            ('Active Seekers', '${s['total_seekers'] ?? 0}', LucideIcons.userSearch, NaukriColors.purple),
            ('Employers (${s['verified_orgs'] ?? 0} Ver.)', '${s['total_orgs'] ?? 0}', LucideIcons.building2, NaukriColors.emerald),
            ('Pending KYC', '${s['pending_kyc'] ?? 0}', LucideIcons.shieldAlert, NaukriColors.amber),
            ('Live Jobs', '${s['active_jobs'] ?? 0}', LucideIcons.briefcase, NaukriColors.primaryBlue),
            ('Flagged Jobs', '${s['flagged_jobs'] ?? 0}', LucideIcons.flag, NaukriColors.rose),
            ('Applications', '${s['total_applications'] ?? 0}', LucideIcons.fileText, NaukriColors.emerald),
            ('Open Fraud Reports', '${s['open_fraud_reports'] ?? 0}', LucideIcons.shieldAlert, NaukriColors.coralAccent),
          ];

          final barVals = [
            ((s['total_users'] as num?) ?? 0).toDouble(),
            ((s['total_orgs'] as num?) ?? 0).toDouble(),
            ((s['active_jobs'] as num?) ?? 0).toDouble(),
            ((s['total_applications'] as num?) ?? 0).toDouble(),
          ];
          final maxY = barVals.fold<double>(0, (m, v) => v > m ? v : m) + 5;

          return Column(
            children: [
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: isMobile ? 1.25 : 2.1,
                ),
                itemCount: cards.length,
                itemBuilder: (_, i) {
                  final (title, val, icon, color) = cards[i];
                  final parsed = int.tryParse(val.trim());
                  return NaukriHoverSurface(
                    padding: EdgeInsets.all(isMobile ? 12 : 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(icon, size: 17, color: color),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText, fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: parsed != null
                              ? NaukriAnimatedCounter(
                                  value: parsed,
                                  builder: (_, v) => Text('$v', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: color)),
                                )
                              : Text(val, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: color)),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              _LivePulseSection(
                stats: s,
                pulseAsync: pulseAsync,
                onPing: () => ref.invalidate(adminLivePulseProvider),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: EdgeInsets.all(isMobile ? 16 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Marketplace Entity Footprint', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                          Chip(
                            backgroundColor: NaukriColors.emeraldTint,
                            label: Text(
                              'Est. Plan Revenue: ${NaukriFormatters.formatSingleCtcInr((s['revenue_inr'] as num?) ?? 0)}',
                              style: const TextStyle(color: NaukriColors.emerald, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 220,
                        child: BarChart(
                          BarChartData(
                            maxY: maxY,
                            borderData: FlBorderData(show: false),
                            gridData: const FlGridData(drawVerticalLine: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(),
                              rightTitles: const AxisTitles(),
                              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 36)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, _) {
                                    const names = ['Users', 'Orgs', 'Active Jobs', 'Applications'];
                                    final i = val.toInt();
                                    if (i < 0 || i >= names.length) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(names[i], style: TextStyle(fontSize: isMobile ? 10.5 : 12.5, fontWeight: FontWeight.w700)),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: List.generate(barVals.length, (i) {
                              return BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: barVals[i],
                                    width: isMobile ? 24 : 32,
                                    color: [
                                      NaukriColors.primaryBlue,
                                      NaukriColors.emerald,
                                      NaukriColors.purple,
                                      NaukriColors.coralAccent,
                                    ][i],
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                  ),
                                ],
                              );
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 18),
      if (pendingOrgs.isNotEmpty || flaggedJobs.isNotEmpty) ...[
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 16 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Priority Operations Queue', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      TextButton(onPressed: () => context.go('/admin/orgs'), child: const Text('Open KYC Queue')),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                ...pendingOrgs.map((o) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(backgroundColor: NaukriColors.amberTint, child: Icon(LucideIcons.building2, size: 17, color: NaukriColors.amber)),
                      title: Text('${o['name']} · Pending Employer KYC', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('Domain: ${o['official_domain']} · HQ: ${o['hq_city']}'),
                      trailing: TextButton(onPressed: () => context.go('/admin/orgs'), child: const Text('Review')),
                    )),
                ...flaggedJobs.map((j) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(backgroundColor: NaukriColors.roseTint, child: Icon(LucideIcons.flag, size: 17, color: NaukriColors.rose)),
                      title: Text('${j['title']} · Risk ${j['moderation_risk_score'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('Status: ${j['status']}'),
                      trailing: TextButton(onPressed: () => context.go('/admin/jobs'), child: const Text('Moderate')),
                    )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
      ],
      Card(
        child: Padding(
          padding: EdgeInsets.all(isMobile ? 16 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('Recent Governance Activity', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    TextButton(onPressed: () => context.go('/admin/rbac'), child: const Text('Full Audit Log')),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              auditAsync.when(
                loading: () => const NaukriListSkeleton(count: 3, padding: EdgeInsets.zero),
                error: (e, _) => Text('Audit preview unavailable: $e'),
                data: (logs) {
                  if (logs.isEmpty) {
                    return const Text('No governance audit entries recorded yet.', style: TextStyle(color: NaukriColors.mutedText));
                  }
                  return Column(
                    children: logs.take(5).map((l) {
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(LucideIcons.lock, size: 16, color: NaukriColors.primaryBlue),
                        title: Text('${l['action']} · ${l['entity_type']} #${l['entity_id']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('Reason: ${l['reason'] ?? '-'} · ${l['created_at']}'),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    ];

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminLivePulseProvider);
        ref.invalidate(adminOrgsProvider);
        ref.invalidate(adminJobsProvider);
        ref.invalidate(adminAuditLogsProvider);
      },
      child: isMobile
          ? ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildMobileAdminHero(context, ref, auth),
                Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: bodySections,
                  ),
                ),
              ],
            )
          : ListView(
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 20),
              children: [
                AdminHeaderBanner(
                  tag: 'ALLOCATED ADMIN OPERATIONS',
                  title: 'Platform Governance, Trust & Live Telemetry',
                  subtitle: 'Real-time marketplace liquidity, employer KYC verification, scam shield & infrastructure health.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => context.go('/admin/orgs'),
                      icon: const Icon(LucideIcons.shieldCheck, size: 16),
                      label: const Text('Orgs & KYC Queue'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/admin/jobs'),
                      icon: const Icon(LucideIcons.briefcase, size: 16),
                      label: const Text('Jobs & Scam Shield'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/admin/rbac'),
                      icon: const Icon(LucideIcons.lock, size: 16),
                      label: const Text('Maker-Checker'),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ...bodySections,
              ],
            ),
    );
  }

  Widget _buildMobileAdminHero(BuildContext context, WidgetRef ref, AuthSessionState auth) {
    final prof = auth.profile;
    final name = prof?.fullName.trim().isNotEmpty == true ? prof!.fullName : 'Administrator';
    final initials = name.split(' ').where((e) => e.isNotEmpty).take(2).map((e) => e[0].toUpperCase()).join();

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [NaukriColors.heroNavyDark, NaukriColors.heroBlueMid, NaukriColors.primaryBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: true,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Builder(
                    builder: (ctx) => IconButton(
                      tooltip: 'Open Admin Navigation',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                      icon: const Icon(LucideIcons.menu, size: 20, color: Colors.white),
                      onPressed: () => Scaffold.maybeOf(ctx)?.openDrawer(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: NaukriBrandLogo(portalLabel: 'ADMIN SUITE', compact: true, onDark: true),
                  ),
                  IconButton(
                    tooltip: 'Refresh Live Metrics',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(LucideIcons.refreshCw, size: 18, color: Colors.white),
                    onPressed: () {
                      ref.invalidate(adminStatsProvider);
                      ref.invalidate(adminLivePulseProvider);
                      ref.invalidate(adminOrgsProvider);
                      ref.invalidate(adminJobsProvider);
                      ref.invalidate(adminAuditLogsProvider);
                    },
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Administrator Menu',
                    offset: const Offset(0, 44),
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
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      child: Text(
                        initials.isEmpty ? 'A' : initials,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'ALLOCATED ADMIN OPERATIONS',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.7),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Platform Governance, Trust & Live Telemetry',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white, height: 1.2),
              ),
              const SizedBox(height: 4),
              Text(
                'Real-time marketplace liquidity, employer KYC verification, scam shield & infrastructure health.',
                style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.88), height: 1.35),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: NaukriColors.primaryBlue,
                        visualDensity: VisualDensity.compact,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => context.go('/admin/orgs'),
                      icon: const Icon(LucideIcons.shieldCheck, size: 14),
                      label: const Text('Orgs & KYC Queue', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                        visualDensity: VisualDensity.compact,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => context.go('/admin/jobs'),
                      icon: const Icon(LucideIcons.briefcase, size: 14),
                      label: const Text('Jobs & Scam Shield'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                        visualDensity: VisualDensity.compact,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => context.go('/admin/rbac'),
                      icon: const Icon(LucideIcons.lock, size: 14),
                      label: const Text('Maker-Checker'),
                    ),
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

class _LivePulseSection extends StatelessWidget {
  const _LivePulseSection({
    required this.stats,
    required this.pulseAsync,
    required this.onPing,
  });

  final Map<String, dynamic> stats;
  final AsyncValue<Map<String, dynamic>> pulseAsync;
  final VoidCallback onPing;

  @override
  Widget build(BuildContext context) {
    final totalSeekers = math.max(1, (stats['total_seekers'] as num?)?.toInt() ?? 1);
    final totalApps = (stats['total_applications'] as num?)?.toInt() ?? 0;

    return pulseAsync.when(
      loading: () => const Card(child: Padding(padding: EdgeInsets.all(18), child: NaukriSkeletonBox(height: 160, borderRadius: 12))),
      error: (_, _) => const SizedBox.shrink(),
      data: (p) {
        final latency = (p['latency_ms'] as num?)?.toInt() ?? 0;
        final cands80 = (p['candidates_80_plus'] as num?)?.toInt() ?? 0;
        final candsSample = math.max(1, (p['total_candidates_sampled'] as num?)?.toInt() ?? totalSeekers);
        final ivCount = (p['interviews_total'] as num?)?.toInt() ?? 0;
        final pendingParse = (p['resumes_pending_parse'] as num?)?.toInt() ?? 0;
        final liquidity = ((p['liquidity_ratio'] as num?) ?? 0).toDouble();
        final cities = List<Map<String, dynamic>>.from(
          (p['city_breakdown'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
        );

        final p80Pct = (cands80 / candsSample).clamp(0.0, 1.0);
        final appliedPct = math.min(1.0, totalApps / totalSeekers).clamp(0.0, 1.0);
        final ivPct = totalApps == 0 ? 0.0 : (ivCount / totalApps).clamp(0.0, 1.0);
        final maxCityLoad = cities.isEmpty
            ? 1
            : cities.map((c) => (c['jobs'] as int) + (c['candidates'] as int)).fold<int>(1, math.max);

        return Column(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Live Operational Pulse & Conversion Funnel', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Wrap(
                          spacing: 8,
                          children: [
                            Chip(
                              backgroundColor: NaukriColors.primaryBlueTint,
                              label: Text('Liquidity: ${liquidity.toStringAsFixed(1)} : 1', style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                            ),
                            OutlinedButton.icon(
                              onPressed: onPing,
                              icon: const Icon(LucideIcons.activity, size: 14),
                              label: Text('DB Ping ${latency}ms'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _FunnelRow(label: '1. Registered Job Seekers ($totalSeekers)', progress: 1.0, color: NaukriColors.primaryBlue, valueLabel: '100%'),
                    const SizedBox(height: 10),
                    _FunnelRow(label: '2. Profile >= 80% Complete ($cands80 sampled)', progress: p80Pct, color: NaukriColors.purple, valueLabel: '${(p80Pct * 100).round()}%'),
                    const SizedBox(height: 10),
                    _FunnelRow(label: '3. Active Applications ($totalApps)', progress: appliedPct, color: NaukriColors.emerald, valueLabel: '${(appliedPct * 100).round()}%'),
                    const SizedBox(height: 10),
                    _FunnelRow(label: '4. Interviews Scheduled ($ivCount)', progress: ivPct, color: NaukriColors.coralAccent, valueLabel: '${(ivPct * 100).round()}%'),
                    if (cities.isNotEmpty) ...[
                      const Divider(height: 26),
                      const Text('City Supply & Hiring Density (Top Hubs)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      const SizedBox(height: 10),
                      ...cities.take(5).map((c) {
                        final load = (c['jobs'] as int) + (c['candidates'] as int);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${c['city']}',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${c['candidates']} Seekers · ${c['jobs']} Jobs',
                                    style: const TextStyle(fontSize: 12, color: NaukriColors.slateText),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              NaukriAnimatedProgressBar(
                                progress: load / maxCityLoad,
                                color: NaukriColors.primaryBlue,
                                height: 6,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('System, Parser & Third-Party Service Health', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        _HealthPill(label: 'Postgres & Search RPC', status: '${latency}ms Live', ok: latency < 1500),
                        _HealthPill(label: 'Resume Parser Queue', status: '$pendingParse pending extraction', ok: pendingParse <= 20),
                        const _HealthPill(label: 'SMS / TRAI DLT Gateway', status: 'Ready (Configured in Comms)', ok: true),
                        const _HealthPill(label: 'KYC Verification Pipeline', status: 'Signed Storage Operational', ok: true),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FunnelRow extends StatelessWidget {
  const _FunnelRow({required this.label, required this.progress, required this.color, required this.valueLabel});
  final String label;
  final double progress;
  final Color color;
  final String valueLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            Text(valueLabel, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
          ],
        ),
        const SizedBox(height: 5),
        NaukriAnimatedProgressBar(progress: progress, color: color, height: 7),
      ],
    );
  }
}

class _HealthPill extends StatelessWidget {
  const _HealthPill({required this.label, required this.status, required this.ok});
  final String label;
  final String status;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: ok ? NaukriColors.emeraldTint : NaukriColors.amberTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? LucideIcons.checkCircle2 : LucideIcons.alertTriangle, size: 16, color: ok ? NaukriColors.emerald : NaukriColors.amber),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                Text(status, style: TextStyle(fontSize: 11.5, color: ok ? NaukriColors.emerald : NaukriColors.amber, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// MODULE 2: EMPLOYERS, KYC, ENTERPRISE HIERARCHY & QUOTA GOVERNANCE
// =========================================================================
class AdminOrgsKycPage extends ConsumerStatefulWidget {
  const AdminOrgsKycPage({super.key});

  @override
  ConsumerState<AdminOrgsKycPage> createState() => _AdminOrgsKycPageState();
}

class _AdminOrgsKycPageState extends ConsumerState<AdminOrgsKycPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreditTopUpDialog(int orgId, String orgName) async {
    String creditType = 'job_post';
    final deltaCtrl = TextEditingController(text: '10');
    final reasonCtrl = TextEditingController(text: 'Enterprise plan allocation');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Credit Top-Up · $orgName'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Credit Wallet',
                value: creditType,
                options: const [
                  NaukriSelectOption(value: 'job_post', label: 'Standard Job Posts'),
                  NaukriSelectOption(value: 'hot_vacancy', label: 'Hot Vacancy Boosts'),
                  NaukriSelectOption(value: 'resdex_unlock', label: 'Resdex Candidate Unlocks'),
                  NaukriSelectOption(value: 'nvite', label: 'Bulk NVites'),
                  NaukriSelectOption(value: 'ai_match', label: 'AI REX Match Credits'),
                ],
                onChanged: (v) => setLocal(() => creditType = v ?? 'job_post'),
              ),
              const SizedBox(height: 10),
              TextField(controller: deltaCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Credit Delta (+ or -)')),
              const SizedBox(height: 10),
              TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Audit Reason')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apply Credits')),
          ],
        ),
      ),
    );
    if (ok == true) {
      try {
        final newBal = await ref.read(adminRepositoryProvider).adjustOrgCredits(
              orgId: orgId,
              creditType: creditType,
              delta: int.tryParse(deltaCtrl.text.trim()) ?? 0,
              reason: reasonCtrl.text.trim(),
            );
        ref.invalidate(adminCreditLedgerProvider);
        showAppSnackBar('Updated $creditType balance to $newBal');
      } catch (e) {
        showAppSnackBar('Error: $e', isError: true);
      }
    }
    disposeAfterDialogTransition([deltaCtrl, reasonCtrl]);
  }

  Future<void> _decisionWithReason({
    required int orgId,
    required String orgName,
    required String decision,
    required String defaultNote,
  }) async {
    final noteCtrl = TextEditingController(text: defaultNote);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${decision.toUpperCase()} · $orgName'),
        content: TextField(controller: noteCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Audit Review Note')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm Decision')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(adminRepositoryProvider).reviewKyc(orgId: orgId, decision: decision, note: noteCtrl.text.trim());
        ref.invalidate(adminOrgsProvider);
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminAuditLogsProvider);
        showAppSnackBar('KYC decision recorded for $orgName.');
      } catch (e) {
        showAppSnackBar('KYC review failed: $e', isError: true);
      }
    }
    disposeAfterDialogTransition([noteCtrl]);
  }

  Future<void> _addEnterprisePolicyDialog(Map<String, dynamic> cur) async {
    final orgCtrl = TextEditingController();
    final ipCtrl = TextEditingController(text: '103.24.0.0/16');
    final branchCtrl = TextEditingController(text: 'Mumbai HQ · Isolated from Bengaluru');
    bool ssoRequired = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Enterprise Branch & SSO Policy'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: orgCtrl, decoration: const InputDecoration(labelText: 'Parent Enterprise / Domain *')),
              const SizedBox(height: 10),
              TextField(controller: branchCtrl, decoration: const InputDecoration(labelText: 'Branch Visibility Isolation Rule')),
              const SizedBox(height: 10),
              TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'Allowed IP CIDR Range')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enforce SAML/OAuth SSO'),
                value: ssoRequired,
                onChanged: (v) => setS(() => ssoRequired = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Policy')),
          ],
        ),
      ),
    );
    if (ok == true && orgCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {
        'org': orgCtrl.text.trim(),
        'branch_rule': branchCtrl.text.trim(),
        'ip_cidr': ipCtrl.text.trim(),
        'sso_required': ssoRequired,
        'active': true,
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('enterprise_org_policies', {'items': list}, description: 'Enterprise Branch, IP & SSO Controls');
      await ref.read(adminRepositoryProvider).logAdminAudit(
            action: 'add_enterprise_policy',
            entityType: 'system_settings',
            entityId: 'enterprise_org_policies',
            reason: 'Enterprise hierarchy/IP rule for ${orgCtrl.text.trim()}',
          );
      ref.invalidate(adminSystemSettingProvider('enterprise_org_policies'));
      ref.invalidate(adminAuditLogsProvider);
    }
    disposeAfterDialogTransition([orgCtrl, ipCtrl, branchCtrl]);
  }

  void _showOrgInspector(Map<String, dynamic> o) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(o['name']?.toString() ?? 'Organization Details'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Legal Name: ${o['legal_name'] ?? '-'}'),
                Text('Official Domain: ${o['official_domain'] ?? '-'}'),
                Text('HQ City: ${o['hq_city'] ?? '-'}'),
                Text('Company Type: ${o['company_type'] ?? '-'} · Size: ${o['size_bucket'] ?? '-'}'),
                Text('Agency Account: ${o['is_agency'] == true ? 'Yes' : 'Direct Employer'}'),
                Text('Rating: ${o['avg_rating'] ?? 0} ★ (${o['reviews_count'] ?? 0} reviews)'),
                Text('KYC Status: ${o['kyc_status'] ?? 'pending'}'),
                if ((o['kyc_rejection_reason']?.toString() ?? '').isNotEmpty)
                  Text('Last Note: ${o['kyc_rejection_reason']}', style: const TextStyle(color: NaukriColors.rose)),
                const SizedBox(height: 10),
                Text(o['about_md']?.toString() ?? '', style: const TextStyle(color: NaukriColors.slateText)),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final orgsAsync = ref.watch(adminOrgsProvider);
    final enterpriseAsync = ref.watch(adminSystemSettingProvider('enterprise_org_policies'));
    final ledgerAsync = ref.watch(adminCreditLedgerProvider);
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: tier == ScreenTier.mobile,
            tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
            tabs: const [
              Tab(text: 'KYC & Entities'),
              Tab(text: 'Domains, Hierarchy & SSO'),
              Tab(text: 'Quotas & Burst Alerts'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // TAB 1: KYC Queue & Duplicate/Entity Classifier
              orgsAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error loading orgs: $e')),
                data: (orgs) {
                  final domainCounts = <String, int>{};
                  for (final o in orgs) {
                    final dom = (o['official_domain']?.toString() ?? '').trim().toLowerCase();
                    if (dom.isNotEmpty) domainCounts[dom] = (domainCounts[dom] ?? 0) + 1;
                  }
                  final duplicateDomains = domainCounts.entries.where((e) => e.value > 1).toList();

                  final filtered = orgs.where((o) {
                    final kyc = o['kyc_status']?.toString() ?? 'unverified';
                    if (_statusFilter != 'all' && kyc != _statusFilter) return false;
                    if (_query.isEmpty) return true;
                    return (o['name']?.toString().toLowerCase().contains(_query) ?? false) ||
                        (o['official_domain']?.toString().toLowerCase().contains(_query) ?? false) ||
                        (o['legal_name']?.toString().toLowerCase().contains(_query) ?? false) ||
                        (o['hq_city']?.toString().toLowerCase().contains(_query) ?? false);
                  }).toList();

                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(adminOrgsProvider),
                    child: ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        if (duplicateDomains.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: NaukriColors.amberTint,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: NaukriColors.hairline),
                            ),
                            child: Row(
                              children: [
                                const Icon(LucideIcons.gitMerge, color: NaukriColors.amber, size: 18),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Duplicate HR Accounts Detected: ${duplicateDomains.map((e) => '${e.key} (${e.value}x)').join(', ')}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                          decoration: const InputDecoration(
                            hintText: 'Search organization by name, domain, legal entity, or city...',
                            prefixIcon: Icon(LucideIcons.search),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ['all', 'pending', 'verified', 'rejected', 'suspended'].map((st) {
                            return ChoiceChip(
                              label: Text(st == 'all' ? 'All (${orgs.length})' : st.toUpperCase()),
                              selected: _statusFilter == st,
                              onSelected: (_) => setState(() => _statusFilter = st),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        ...filtered.map((o) {
                          final orgId = (o['id'] as num).toInt();
                          final orgName = o['name']?.toString() ?? 'Organization';
                          final kyc = o['kyc_status']?.toString() ?? 'unverified';
                          final curType = o['company_type']?.toString() ?? 'startup';
                          final docs = List<Map<String, dynamic>>.from(
                            (o['org_kyc_documents'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                          );
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(orgName, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'Classify Entity Type',
                                        onSelected: (nextType) async {
                                          await ref.read(adminRepositoryProvider).updateOrgEntityType(orgId, nextType);
                                          ref.invalidate(adminOrgsProvider);
                                          ref.invalidate(adminAuditLogsProvider);
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'indian_mnc', child: Text('Direct Employer · Indian MNC')),
                                          PopupMenuItem(value: 'foreign_mnc', child: Text('Direct Employer · Foreign MNC')),
                                          PopupMenuItem(value: 'unicorn', child: Text('High-Growth Unicorn')),
                                          PopupMenuItem(value: 'startup', child: Text('Startup / SMB')),
                                          PopupMenuItem(value: 'agency', child: Text('Recruitment / Staffing Agency')),
                                        ],
                                        child: Chip(
                                          avatar: const Icon(LucideIcons.tag, size: 13),
                                          label: Text(curType.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Chip(
                                        backgroundColor: kyc == 'verified'
                                            ? NaukriColors.emeraldTint
                                            : (kyc == 'rejected' || kyc == 'suspended' ? NaukriColors.roseTint : NaukriColors.amberTint),
                                        label: Text(kyc.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text('Domain: ${o['official_domain']} · Legal: ${o['legal_name']} · HQ: ${o['hq_city']}', style: const TextStyle(fontSize: 13.5, color: NaukriColors.slateText)),
                                  if (docs.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: docs.map((d) {
                                        return ActionChip(
                                          avatar: const Icon(LucideIcons.fileText, size: 14),
                                          label: Text('${d['doc_type'].toString().toUpperCase()} · ${d['doc_number_masked']}'),
                                          onPressed: () async {
                                            final url = await ref.read(adminRepositoryProvider).createKycSignedUrl(d['storage_path'].toString());
                                            if (context.mounted) {
                                              await SecurityValidators.launchSafeUrl(context, url);
                                            }
                                          },
                                        );
                                      }).toList(),
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () async {
                                          await ref.read(adminRepositoryProvider).reviewKyc(orgId: orgId, decision: 'verified', note: 'KYC verified by Admin');
                                          ref.invalidate(adminOrgsProvider);
                                          ref.invalidate(adminStatsProvider);
                                        },
                                        style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                                        icon: const Icon(LucideIcons.checkCircle2, size: 15),
                                        label: const Text('Verify KYC'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => _decisionWithReason(orgId: orgId, orgName: orgName, decision: 'rejected', defaultNote: 'Invalid or mismatched corporate proof'),
                                        child: const Text('Reject KYC'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => _decisionWithReason(orgId: orgId, orgName: orgName, decision: 'suspended', defaultNote: 'Suspended by Trust Ops'),
                                        style: OutlinedButton.styleFrom(foregroundColor: NaukriColors.rose),
                                        child: const Text('Suspend Org'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () => _showCreditTopUpDialog(orgId, orgName),
                                        icon: const Icon(LucideIcons.wallet, size: 15),
                                        label: const Text('Adjust Credits'),
                                      ),
                                      TextButton(onPressed: () => _showOrgInspector(o), child: const Text('Inspect Org')),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                },
              ),

              // TAB 2: Domain Guardrails, Parent-Child Hierarchy & SSO
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  const AdminSettingSwitchesCard(
                    settingKey: 'domain_rules',
                    title: 'Corporate Email & Domain Verification Guardrails',
                    subtitle: 'Block free webmail signups and isolate unauthorized recruiter subdomains.',
                    options: [
                      (key: 'block_free_domains', label: 'Block Free Domains (@gmail.com / @yahoo.com)', desc: 'Prevent consumer email addresses from registering corporate employers without manual exemption.'),
                      (key: 'flag_duplicate_hr_domain', label: 'Auto-Flag Duplicate Domain HR Registrations', desc: 'Surface multi-HR accounts sharing the same official domain for entity merge.'),
                      (key: 'require_cin_gstin', label: 'Mandate CIN / GSTIN Proof Before First Job Publish', desc: 'Require verified corporate identity docs before public listings go live.'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  enterpriseAsync.when(
                    loading: () => const NaukriListSkeleton(count: 3, padding: EdgeInsets.zero),
                    error: (e, _) => Text('Error: $e'),
                    data: (cur) {
                      final policies = List<Map<String, dynamic>>.from(
                        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                      );
                      return Column(
                        children: [
                          AdminHeaderBanner(
                            tag: 'PARENT-CHILD HIERARCHY & SSO',
                            title: 'Branch Visibility, SAML SSO & IP Whitelisting',
                            subtitle: 'Segregate Resdex/ATS data between corporate branches and enforce IP CIDR allowlists.',
                            actions: [
                              FilledButton.icon(
                                onPressed: () => _addEnterprisePolicyDialog(cur),
                                icon: const Icon(LucideIcons.plus, size: 16),
                                label: const Text('Add Enterprise Policy'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (policies.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(child: Text('No enterprise SSO or branch segregation policies added yet.')),
                              ),
                            )
                          else
                            ...policies.map((p) => Card(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      backgroundColor: NaukriColors.primaryBlueTint,
                                      child: Icon(LucideIcons.network, size: 17, color: NaukriColors.primaryBlue),
                                    ),
                                    title: Text('${p['org']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                    subtitle: Text('Branch Rule: ${p['branch_rule']} · IP CIDR: ${p['ip_cidr']} · SSO: ${p['sso_required'] == true ? 'Mandatory' : 'Optional'}'),
                                  ),
                                )),
                        ],
                      );
                    },
                  ),
                ],
              ),

              // TAB 3: Quota Consumption & 90% Burst Scraping Alerts
              ledgerAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error loading quota ledger: $e')),
                data: (ledger) {
                  final orgDebitMap = <String, int>{};
                  for (final row in ledger) {
                    final delta = (row['delta'] as num?)?.toInt() ?? 0;
                    if (delta < 0) {
                      final orgName = (row['organizations'] as Map?)?['name']?.toString() ?? 'Org #${row['organization_id']}';
                      orgDebitMap[orgName] = (orgDebitMap[orgName] ?? 0) + delta.abs();
                    }
                  }
                  final highBurners = orgDebitMap.entries.where((e) => e.value >= 15).toList()
                    ..sort((a, b) => b.value.compareTo(a.value));

                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      AdminHeaderBanner(
                        tag: 'QUOTA BURST & SCRAPING MONITOR',
                        title: 'Resdex Download Velocity & Credit Ledger',
                        subtitle: 'Detect high-velocity scraping anomalies and manually reconcile employer wallet credits.',
                      ),
                      const SizedBox(height: 14),
                      if (highBurners.isNotEmpty)
                        Card(
                          color: NaukriColors.roseTint,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('High-Velocity Consumption Alerts', style: TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.rose)),
                                const SizedBox(height: 8),
                                ...highBurners.map((e) => Text('• ${e.key}: ${e.value} credits consumed rapidly — verify for Resdex scraping')),
                              ],
                            ),
                          ),
                        )
                      else
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Icon(LucideIcons.checkCircle2, color: NaukriColors.emerald, size: 18),
                                SizedBox(width: 10),
                                Expanded(child: Text('No abnormal Resdex scraping burst detected in recent credit transactions.')),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 14),
                      ...ledger.take(30).map((row) {
                        final delta = (row['delta'] as num?)?.toInt() ?? 0;
                        final orgName = (row['organizations'] as Map?)?['name']?.toString() ?? 'Org #${row['organization_id']}';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: delta >= 0 ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                              child: Icon(
                                delta >= 0 ? LucideIcons.arrowUpRight : LucideIcons.arrowDownRight,
                                size: 17,
                                color: delta >= 0 ? NaukriColors.emerald : NaukriColors.amber,
                              ),
                            ),
                            title: Text('$orgName · ${row['credit_type'].toString().toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${row['reason'] ?? '-'} · Balance: ${row['balance_after']}'),
                            trailing: Text(
                              delta >= 0 ? '+$delta' : '$delta',
                              style: TextStyle(fontWeight: FontWeight.w800, color: delta >= 0 ? NaukriColors.emerald : NaukriColors.amber),
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =========================================================================
// MODULE 3: JOB POSTING MODERATION, LIFECYCLE & WALK-IN / ATS SYNC ENGINE
// =========================================================================
class AdminJobsModerationPage extends ConsumerStatefulWidget {
  const AdminJobsModerationPage({super.key});

  @override
  ConsumerState<AdminJobsModerationPage> createState() => _AdminJobsModerationPageState();
}

class _AdminJobsModerationPageState extends ConsumerState<AdminJobsModerationPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<String> _analyzeSanityFlags(Map<String, dynamic> j) {
    final flags = <String>[];
    final text = '${j['title'] ?? ''} ${j['description_md'] ?? ''}'.toLowerCase();
    const redKeywords = ['registration fee', 'pay for laptop', 'whatsapp only', 'mlm', '50k daily', 'security deposit'];
    for (final kw in redKeywords) {
      if (text.contains(kw)) flags.add('Red Flag: "$kw"');
    }
    final minExpYrs = ((j['exp_min_months'] as num?)?.toInt() ?? 0) / 12.0;
    final maxSal = (j['salary_max'] as num?)?.toDouble() ?? 0;
    final minSal = (j['salary_min'] as num?)?.toDouble() ?? 0;
    if (minExpYrs <= 0.5 && maxSal >= 3500000) {
      flags.add('Salary Outlier: 0-1yr exp offering >= 35 LPA');
    }
    if (minExpYrs >= 10 && maxSal > 0 && maxSal <= 200000) {
      flags.add('Salary Outlier: 10+yr exp offering <= 2 LPA');
    }
    if (minSal > 0 && maxSal > 0 && minSal > maxSal) {
      flags.add('Invalid Range: Min Salary > Max Salary');
    }
    return flags;
  }

  Future<void> _moderateWithReason({required int jobId, required String title, required String status, required String defaultNote}) async {
    final noteCtrl = TextEditingController(text: defaultNote);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${status.toUpperCase()} · $title'),
        content: TextField(controller: noteCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Moderation Audit Note')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(adminRepositoryProvider).moderateJob(jobId: jobId, status: status, note: noteCtrl.text.trim());
        ref.invalidate(adminJobsProvider);
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminAuditLogsProvider);
        showAppSnackBar('Job status updated to $status.');
      } catch (e) {
        showAppSnackBar('Job moderation failed: $e', isError: true);
      }
    }
    disposeAfterDialogTransition([noteCtrl]);
  }

  Future<void> _addAtsFeedDialog(Map<String, dynamic> cur) async {
    String provider = 'Greenhouse';
    final orgCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://boards-api.greenhouse.io/v1/boards/company/jobs');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Register External ATS Sync Feed'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'ATS Provider',
                value: provider,
                options: const [
                  NaukriSelectOption(value: 'Greenhouse', label: 'Greenhouse JSON'),
                  NaukriSelectOption(value: 'Workday', label: 'Workday RaaS / XML'),
                  NaukriSelectOption(value: 'SAP SuccessFactors', label: 'SAP SuccessFactors'),
                  NaukriSelectOption(value: 'Custom XML', label: 'Custom XML Job Feed'),
                ],
                onChanged: (v) => setS(() => provider = v ?? 'Greenhouse'),
              ),
              const SizedBox(height: 10),
              TextField(controller: orgCtrl, decoration: const InputDecoration(labelText: 'Enterprise Client Name *')),
              const SizedBox(height: 10),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Feed / Webhook Endpoint')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Feed')),
          ],
        ),
      ),
    );
    if (ok == true && orgCtrl.text.trim().isNotEmpty) {
      final rawUrl = urlCtrl.text.trim();
      final parsedUri = SecurityValidators.parseSafeExternalUri(rawUrl);
      if (parsedUri == null || parsedUri.scheme != 'https') {
        showAppSnackBar('Feed / Webhook endpoint must be a valid https:// URL.', isError: true);
        disposeAfterDialogTransition([orgCtrl, urlCtrl]);
        return;
      }
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {
        'provider': provider,
        'org': orgCtrl.text.trim(),
        'url': parsedUri.toString(),
        'status': 'healthy',
        'last_sync': DateTime.now().toIso8601String(),
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('external_ats_feeds', {'items': list}, description: 'External ATS Sync Pipelines');
      ref.invalidate(adminSystemSettingProvider('external_ats_feeds'));
    }
    disposeAfterDialogTransition([orgCtrl, urlCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(adminJobsProvider);
    final auditsAsync = ref.watch(adminAuditLogsProvider);
    final walkinsAsync = ref.watch(adminWalkinDrivesProvider);
    final atsAsync = ref.watch(adminSystemSettingProvider('external_ats_feeds'));
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: tier == ScreenTier.mobile,
            tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
            tabs: const [
              Tab(text: 'AI Risk & Sanity Queue'),
              Tab(text: 'Edit Diffs & Lifecycle'),
              Tab(text: 'Walk-In Drives & ATS Sync'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // TAB 1: Risk Queue, Sanity Flags & Boost/Pin Controls
              jobsAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error loading jobs: $e')),
                data: (jobs) {
                  final filtered = jobs.where((j) {
                    final st = j['status']?.toString() ?? 'active';
                    final risk = (j['moderation_risk_score'] as num?)?.toInt() ?? 0;
                    final flags = _analyzeSanityFlags(j);
                    if (_filter == 'flagged' && risk < 40 && st != 'pending_moderation' && flags.isEmpty) return false;
                    if (_filter != 'all' && _filter != 'flagged' && st != _filter) return false;
                    if (_query.isEmpty) return true;
                    final org = (j['organizations'] as Map?)?['name']?.toString() ?? '';
                    return j['title'].toString().toLowerCase().contains(_query) || org.toLowerCase().contains(_query);
                  }).toList();

                  return RefreshIndicator(
                    onRefresh: () async => ref.invalidate(adminJobsProvider),
                    child: ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                          decoration: const InputDecoration(
                            hintText: 'Search jobs by title or organization...',
                            prefixIcon: Icon(LucideIcons.search),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: const [
                            ('all', 'All Jobs'),
                            ('flagged', 'High Risk / Sanity Alerts'),
                            ('pending_moderation', 'Pending Moderation'),
                            ('active', 'Active'),
                            ('paused', 'Paused'),
                            ('rejected', 'Rejected'),
                          ].map((pair) {
                            return ChoiceChip(
                              label: Text(pair.$2),
                              selected: _filter == pair.$1,
                              onSelected: (_) => setState(() => _filter = pair.$1),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 14),
                        ...filtered.map((j) {
                          final jobId = (j['id'] as num).toInt();
                          final risk = (j['moderation_risk_score'] as num?)?.toInt() ?? 0;
                          final org = j['organizations'] as Map?;
                          final st = j['status']?.toString() ?? 'active';
                          final isHot = j['job_type'] == 'hot_vacancy';
                          final sanityFlags = _analyzeSanityFlags(j);
                          final hasWarning = risk >= 40 || sanityFlags.isNotEmpty;

                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${j['title']} · ${org?['name'] ?? ''}',
                                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                        ),
                                      ),
                                      if (isHot)
                                        const Padding(
                                          padding: EdgeInsets.only(right: 6),
                                          child: Chip(
                                            backgroundColor: NaukriColors.coralTint,
                                            label: Text('PINNED HOT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: NaukriColors.coralAccent)),
                                          ),
                                        ),
                                      Chip(
                                        backgroundColor: hasWarning ? NaukriColors.roseTint : NaukriColors.canvas,
                                        label: Text(
                                          'Risk $risk · ${st.toUpperCase()}',
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: hasWarning ? NaukriColors.rose : NaukriColors.slateText),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${j['work_mode']?.toString().toUpperCase() ?? ''} · ${j['job_type']?.toString() ?? ''} · Applicants: ${j['applicants_count'] ?? 0}',
                                    style: const TextStyle(fontSize: 13, color: NaukriColors.mutedText),
                                  ),
                                  if (sanityFlags.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: sanityFlags
                                          .map((f) => Chip(
                                                backgroundColor: NaukriColors.roseTint,
                                                avatar: const Icon(LucideIcons.alertTriangle, size: 13, color: NaukriColors.rose),
                                                label: Text(f, style: const TextStyle(fontSize: 11.5, color: NaukriColors.rose, fontWeight: FontWeight.w700)),
                                              ))
                                          .toList(),
                                    ),
                                  ],
                                  const SizedBox(height: 6),
                                  Text(j['description_md']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: NaukriColors.slateText)),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton(
                                        onPressed: () async {
                                          await ref.read(adminRepositoryProvider).moderateJob(jobId: jobId, status: 'active', note: 'Approved by Admin');
                                          ref.invalidate(adminJobsProvider);
                                          ref.invalidate(adminStatsProvider);
                                        },
                                        child: const Text('Approve Active'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: () async {
                                          final nextType = isHot ? 'standard' : 'hot_vacancy';
                                          await ref.read(adminRepositoryProvider).updateJobAdminOverride(
                                                jobId,
                                                {'job_type': nextType},
                                                reason: isHot ? 'Unpinned Hot Vacancy' : 'Pinned Sponsored Hot Vacancy',
                                              );
                                          ref.invalidate(adminJobsProvider);
                                          ref.invalidate(adminAuditLogsProvider);
                                        },
                                        icon: const Icon(LucideIcons.flame, size: 14),
                                        label: Text(isHot ? 'Unpin Hot' : 'Pin Sponsored Hot'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () => _moderateWithReason(jobId: jobId, title: j['title'].toString(), status: 'paused', defaultNote: 'Paused pending employer verification'),
                                        child: const Text('Pause'),
                                      ),
                                      TextButton(
                                        onPressed: () => _moderateWithReason(jobId: jobId, title: j['title'].toString(), status: 'rejected', defaultNote: 'Violates Zero-Fee Trust Policy'),
                                        style: TextButton.styleFrom(foregroundColor: NaukriColors.rose),
                                        child: const Text('Reject / Anti-Scam Block'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  );
                },
              ),

              // TAB 2: Edit Diffs & Post-Approval Audit View
              auditsAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (logs) {
                  final jobAudits = logs.where((l) => l['entity_type'] == 'job' || l['action'].toString().contains('job')).toList();
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      const AdminHeaderBanner(
                        tag: 'POST-APPROVAL DIFF MONITOR',
                        title: 'Edited Jobs & Lifecycle Diff Trail',
                        subtitle: 'Verify before/after diffs whenever recruiters edit approved job descriptions or admins override status.',
                      ),
                      const SizedBox(height: 14),
                      if (jobAudits.isEmpty)
                        const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No job edit diffs or overrides logged yet.'))))
                      else
                        ...jobAudits.map((l) => Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${l['action']} · Job #${l['entity_id']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                    Text('Reason: ${l['reason'] ?? '-'} · ${l['created_at']}', style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                                    if (l['diff_before'] != null || l['diff_after'] != null) ...[
                                      const SizedBox(height: 10),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(color: NaukriColors.roseTint, borderRadius: BorderRadius.circular(8)),
                                              child: Text('BEFORE: ${l['diff_before'] ?? '-'}', style: const TextStyle(fontSize: 12)),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(color: NaukriColors.emeraldTint, borderRadius: BorderRadius.circular(8)),
                                              child: Text('AFTER: ${l['diff_after'] ?? '-'}', style: const TextStyle(fontSize: 12)),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            )),
                    ],
                  );
                },
              ),

              // TAB 3: Walk-In Drive Venue Verifier & External ATS Feeds
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  const Text('Walk-In Drive Physical Venue Verification', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  walkinsAsync.when(
                    loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
                    error: (e, _) => Text('Walk-In fetch error: $e'),
                    data: (drives) {
                      if (drives.isEmpty) {
                        return const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No walk-in QR drives scheduled yet.')));
                      }
                      return Column(
                        children: drives.map((d) {
                          final active = d['is_active'] == true;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: SwitchListTile(
                              title: Text('${d['venue_address'] ?? 'Walk-In Drive'} · ${(d['jobs'] as Map?)?['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('Employer: ${(d['organizations'] as Map?)?['name'] ?? '-'} · Code: ${d['qr_token'] ?? '-'}'),
                              value: active,
                              onChanged: (next) async {
                                await ref.read(adminRepositoryProvider).toggleWalkinDriveActive((d['id'] as num).toInt(), next);
                                ref.invalidate(adminWalkinDrivesProvider);
                              },
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  atsAsync.when(
                    loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
                    error: (e, _) => Text('Error: $e'),
                    data: (cur) {
                      final feeds = List<Map<String, dynamic>>.from(
                        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                      );
                      return Column(
                        children: [
                          AdminHeaderBanner(
                            tag: 'ENTERPRISE XML / ATS PIPELINES',
                            title: 'External ATS Sync Monitor (Workday / Greenhouse / SAP)',
                            subtitle: 'Inspect enterprise job feeds and manually trigger error retries.',
                            actions: [
                              FilledButton.icon(
                                onPressed: () => _addAtsFeedDialog(cur),
                                icon: const Icon(LucideIcons.plus, size: 15),
                                label: const Text('Add ATS Feed'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (feeds.isEmpty)
                            const Card(child: Padding(padding: EdgeInsets.all(18), child: Center(child: Text('No external ATS feeds configured yet.'))))
                          else
                            ...feeds.map((f) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    leading: const CircleAvatar(backgroundColor: NaukriColors.primaryBlueTint, child: Icon(LucideIcons.rss, size: 16, color: NaukriColors.primaryBlue)),
                                    title: Text('${f['org']} · ${f['provider']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                    subtitle: Text('${f['url']} · Status: ${f['status']} · Last Sync: ${f['last_sync']}'),
                                    trailing: TextButton(
                                      onPressed: () {
                                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Triggered retry sync for ${f['org']} (${f['provider']})')));
                                      },
                                      child: const Text('Retry Sync'),
                                    ),
                                  ),
                                )),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =========================================================================
// MODULE 4: SEEKERS, CANDIDATE SUPPORT INSPECTOR, BGV & PRIVACY GOVERNANCE
// =========================================================================
class AdminUsersGovernancePage extends ConsumerStatefulWidget {
  const AdminUsersGovernancePage({super.key});

  @override
  ConsumerState<AdminUsersGovernancePage> createState() => _AdminUsersGovernancePageState();
}

class _AdminUsersGovernancePageState extends ConsumerState<AdminUsersGovernancePage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _roleFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _maskEmail(String raw) {
    final idx = raw.indexOf('@');
    if (idx <= 1) return '***';
    return '${raw[0]}***${raw.substring(idx)}';
  }

  String _maskPhone(String? raw) {
    final s = raw?.trim() ?? '';
    if (s.length < 4) return 'Not Provided';
    return '******${s.substring(s.length - 4)}';
  }

  Future<void> _previewCandidateMaskedUi(Map<String, dynamic> c, Map<String, dynamic>? prof) async {
    final uid = c['user_id'].toString();
    await ref.read(adminRepositoryProvider).logAdminAudit(
          action: 'impersonate_masked_preview',
          entityType: 'candidate_profile',
          entityId: uid,
          reason: 'Admin support troubleshoot preview with masked PII',
        );
    ref.invalidate(adminAuditLogsProvider);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(LucideIcons.eye, size: 18, color: NaukriColors.primaryBlue),
            const SizedBox(width: 8),
            Expanded(child: Text('Support Preview · ${prof?['full_name'] ?? 'Candidate'} (PII Masked)')),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Chip(
                  backgroundColor: NaukriColors.amberTint,
                  label: const Text('AUDIT LOGGED · SENSITIVE PII REDACTED', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: NaukriColors.amber)),
                ),
                const SizedBox(height: 10),
                Text('Masked Email: ${_maskEmail(prof?['email']?.toString() ?? '')}'),
                Text('Masked Phone: ${_maskPhone(prof?['phone']?.toString())}'),
                const Divider(height: 18),
                Text('Headline: ${c['headline'] ?? 'Not set'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('City: ${c['current_city_name'] ?? '-'} · Notice: ${c['notice_period_days'] ?? 30}d · Relocate: ${c['open_to_relocate'] != false ? 'Yes' : 'No'}'),
                Text('Completeness Score: ${c['completeness_score'] ?? 0}%'),
                const SizedBox(height: 8),
                Text(c['profile_summary']?.toString() ?? 'No summary', style: const TextStyle(color: NaukriColors.slateText)),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close Preview')),
        ],
      ),
    );
  }

  Future<void> _addSubsidiaryDialog(Map<String, dynamic> cur) async {
    final parentCtrl = TextEditingController();
    final childCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link Parent-Subsidiary Blocklist Group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: parentCtrl, decoration: const InputDecoration(labelText: 'Parent Group (e.g. Alphabet Inc.) *')),
            const SizedBox(height: 10),
            TextField(controller: childCtrl, decoration: const InputDecoration(labelText: 'Subsidiaries / Domains (comma-separated) *')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Mapping')),
        ],
      ),
    );
    if (ok == true && parentCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {'parent': parentCtrl.text.trim(), 'subsidiaries': childCtrl.text.trim()});
      await ref.read(adminRepositoryProvider).saveSystemSetting('corporate_subsidiary_map', {'items': list}, description: 'Corporate subsidiary blocklist mapping');
      ref.invalidate(adminSystemSettingProvider('corporate_subsidiary_map'));
    }
    disposeAfterDialogTransition([parentCtrl, childCtrl]);
  }

  Future<void> _showRbacDialog(Map<String, dynamic> u, List<String> currentRoles) async {
    const assignable = ['kyc_officer', 'moderator', 'finance_admin', 'support_agent'];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('RBAC Roles · ${u['full_name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: assignable.map((role) {
              final hasRole = currentRoles.contains(role);
              return SwitchListTile(
                title: Text(role.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w600)),
                value: hasRole,
                onChanged: (grant) async {
                  try {
                    await ref.read(adminRepositoryProvider).invokeGovernance(
                          action: 'set_user_role',
                          targetUserId: u['id'].toString(),
                          role: role,
                          grant: grant,
                        );
                    setS(() {
                      if (grant) {
                        currentRoles.add(role);
                      } else {
                        currentRoles.remove(role);
                      }
                    });
                    ref.invalidate(adminUsersProvider);
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
              );
            }).toList(),
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;
    final usersAsync = ref.watch(adminUsersProvider);
    final candsAsync = ref.watch(adminCandidatesDeepProvider);
    final quarantineAsync = ref.watch(adminSystemSettingProvider('quarantined_profiles'));
    final subsidiaryAsync = ref.watch(adminSystemSettingProvider('corporate_subsidiary_map'));

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: tier == ScreenTier.mobile,
            tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
            tabs: const [
              Tab(text: 'Users & Staff RBAC'),
              Tab(text: 'Candidate Support & Resumes'),
              Tab(text: 'BGV & Subsidiary Blocklist'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // TAB 1: Users & Staff RBAC
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                          decoration: const InputDecoration(
                            hintText: 'Search user by full name or email...',
                            prefixIcon: Icon(LucideIcons.search),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: () => ref.invalidate(adminUsersProvider),
                        child: const Text('Refresh'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: const [
                      ('all', 'All Users'),
                      ('seeker', 'Seekers'),
                      ('recruiter', 'Recruiters'),
                      ('staff', 'Admin Staff'),
                      ('suspended', 'Suspended'),
                    ].map((pair) {
                      return ChoiceChip(
                        label: Text(pair.$2),
                        selected: _roleFilter == pair.$1,
                        onSelected: (_) => setState(() => _roleFilter = pair.$1),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  usersAsync.when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
                    error: (e, _) => Center(child: Text('Failed to load users: $e')),
                    data: (allUsers) {
                      final filtered = allUsers.where((u) {
                        final status = u['account_status']?.toString() ?? 'active';
                        final activeRole = u['active_role']?.toString() ?? 'seeker';
                        final roles = List<Map<String, dynamic>>.from((u['user_roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)))
                            .map((e) => e['role'].toString())
                            .toList();

                        if (_roleFilter == 'suspended' && status != 'suspended') return false;
                        if (_roleFilter == 'seeker' && activeRole != 'seeker') return false;
                        if (_roleFilter == 'recruiter' && activeRole != 'recruiter') return false;
                        if (_roleFilter == 'staff' && !roles.any((r) => ['super_admin', 'admin', 'kyc_officer', 'moderator', 'finance_admin', 'support_agent'].contains(r))) {
                          return false;
                        }
                        if (_query.isEmpty) return true;
                        return (u['full_name']?.toString().toLowerCase().contains(_query) ?? false) ||
                            (u['email']?.toString().toLowerCase().contains(_query) ?? false);
                      }).toList();

                      if (filtered.isEmpty) {
                        return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No users match the active filter.')));
                      }
                      return Column(
                        children: filtered.map((u) {
                          final uid = u['id'].toString();
                          final status = u['account_status']?.toString() ?? 'active';
                          final roles = List<Map<String, dynamic>>.from((u['user_roles'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)))
                              .map((e) => e['role'].toString())
                              .toList();

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: CircleAvatar(
                                backgroundColor: status == 'active' ? NaukriColors.primaryBlueTint : NaukriColors.roseTint,
                                child: const Icon(LucideIcons.user, size: 18),
                              ),
                              title: Text('${u['full_name']} (${status.toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${u['email']} · Active: ${u['active_role']}'),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: roles
                                        .map((r) => Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                              decoration: BoxDecoration(color: NaukriColors.surfaceSoft, borderRadius: BorderRadius.circular(6)),
                                              child: Text(r, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                            ))
                                        .toList(),
                                  ),
                                ],
                              ),
                              trailing: PopupMenuButton<String>(
                                onSelected: (act) async {
                                  try {
                                    final repo = ref.read(adminRepositoryProvider);
                                    if (act == 'rbac') {
                                      await _showRbacDialog(u, List<String>.from(roles));
                                      return;
                                    } else if (act == 'suspend') {
                                      final ok = await showNaukriConfirmDialog(
                                        context,
                                        title: 'Suspend User Account?',
                                        message: 'Suspend ${u['full_name']} (${u['email']})? They will be locked out of portal actions immediately.',
                                        confirmLabel: 'Suspend User',
                                        destructive: true,
                                      );
                                      if (!ok) return;
                                      await repo.invokeGovernance(action: 'set_account_status', targetUserId: uid, status: 'suspended', reason: 'Admin suspension');
                                    } else if (act == 'activate') {
                                      await repo.invokeGovernance(action: 'set_account_status', targetUserId: uid, status: 'active', reason: 'Reactivated');
                                    } else if (act == 'dpdp') {
                                      final ok = await showNaukriConfirmDialog(
                                        context,
                                        title: 'DPDP Right-to-Erasure Anonymize?',
                                        message: 'Permanently anonymize personal data for ${u['full_name']} under DPDP Right to Erasure? This cannot be reversed.',
                                        confirmLabel: 'Anonymize Data',
                                        destructive: true,
                                      );
                                      if (!ok) return;
                                      await repo.invokeGovernance(action: 'dpdp_anonymize', targetUserId: uid, reason: 'DPDP Right to Erasure');
                                    }
                                    ref.invalidate(adminUsersProvider);
                                  } catch (e) {
                                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Governance error: $e')));
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'rbac', child: Text('Manage Staff RBAC Roles')),
                                  if (status == 'active')
                                    const PopupMenuItem(value: 'suspend', child: Text('Suspend User Account'))
                                  else
                                    const PopupMenuItem(value: 'activate', child: Text('Reactivate User Account')),
                                  const PopupMenuItem(value: 'dpdp', child: Text('DPDP Right-to-Erasure Anonymize')),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ],
              ),

              // TAB 2: Masked-PII Candidate Support Inspector & Quarantine
              candsAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error loading candidates: $e')),
                data: (cands) {
                  final quarantinedIds = Set<String>.from(
                    (quarantineAsync.value?['user_ids'] as List? ?? const []).map((e) => e.toString()),
                  );
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      const AdminHeaderBanner(
                        tag: 'MASKED PII SUPPORT VIEWER',
                        title: 'Candidate Profile Inspector & Resume Quarantine',
                        subtitle: 'Every "Preview Candidate UI" action redacts sensitive contact info and writes an immutable audit log.',
                      ),
                      const SizedBox(height: 14),
                      if (cands.isEmpty)
                        const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No candidate profiles found.'))))
                      else
                        ...cands.take(40).map((c) {
                          final prof = c['profiles'] is Map ? Map<String, dynamic>.from(c['profiles'] as Map) : null;
                          final uid = c['user_id'].toString();
                          final comp = ((c['completeness_score'] as num?) ?? 10).toInt();
                          final isQ = quarantinedIds.contains(uid);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 10,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  SizedBox(
                                    width: 360,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${prof?['full_name'] ?? 'Candidate'} (${_maskEmail(prof?['email']?.toString() ?? '')})',
                                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                                              ),
                                            ),
                                            if (isQ)
                                              const Chip(
                                                backgroundColor: NaukriColors.roseTint,
                                                label: Text('QUARANTINED', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: NaukriColors.rose)),
                                              ),
                                          ],
                                        ),
                                        Text('${c['headline'] ?? 'No headline'} · ${c['current_city_name'] ?? 'Location unset'} · $comp% Complete', style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                                        const SizedBox(height: 6),
                                        NaukriAnimatedProgressBar(progress: comp / 100.0, color: comp >= 80 ? NaukriColors.emerald : NaukriColors.primaryBlue, height: 5),
                                      ],
                                    ),
                                  ),
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        onPressed: () => _previewCandidateMaskedUi(c, prof),
                                        icon: const Icon(LucideIcons.eye, size: 15),
                                        label: const Text('Preview Candidate UI'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () async {
                                          final updated = Set<String>.from(quarantinedIds);
                                          if (isQ) {
                                            updated.remove(uid);
                                          } else {
                                            updated.add(uid);
                                          }
                                          await ref.read(adminRepositoryProvider).saveSystemSetting(
                                                'quarantined_profiles',
                                                {'user_ids': updated.toList()},
                                                description: 'Quarantined spam/keyword-stuffed candidate resumes',
                                              );
                                          ref.invalidate(adminSystemSettingProvider('quarantined_profiles'));
                                        },
                                        style: OutlinedButton.styleFrom(foregroundColor: isQ ? NaukriColors.emerald : NaukriColors.rose),
                                        child: Text(isQ ? 'Restore Profile' : 'Quarantine'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  );
                },
              ),

              // TAB 3: BGV Verification Overrides & Corporate Subsidiary Blocklist Map
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  const AdminSettingSwitchesCard(
                    settingKey: 'bgv_verification_rules',
                    title: 'Identity, Background Verification (BGV) & Assessment Badges',
                    subtitle: 'Control automated DigiLocker / PAN checks and percentile thresholds for Verified Skill Badges.',
                    options: [
                      (key: 'auto_badge_80_pct', label: 'Grant Verified Skill Badge on >= 80% Assessment Score', desc: 'Automatically surfaces Verified Badge to recruiters in Resdex.'),
                      (key: 'strict_photo_moderation', label: 'Run AI Safety Check on Uploaded Profile Photos', desc: 'Hold non-portrait or spam avatars prior to Resdex indexing.'),
                      (key: 'allow_manual_bgv_override', label: 'Enable Support Agent BGV Override Approvals', desc: 'Allow verified enterprise HR/BGV checks to elevate candidate trust tier.'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  subsidiaryAsync.when(
                    loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
                    error: (e, _) => Text('Error: $e'),
                    data: (cur) {
                      final list = List<Map<String, dynamic>>.from(
                        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                      );
                      return Column(
                        children: [
                          AdminHeaderBanner(
                            tag: 'PRIVACY BLOCKLIST GRAPH',
                            title: 'Corporate Parent-Subsidiary Blocklist Map',
                            subtitle: 'Automatically extend candidate company blocklist choices to wholly-owned subsidiaries and sister brands.',
                            actions: [
                              FilledButton.icon(
                                onPressed: () => _addSubsidiaryDialog(cur),
                                icon: const Icon(LucideIcons.plus, size: 15),
                                label: const Text('Link Subsidiary Group'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (list.isEmpty)
                            const Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No corporate parent-subsidiary mappings added yet.'))))
                          else
                            ...list.map((m) => Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    leading: const CircleAvatar(backgroundColor: NaukriColors.purpleTint, child: Icon(LucideIcons.shield, size: 16, color: NaukriColors.purple)),
                                    title: Text('${m['parent']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                    subtitle: Text('Linked Subsidiaries: ${m['subsidiaries']}'),
                                  ),
                                )),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
