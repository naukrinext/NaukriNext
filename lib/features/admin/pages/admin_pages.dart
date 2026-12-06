import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../providers/admin_providers.dart';

export 'admin_catalog_billing_pages.dart';
export 'admin_governance_pages.dart';

class AdminCommandCenterPage extends ConsumerWidget {
  const AdminCommandCenterPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(adminStatsProvider);
    final orgs = ref.watch(adminOrgsProvider).value ?? const [];
    final jobs = ref.watch(adminJobsProvider).value ?? const [];
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    final pendingOrgs = orgs.where((o) => o['kyc_status'] == 'pending').take(3).toList();
    final flaggedJobs = jobs.where((j) => j['status'] == 'pending_moderation' || ((j['moderation_risk_score'] as num?) ?? 0) >= 40).take(3).toList();

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(adminStatsProvider);
        ref.invalidate(adminOrgsProvider);
        ref.invalidate(adminJobsProvider);
        ref.invalidate(adminAuditLogsProvider);
      },
      child: ListView(
        padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 20),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF0F172A), Color(0xFF1E293B)]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 14,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ALLOCATED ADMIN OPERATIONS', style: TextStyle(color: Color(0xFF93C5FD), fontSize: 11.5, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    SizedBox(height: 5),
                    Text('Platform Governance, Trust & Marketplace Health', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => context.go('/admin/orgs'),
                      style: FilledButton.styleFrom(backgroundColor: NaukriColors.coralAccent),
                      icon: const Icon(LucideIcons.shieldCheck, size: 16),
                      label: const Text('Orgs & KYC Queue'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/admin/jobs'),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
                      icon: const Icon(LucideIcons.briefcase, size: 16),
                      label: const Text('Jobs & Scam Shield'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: tier == ScreenTier.mobile ? 1.5 : 2.1,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (_, i) {
                      final (title, val, icon, color) = cards[i];
                      final parsed = int.tryParse(val.trim());
                      return NaukriHoverSurface(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(icon, size: 18, color: color),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    title,
                                    style: const TextStyle(fontSize: 13, color: NaukriColors.slateText, fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (parsed != null)
                              NaukriAnimatedCounter(
                                value: parsed,
                                builder: (_, v) => Text('$v', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
                              )
                            else
                              Text(val, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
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
                                          child: Text(names[i], style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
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
                                        width: 32,
                                        color: [NaukriColors.primaryBlue, NaukriColors.emerald, NaukriColors.purple, NaukriColors.coralAccent][i],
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

          // Live Action Queues + Audit Snapshot
          if (pendingOrgs.isNotEmpty || flaggedJobs.isNotEmpty) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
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
              padding: const EdgeInsets.all(20),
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
                        TextButton(onPressed: () => context.go('/admin/settings'), child: const Text('Full Audit Log')),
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
        ],
      ),
    );
  }
}

class AdminOrgsKycPage extends ConsumerStatefulWidget {
  const AdminOrgsKycPage({super.key});

  @override
  ConsumerState<AdminOrgsKycPage> createState() => _AdminOrgsKycPageState();
}

class _AdminOrgsKycPageState extends ConsumerState<AdminOrgsKycPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _statusFilter = 'all';

  @override
  void dispose() {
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
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Updated $creditType balance to $newBal')));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
    deltaCtrl.dispose();
    reasonCtrl.dispose();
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
      await ref.read(adminRepositoryProvider).reviewKyc(orgId: orgId, decision: decision, note: noteCtrl.text.trim());
      ref.invalidate(adminOrgsProvider);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminAuditLogsProvider);
    }
    noteCtrl.dispose();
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
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return orgsAsync.when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('Error loading orgs: $e')),
      data: (orgs) {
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
                            Chip(
                              backgroundColor: kyc == 'verified'
                                  ? NaukriColors.emeraldTint
                                  : (kyc == 'rejected' || kyc == 'suspended' ? NaukriColors.roseTint : NaukriColors.amberTint),
                              label: Text(kyc.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('Domain: ${o['official_domain']} · Legal: ${o['legal_name']} · HQ: ${o['hq_city']} · ${o['company_type'] ?? ''}', style: const TextStyle(fontSize: 13.5, color: NaukriColors.slateText)),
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
                                  await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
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
    );
  }
}

class AdminJobsModerationPage extends ConsumerStatefulWidget {
  const AdminJobsModerationPage({super.key});

  @override
  ConsumerState<AdminJobsModerationPage> createState() => _AdminJobsModerationPageState();
}

class _AdminJobsModerationPageState extends ConsumerState<AdminJobsModerationPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _filter = 'all'; // all | flagged | pending_moderation | active | paused | rejected

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
      await ref.read(adminRepositoryProvider).moderateJob(jobId: jobId, status: status, note: noteCtrl.text.trim());
      ref.invalidate(adminJobsProvider);
      ref.invalidate(adminStatsProvider);
      ref.invalidate(adminAuditLogsProvider);
    }
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(adminJobsProvider);
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return jobsAsync.when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('Error loading jobs: $e')),
      data: (jobs) {
        final filtered = jobs.where((j) {
          final st = j['status']?.toString() ?? 'active';
          final risk = (j['moderation_risk_score'] as num?)?.toInt() ?? 0;
          if (_filter == 'flagged' && risk < 40 && st != 'pending_moderation') return false;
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
                  ('flagged', 'High Risk / Queue'),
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
                            Chip(
                              backgroundColor: risk >= 40 ? NaukriColors.roseTint : NaukriColors.canvas,
                              label: Text(
                                'Risk $risk · ${st.toUpperCase()}',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: risk >= 40 ? NaukriColors.rose : NaukriColors.slateText),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${j['work_mode']?.toString().toUpperCase() ?? ''} · ${j['job_type']?.toString() ?? ''} · Applicants: ${j['applicants_count'] ?? 0}',
                          style: const TextStyle(fontSize: 13, color: NaukriColors.mutedText),
                        ),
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
    );
  }
}

class AdminUsersGovernancePage extends ConsumerStatefulWidget {
  const AdminUsersGovernancePage({super.key});

  @override
  ConsumerState<AdminUsersGovernancePage> createState() => _AdminUsersGovernancePageState();
}

class _AdminUsersGovernancePageState extends ConsumerState<AdminUsersGovernancePage> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _roleFilter = 'all';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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

    return ListView(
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
                            await repo.invokeGovernance(action: 'set_account_status', targetUserId: uid, status: 'suspended', reason: 'Admin suspension');
                          } else if (act == 'activate') {
                            await repo.invokeGovernance(action: 'set_account_status', targetUserId: uid, status: 'active', reason: 'Reactivated');
                          } else if (act == 'dpdp') {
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
    );
  }
}
