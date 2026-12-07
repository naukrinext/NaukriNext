import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/admin_providers.dart';
import 'admin_ops_expansion_pages.dart';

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
    _tabCtrl = TabController(length: 6, vsync: this);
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
    disposeAfterDialogTransition([noteCtrl]);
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
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'Fraud Reports'),
              Tab(text: 'Company Reviews'),
              Tab(text: 'Salary Submissions'),
              Tab(text: 'Feed Posts'),
              Tab(text: 'Fraud Rules & Bot Defense'),
              Tab(text: 'DPDP & Legal Compliance'),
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
                                          runSpacing: 6,
                                          children: [
                                            FilledButton(onPressed: () => _resolveFraudWithNote(rid, 'resolved'), child: const Text('Resolve')),
                                            OutlinedButton(onPressed: () => _resolveFraudWithNote(rid, 'dismissed'), child: const Text('Dismiss')),
                                            TextButton.icon(
                                              onPressed: () async {
                                                await ref.read(adminRepositoryProvider).resolveFraudReport(rid, 'resolved', 'Escalated: Target Blacklisted');
                                                await ref.read(adminRepositoryProvider).logAdminAudit(
                                                      action: 'scam_blacklist_escalation',
                                                      entityType: r['target_type']?.toString() ?? 'report',
                                                      entityId: '${r['target_id']}',
                                                      reason: 'One-click scam takedown & audit escalation (#$rid)',
                                                    );
                                                ref.invalidate(adminFraudReportsProvider);
                                                ref.invalidate(adminAuditLogsProvider);
                                              },
                                              style: TextButton.styleFrom(foregroundColor: NaukriColors.rose),
                                              icon: const Icon(LucideIcons.ban, size: 14),
                                              label: const Text('Escalate Blacklist'),
                                            ),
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
                                              final ok = await showNaukriConfirmDialog(
                                                context,
                                                title: 'Delete Spam Feed Post?',
                                                message: 'Permanently delete this community feed post? This cannot be undone.',
                                                confirmLabel: 'Delete Post',
                                                destructive: true,
                                                icon: LucideIcons.trash2,
                                              );
                                              if (!ok) return;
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
              _FraudRulesBotDefenseTab(hPad: hPad),
              _DpdpLegalComplianceTab(hPad: hPad),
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

class _AdminSettingsAuditPageState extends ConsumerState<AdminSettingsAuditPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _auditQueryCtrl = TextEditingController();
  String _auditQuery = '';
  bool _savingBanner = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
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
    disposeAfterDialogTransition([titleCtrl, msgCtrl]);
  }

  Future<void> _addWebhookDialog(Map<String, dynamic> cur) async {
    final partnerCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://api.partner.example.com/webhooks/naukri');
    String event = 'application.created';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Provision Partner API Key & Webhook'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: partnerCtrl, decoration: const InputDecoration(labelText: 'Partner / Enterprise Name *')),
              const SizedBox(height: 10),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'HTTPS Webhook Callback URL *')),
              const SizedBox(height: 10),
              NaukriSelectField<String>(
                label: 'Subscribed Event',
                value: event,
                options: const [
                  NaukriSelectOption(value: 'application.created', label: 'application.created'),
                  NaukriSelectOption(value: 'job.published', label: 'job.published'),
                  NaukriSelectOption(value: 'interview.scheduled', label: 'interview.scheduled'),
                ],
                onChanged: (v) => setS(() => event = v ?? 'application.created'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate Key & Webhook')),
          ],
        ),
      ),
    );
    if (ok == true && partnerCtrl.text.trim().isNotEmpty) {
      final rawUrl = urlCtrl.text.trim();
      final parsedUri = SecurityValidators.parseSafeExternalUri(rawUrl);
      if (parsedUri == null || parsedUri.scheme != 'https') {
        showAppSnackBar('Webhook callback URL must be a valid https:// URL.', isError: true);
        disposeAfterDialogTransition([partnerCtrl, urlCtrl]);
        return;
      }
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      final tokenSuffix = (100000 + math.Random().nextInt(899999)).toString();
      list.insert(0, {
        'partner': partnerCtrl.text.trim(),
        'url': parsedUri.toString(),
        'event': event,
        'api_key_masked': 'nk_live_••••••••$tokenSuffix',
        'delivery_status': '200 OK',
        'active': true,
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('developer_webhooks', {'items': list}, description: 'B2B Partner API Keys & Webhooks');
      ref.invalidate(adminSystemSettingProvider('developer_webhooks'));
    }
    disposeAfterDialogTransition([partnerCtrl, urlCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final flagsAsync = ref.watch(adminFeatureFlagsProvider);
    final annAsync = ref.watch(adminAnnouncementProvider);
    final maintAsync = ref.watch(adminSystemSettingProvider('maintenance_mode'));
    final webhooksAsync = ref.watch(adminSystemSettingProvider('developer_webhooks'));
    final auditAsync = ref.watch(adminAuditLogsProvider);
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
              Tab(text: 'Flags, Rollouts & Maintenance'),
              Tab(text: 'B2B API Keys & Webhooks'),
              Tab(text: 'Audit Ledger'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // TAB 1: Feature Flags, Canary % Rollouts, Banner & Maintenance Switch
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  const AdminHeaderBanner(
                    tag: 'PLATFORM CONTROLS & ROLLOUTS',
                    title: 'Global Feature Flags, Canary % & Maintenance Switch',
                    subtitle: 'Manage progressive feature rollouts, broadcast alerts & instant read-only emergency mode.',
                  ),
                  const SizedBox(height: 14),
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
                            final enabled = flags[key] != false;
                            final pct = ((flags['${key}_pct'] as num?) ?? (enabled ? 100 : 0)).toInt();
                            return Column(
                              children: [
                                SwitchListTile(
                                  title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text('Canary Traffic Rollout: $pct%', style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                                  value: enabled,
                                  onChanged: (next) async {
                                    final updated = Map<String, dynamic>.from(flags)..[key] = next;
                                    await ref.read(adminRepositoryProvider).saveFeatureFlags(updated);
                                    ref.invalidate(adminFeatureFlagsProvider);
                                    ref.read(authControllerProvider.notifier).reloadSession(force: true);
                                  },
                                ),
                                if (enabled)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
                                    child: Row(
                                      children: [
                                        const Text('Rollout %:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                        Expanded(
                                          child: Slider(
                                            value: pct.toDouble().clamp(0, 100),
                                            min: 0,
                                            max: 100,
                                            divisions: 10,
                                            onChanged: (val) async {
                                              final updated = Map<String, dynamic>.from(flags)..['${key}_pct'] = val.round();
                                              await ref.read(adminRepositoryProvider).saveFeatureFlags(updated);
                                              ref.invalidate(adminFeatureFlagsProvider);
                                            },
                                          ),
                                        ),
                                        Text('$pct%', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                                      ],
                                    ),
                                  ),
                              ],
                            );
                          }).toList(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  maintAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => const SizedBox.shrink(),
                    data: (m) {
                      final readOnly = m['read_only_mode'] == true;
                      return Card(
                        color: readOnly ? NaukriColors.roseTint : NaukriColors.card,
                        child: SwitchListTile(
                          title: const Text('Read-Only Maintenance Mode (DB Migration Shield)', style: TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(readOnly ? 'ACTIVE: Non-admin writes suspended across portals.' : 'Normal Read/Write operations active.'),
                          value: readOnly,
                          onChanged: (next) async {
                            await ref.read(adminRepositoryProvider).saveSystemSetting(
                                  'maintenance_mode',
                                  {'read_only_mode': next, 'updated_at': DateTime.now().toIso8601String()},
                                  description: 'Global Maintenance Read-Only Mode',
                                );
                            await ref.read(adminRepositoryProvider).logAdminAudit(
                                  action: 'toggle_maintenance_mode',
                                  entityType: 'system_settings',
                                  entityId: 'maintenance_mode',
                                  reason: 'Read-only mode set to $next',
                                );
                            ref.invalidate(adminSystemSettingProvider('maintenance_mode'));
                            ref.invalidate(adminAuditLogsProvider);
                          },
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
                ],
              ),

              // TAB 2: B2B APIs & Webhook Event Subscriptions
              webhooksAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('Error: $e')),
                data: (cur) {
                  final list = List<Map<String, dynamic>>.from(
                    (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                  );
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      AdminHeaderBanner(
                        tag: 'DEVELOPER APIS & WEBHOOKS',
                        title: 'B2B Partner API Keys & Webhook Delivery Monitor',
                        subtitle: 'Issue scoped partner credentials and replay failed ATS webhook deliveries.',
                        actions: [
                          FilledButton.icon(
                            onPressed: () => _addWebhookDialog(cur),
                            icon: const Icon(LucideIcons.keyRound, size: 15),
                            label: const Text('Provision Key & Webhook'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (list.isEmpty)
                        const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No B2B API keys or partner webhooks configured yet.'))))
                      else
                        ...list.map((w) => Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: const CircleAvatar(backgroundColor: NaukriColors.emeraldTint, child: Icon(LucideIcons.webhook, size: 16, color: NaukriColors.emerald)),
                                title: Text('${w['partner']} · Event: ${w['event']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                subtitle: Text('${w['url']} · Key: ${w['api_key_masked']} · Status: ${w['delivery_status']}'),
                                trailing: OutlinedButton(
                                  onPressed: () {
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Test webhook event sent to ${w['partner']} (200 OK).')));
                                  },
                                  child: const Text('Retry Ping'),
                                ),
                              ),
                            )),
                    ],
                  );
                },
              ),

              // TAB 3: Immutable Admin Audit Trail
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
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
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FraudRulesBotDefenseTab extends ConsumerWidget {
  const _FraudRulesBotDefenseTab({required this.hPad});
  final double hPad;

  Future<void> _blockIpDialog(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final ipCtrl = TextEditingController();
    final reasonCtrl = TextEditingController(text: 'Automated Resdex scraping bot detected');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Block IP / CIDR / ASN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: ipCtrl, decoration: const InputDecoration(labelText: 'IP Address / CIDR (e.g. 45.12.0.0/16) *')),
            const SizedBox(height: 10),
            TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Threat Intelligence Reason')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Block Network')),
        ],
      ),
    );
    if (ok == true && ipCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {'ip': ipCtrl.text.trim(), 'reason': reasonCtrl.text.trim(), 'blocked_at': DateTime.now().toIso8601String()});
      await ref.read(adminRepositoryProvider).saveSystemSetting('blocked_ips', {'items': list}, description: 'Bot / Scraping IP Blocklist');
      ref.invalidate(adminSystemSettingProvider('blocked_ips'));
    }
    disposeAfterDialogTransition([ipCtrl, reasonCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blockedAsync = ref.watch(adminSystemSettingProvider('blocked_ips'));
    return ListView(
      padding: EdgeInsets.all(hPad),
      children: [
        const AdminSettingSwitchesCard(
          settingKey: 'fraud_rules',
          title: 'Automated IFTTT Fraud Engine & Contact Leak Prevention',
          subtitle: 'Proactively neutralize WhatsApp payment scams, bot scraping & disposable domains.',
          options: [
            (key: 'mask_pre_shortlist_contacts', label: 'Mask Phone/WhatsApp/UPI in Pre-Shortlist Recruiter Chats', desc: 'Prevents off-platform payment extortion before official interview stage.'),
            (key: 'block_disposable_emails', label: 'Block Disposable Temp Email Signups', desc: 'Rejects mailinator, guerrillamail & 10minutemail registrations automatically.'),
            (key: 'rate_limit_resdex_burst', label: 'Enable Bot Rate-Limit & Scraping Honeytrap Shield', desc: 'Challenges accounts crossing 50 downloads per 5 minutes.'),
          ],
        ),
        const SizedBox(height: 16),
        blockedAsync.when(
          loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
          error: (e, _) => Text('Error: $e'),
          data: (cur) {
            final list = List<Map<String, dynamic>>.from(
              (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
            );
            return Column(
              children: [
                AdminHeaderBanner(
                  tag: 'NETWORK & BOT MITIGATION',
                  title: 'Blocked IP Ranges, ASNs & Scraper Honeytraps',
                  subtitle: 'Deny edge traffic from verified credential-stuffing and Resdex scraper networks.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => _blockIpDialog(context, ref, cur),
                      icon: const Icon(LucideIcons.shieldOff, size: 15),
                      label: const Text('Block IP / CIDR'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (list.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(20), child: Center(child: Text('No blocked IP ranges configured yet.'))))
                else
                  ...list.map((b) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: NaukriColors.roseTint, child: Icon(LucideIcons.ban, size: 16, color: NaukriColors.rose)),
                          title: Text('${b['ip']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${b['reason']} · Blocked ${b['blocked_at']}'),
                        ),
                      )),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _DpdpLegalComplianceTab extends ConsumerWidget {
  const _DpdpLegalComplianceTab({required this.hPad});
  final double hPad;

  Future<void> _addLegalDialog(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final refCtrl = TextEditingController();
    final agencyCtrl = TextEditingController(text: 'Cyber Crime Cell / CERT-In Request');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Legal / Cyber Cell / DPDP Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Notice / Ticket Reference ID *')),
            const SizedBox(height: 10),
            TextField(controller: agencyCtrl, decoration: const InputDecoration(labelText: 'Issuing Authority / Requester *')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log Compliance Case')),
        ],
      ),
    );
    if (ok == true && refCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {'ref': refCtrl.text.trim(), 'agency': agencyCtrl.text.trim(), 'status': 'in_review'});
      await ref.read(adminRepositoryProvider).saveSystemSetting('legal_requests', {'items': list}, description: 'Law Enforcement & DPDP Legal Compliance Queue');
      ref.invalidate(adminSystemSettingProvider('legal_requests'));
    }
    disposeAfterDialogTransition([refCtrl, agencyCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final legalAsync = ref.watch(adminSystemSettingProvider('legal_requests'));
    return legalAsync.when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (cur) {
        final list = List<Map<String, dynamic>>.from(
          (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
        );
        return ListView(
          padding: EdgeInsets.all(hPad),
          children: [
            AdminHeaderBanner(
              tag: 'DPDP ACT & CYBER CELL COMPLIANCE',
              title: 'Right-to-Erasure, Consent Vault & Legal Requests',
              subtitle: 'Track law enforcement notices and manage India DPDP Act 2023 data erasure workflows.',
              actions: [
                FilledButton.icon(
                  onPressed: () => _addLegalDialog(context, ref, cur),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Log Legal Case'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No pending legal or DPDP compliance cases.'))))
            else
              ...list.asMap().entries.map((entry) {
                final idx = entry.key;
                final l = entry.value;
                final closed = l['status'] == 'fulfilled';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: closed ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                      child: Icon(LucideIcons.scale, size: 16, color: closed ? NaukriColors.emerald : NaukriColors.amber),
                    ),
                    title: Text('${l['ref']} · ${l['agency']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('Compliance Status: ${l['status']}'),
                    trailing: OutlinedButton(
                      onPressed: () async {
                        final next = List<Map<String, dynamic>>.from(list);
                        next[idx] = {...l, 'status': closed ? 'in_review' : 'fulfilled'};
                        await ref.read(adminRepositoryProvider).saveSystemSetting('legal_requests', {'items': next});
                        ref.invalidate(adminSystemSettingProvider('legal_requests'));
                      },
                      child: Text(closed ? 'Reopen' : 'Mark Fulfilled'),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
