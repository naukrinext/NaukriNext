import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/admin_providers.dart';

class AdminModerationInboxPage extends ConsumerStatefulWidget {
  const AdminModerationInboxPage({super.key});

  @override
  ConsumerState<AdminModerationInboxPage> createState() => _AdminModerationInboxPageState();
}

class _AdminModerationInboxPageState extends ConsumerState<AdminModerationInboxPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolveFraudWithNote(int rid, String status) async {
    final noteCtrl = TextEditingController(text: status == 'resolved' ? 'Investigated & resolved by Trust Ops' : 'Dismissed after review');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${status == 'resolved' ? 'Resolve' : 'Update'} Fraud Report #$rid'),
        content: TextField(controller: noteCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Resolution Note')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(adminRepositoryProvider).resolveFraudReport(rid, status, noteCtrl.text.trim());
      ref.invalidate(adminFraudReportsProvider);
      ref.invalidate(adminStatsProvider);
    }
    noteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
              Tab(text: 'Fraud Reports'),
              Tab(text: 'Company Reviews'),
              Tab(text: 'Salary Submissions'),
              Tab(text: 'Feed Posts'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              ref.watch(adminFraudReportsProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (reports) => reports.isEmpty
                        ? const NaukriEmptyState(
                            icon: LucideIcons.shieldCheck,
                            title: 'Zero Fraud Reports Open',
                            subtitle: 'Marketplace anti-scam queue is currently clean.',
                          )
                        : ListView.builder(
                            padding: EdgeInsets.all(hPad),
                            itemCount: reports.length,
                            itemBuilder: (_, i) {
                              final r = reports[i];
                              final rid = (r['id'] as num).toInt();
                              final st = r['status']?.toString() ?? 'open';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(LucideIcons.shieldAlert, color: st == 'open' ? NaukriColors.rose : NaukriColors.emerald),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '${r['target_type'].toString().toUpperCase()} #${r['target_id']} · ${r['reason']}',
                                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                            ),
                                          ),
                                          Chip(label: Text(st.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700))),
                                        ],
                                      ),
                                      if ((r['details']?.toString() ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(r['details'].toString(), style: const TextStyle(color: NaukriColors.slateText)),
                                      ],
                                      if (st == 'open' || st == 'investigating') ...[
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 8,
                                          children: [
                                            FilledButton(onPressed: () => _resolveFraudWithNote(rid, 'resolved'), child: const Text('Resolve')),
                                            OutlinedButton(onPressed: () => _resolveFraudWithNote(rid, 'dismissed'), child: const Text('Dismiss')),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
              ref.watch(adminReviewsProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (reviews) => reviews.isEmpty
                        ? const NaukriEmptyState(icon: LucideIcons.messageSquare, title: 'No Company Reviews Yet', subtitle: 'Employee reviews appear here for moderation.')
                        : ListView.builder(
                            padding: EdgeInsets.all(hPad),
                            itemCount: reviews.length,
                            itemBuilder: (_, i) {
                              final rv = reviews[i];
                              final orgName = (rv['organizations'] as Map?)?['name']?.toString() ?? 'Org #${rv['organization_id']}';
                              final st = rv['moderation_status']?.toString() ?? 'approved';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(child: Text('$orgName · ${rv['role_title']} (${rv['overall_rating']} ★)', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                                          Chip(label: Text(st.toUpperCase())),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text('Pros: ${rv['pros']}'),
                                      Text('Cons: ${rv['cons']}', style: const TextStyle(color: NaukriColors.mutedText)),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          if (st != 'approved')
                                            FilledButton(
                                              onPressed: () async {
                                                await ref.read(adminRepositoryProvider).moderateReview((rv['id'] as num).toInt(), 'approved');
                                                ref.invalidate(adminReviewsProvider);
                                              },
                                              style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                                              child: const Text('Approve'),
                                            ),
                                          if (st != 'rejected')
                                            OutlinedButton(
                                              onPressed: () async {
                                                await ref.read(adminRepositoryProvider).moderateReview((rv['id'] as num).toInt(), 'rejected');
                                                ref.invalidate(adminReviewsProvider);
                                              },
                                              style: OutlinedButton.styleFrom(foregroundColor: NaukriColors.rose),
                                              child: const Text('Reject UGC'),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
              ref.watch(adminSalariesProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (sals) => sals.isEmpty
                        ? const NaukriEmptyState(icon: LucideIcons.indianRupee, title: 'No Salary Submissions', subtitle: 'Reported CTC entries appear here for verification.')
                        : ListView.builder(
                            padding: EdgeInsets.all(hPad),
                            itemCount: sals.length,
                            itemBuilder: (_, i) {
                              final s = sals[i];
                              final orgName = (s['organizations'] as Map?)?['name']?.toString() ?? 'Org #${s['organization_id']}';
                              final st = s['moderation_status']?.toString() ?? 'approved';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  title: Text('${s['role_title']} · $orgName', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('${s['city']} · ${s['experience_years']} yrs · Total CTC: ${NaukriFormatters.formatSingleCtcInr((s['total_ctc'] as num?) ?? 0)}'),
                                  trailing: PopupMenuButton<String>(
                                    onSelected: (next) async {
                                      await ref.read(adminRepositoryProvider).moderateSalary((s['id'] as num).toInt(), next);
                                      ref.invalidate(adminSalariesProvider);
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'approved', child: Text('Approve Salary')),
                                      PopupMenuItem(value: 'rejected', child: Text('Reject Salary')),
                                    ],
                                    child: Chip(label: Text(st.toUpperCase())),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
              ref.watch(adminFeedPostsProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (posts) => posts.isEmpty
                        ? const NaukriEmptyState(icon: LucideIcons.rss, title: 'No Feed Posts Yet', subtitle: 'Company social posts will show up here for governance.')
                        : ListView.builder(
                            padding: EdgeInsets.all(hPad),
                            itemCount: posts.length,
                            itemBuilder: (_, i) {
                              final p = posts[i];
                              final pid = (p['id'] as num).toInt();
                              final orgName = (p['organizations'] as Map?)?['name']?.toString() ?? 'Company';
                              final pub = p['is_published'] == true;
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(child: Text('${p['title']} · $orgName', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                                          Chip(label: Text(pub ? 'PUBLISHED' : 'HIDDEN')),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(p['body']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          OutlinedButton(
                                            onPressed: () async {
                                              await ref.read(adminRepositoryProvider).moderateFeedPost(pid, !pub);
                                              ref.invalidate(adminFeedPostsProvider);
                                            },
                                            child: Text(pub ? 'Unpublish Post' : 'Republish Post'),
                                          ),
                                          TextButton(
                                            onPressed: () async {
                                              await ref.read(adminRepositoryProvider).deleteFeedPost(pid);
                                              ref.invalidate(adminFeedPostsProvider);
                                            },
                                            style: TextButton.styleFrom(foregroundColor: NaukriColors.rose),
                                            child: const Text('Delete Spam'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class AdminSettingsAuditPage extends ConsumerStatefulWidget {
  const AdminSettingsAuditPage({super.key});

  @override
  ConsumerState<AdminSettingsAuditPage> createState() => _AdminSettingsAuditPageState();
}

class _AdminSettingsAuditPageState extends ConsumerState<AdminSettingsAuditPage> {
  final _auditQueryCtrl = TextEditingController();
  String _auditQuery = '';
  bool _savingBanner = false;

  @override
  void dispose() {
    _auditQueryCtrl.dispose();
    super.dispose();
  }

  Future<void> _editAnnouncementDialog(Map<String, dynamic> cur) async {
    bool enabled = cur['enabled'] == true;
    final titleCtrl = TextEditingController(text: cur['title']?.toString() ?? '');
    final msgCtrl = TextEditingController(text: cur['message']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Platform Broadcast Banner'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Enable Live Announcement'),
                value: enabled,
                onChanged: (v) => setS(() => enabled = v),
              ),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Headline')),
              const SizedBox(height: 10),
              TextField(controller: msgCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Broadcast Message')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Setting')),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() => _savingBanner = true);
      try {
        await ref.read(adminRepositoryProvider).savePlatformAnnouncement(
              enabled: enabled,
              title: titleCtrl.text,
              message: msgCtrl.text,
            );
        ref.invalidate(adminAnnouncementProvider);
      } finally {
        if (mounted) setState(() => _savingBanner = false);
      }
    }
    titleCtrl.dispose();
    msgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flagsAsync = ref.watch(adminFeatureFlagsProvider);
    final annAsync = ref.watch(adminAnnouncementProvider);
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return ListView(
      padding: EdgeInsets.all(hPad),
      children: [
        const Text('Global Platform Controls & Feature Flags', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        flagsAsync.when(
          loading: () => const NaukriSkeletonBox(height: 140, borderRadius: 16),
          error: (e, _) => Text('Error loading flags: $e'),
          data: (flags) {
            final keys = [
              ('ai_rex_enabled', 'Enable AI REX Conversational Search'),
              ('blind_hiring_enabled', 'Enable Blind Hiring Masking'),
              ('campus_zone_enabled', 'Enable Naukri Campus Zone'),
              ('qr_walkins_enabled', 'Enable QR Walk-In Drives'),
              ('strict_scam_shield', 'Strict Anti-Scam & Fraud Keyword Shield'),
            ];
            return Card(
              child: Column(
                children: keys.map((k) {
                  final (key, label) = k;
                  return SwitchListTile(
                    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    value: flags[key] != false,
                    onChanged: (next) async {
                      final updated = Map<String, dynamic>.from(flags)..[key] = next;
                      await ref.read(adminRepositoryProvider).saveFeatureFlags(updated);
                      ref.invalidate(adminFeatureFlagsProvider);
                      ref.read(authControllerProvider.notifier).reloadSession(force: true);
                    },
                  );
                }).toList(),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        annAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (ann) {
            final enabled = ann['enabled'] == true;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: enabled ? NaukriColors.primaryBlueTint : NaukriColors.canvas,
                  child: Icon(LucideIcons.megaphone, color: enabled ? NaukriColors.primaryBlue : NaukriColors.mutedText),
                ),
                title: Text(
                  enabled ? (ann['title']?.toString().isNotEmpty == true ? ann['title'].toString() : 'Broadcast Active') : 'Platform Broadcast Banner (Off)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(ann['message']?.toString().isNotEmpty == true ? ann['message'].toString() : 'Configure global notice stored in system_settings.'),
                trailing: FilledButton(
                  onPressed: _savingBanner ? null : () => _editAnnouncementDialog(ann),
                  child: const Text('Configure'),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(child: Text('Immutable Admin Audit Trail', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            IconButton(icon: const Icon(LucideIcons.refreshCw, size: 18), onPressed: () => ref.invalidate(adminAuditLogsProvider)),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _auditQueryCtrl,
          onChanged: (v) => setState(() => _auditQuery = v.trim().toLowerCase()),
          decoration: const InputDecoration(
            hintText: 'Filter logs by action, entity type, or reason...',
            prefixIcon: Icon(LucideIcons.search),
          ),
        ),
        const SizedBox(height: 12),
        auditAsync.when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Text('Error: $e'),
          data: (logs) {
            final filtered = _auditQuery.isEmpty
                ? logs
                : logs.where((l) {
                    return l['action'].toString().toLowerCase().contains(_auditQuery) ||
                        l['entity_type'].toString().toLowerCase().contains(_auditQuery) ||
                        (l['reason']?.toString().toLowerCase().contains(_auditQuery) ?? false);
                  }).toList();
            if (filtered.isEmpty) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No audit entries match.')));
            }
            return Column(
              children: filtered.map((l) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(LucideIcons.lock, size: 17, color: NaukriColors.navyInk),
                    title: Text('${l['action']} · ${l['entity_type']} #${l['entity_id']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('Reason: ${l['reason'] ?? '-'} · ${l['created_at']}'),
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
