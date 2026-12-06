import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/admin_providers.dart';

/// Shared crisp pure-white card wrapping persisted boolean switches in `system_settings`.
class AdminSettingSwitchesCard extends ConsumerWidget {
  const AdminSettingSwitchesCard({
    super.key,
    required this.settingKey,
    required this.title,
    required this.subtitle,
    required this.options,
    this.defaultTrue = true,
  });

  final String settingKey;
  final String title;
  final String subtitle;
  final List<({String key, String label, String desc})> options;
  final bool defaultTrue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminSystemSettingProvider(settingKey));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(fontSize: 12.5, color: NaukriColors.mutedText)),
            const SizedBox(height: 10),
            async.when(
              loading: () => const NaukriSkeletonBox(height: 100, borderRadius: 12),
              error: (e, _) => Text('Error: $e'),
              data: (cur) {
                return Column(
                  children: options.map((opt) {
                    final val = cur.containsKey(opt.key) ? (cur[opt.key] == true) : defaultTrue;
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(opt.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                      subtitle: Text(opt.desc, style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                      value: val,
                      onChanged: (next) async {
                        final updated = Map<String, dynamic>.from(cur)..[opt.key] = next;
                        await ref.read(adminRepositoryProvider).saveSystemSetting(
                              settingKey,
                              updated,
                              description: title,
                            );
                        await ref.read(adminRepositoryProvider).logAdminAudit(
                              action: 'update_setting_$settingKey',
                              entityType: 'system_settings',
                              entityId: settingKey,
                              reason: '${opt.label} set to $next',
                              diffAfter: {opt.key: next},
                            );
                        ref.invalidate(adminSystemSettingProvider(settingKey));
                        ref.invalidate(adminAuditLogsProvider);
                      },
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared pure-white section header strip for Admin pages.
class AdminHeaderBanner extends StatelessWidget {
  const AdminHeaderBanner({
    super.key,
    required this.tag,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  });

  final String tag;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final whiteButtonsTheme = Theme.of(context).copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: NaukriColors.primaryBlue,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [NaukriColors.heroNavyDark, NaukriColors.heroBlueMid, NaukriColors.primaryBlue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  tag,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.6),
                ),
              ),
              const SizedBox(height: 8),
              Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
              const SizedBox(height: 3),
              Text(subtitle, style: TextStyle(fontSize: 13, color: Colors.white.withValues(alpha: 0.88))),
            ],
          ),
          if (actions.isNotEmpty)
            Theme(
              data: whiteButtonsTheme,
              child: Wrap(spacing: 10, runSpacing: 8, children: actions),
            ),
        ],
      ),
    );
  }
}

// =========================================================================
// MODULE 8: OMNICHANNEL COMMUNICATION, DLT & THROTTLING ENGINE
// =========================================================================
class AdminCommsEnginePage extends ConsumerStatefulWidget {
  const AdminCommsEnginePage({super.key});

  @override
  ConsumerState<AdminCommsEnginePage> createState() => _AdminCommsEnginePageState();
}

class _AdminCommsEnginePageState extends ConsumerState<AdminCommsEnginePage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _addTemplateDialog(Map<String, dynamic> cur) async {
    final nameCtrl = TextEditingController();
    final dltCtrl = TextEditingController();
    final peCtrl = TextEditingController(text: '1201159876543210000');
    final bodyCtrl = TextEditingController(text: 'Hi {{name}}, your application for {{role}} at {{company}} was shortlisted!');
    String channel = 'sms';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Notification / DLT Template'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NaukriSelectField<String>(
                    label: 'Delivery Channel',
                    value: channel,
                    options: const [
                      NaukriSelectOption(value: 'sms', label: 'SMS (TRAI DLT Registered)'),
                      NaukriSelectOption(value: 'whatsapp', label: 'WhatsApp Business API'),
                      NaukriSelectOption(value: 'email', label: 'Transactional Email (SES/SendGrid)'),
                      NaukriSelectOption(value: 'push', label: 'Mobile Push (FCM / APNs)'),
                    ],
                    onChanged: (v) => setS(() => channel = v ?? 'sms'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Template Name *')),
                  const SizedBox(height: 10),
                  if (channel == 'sms') ...[
                    TextField(controller: peCtrl, decoration: const InputDecoration(labelText: 'TRAI DLT Entity PE ID')),
                    const SizedBox(height: 10),
                    TextField(controller: dltCtrl, decoration: const InputDecoration(labelText: 'TRAI DLT Template ID')),
                    const SizedBox(height: 10),
                  ],
                  TextField(controller: bodyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Message Content ({{variables}})')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Template')),
          ],
        ),
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch,
        'channel': channel,
        'name': nameCtrl.text.trim(),
        'dlt_pe_id': channel == 'sms' ? peCtrl.text.trim() : null,
        'dlt_template_id': channel == 'sms' ? dltCtrl.text.trim() : null,
        'body': bodyCtrl.text.trim(),
        'active': true,
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('comms_templates', {'items': list}, description: 'Omnichannel & DLT Templates');
      ref.invalidate(adminSystemSettingProvider('comms_templates'));
    }
    nameCtrl.dispose();
    dltCtrl.dispose();
    peCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _addSuppressionOrAbDialog(String settingKey, String title, String labelA, String labelB) async {
    final aCtrl = TextEditingController();
    final bCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: aCtrl, decoration: InputDecoration(labelText: labelA)),
            const SizedBox(height: 10),
            TextField(controller: bCtrl, decoration: InputDecoration(labelText: labelB)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && aCtrl.text.trim().isNotEmpty) {
      final cur = await ref.read(adminSystemSettingProvider(settingKey).future);
      final items = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      items.insert(0, {'primary': aCtrl.text.trim(), 'secondary': bCtrl.text.trim(), 'at': DateTime.now().toIso8601String()});
      await ref.read(adminRepositoryProvider).saveSystemSetting(settingKey, {...cur, 'items': items});
      ref.invalidate(adminSystemSettingProvider(settingKey));
    }
    aCtrl.dispose();
    bCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;
    final tmplAsync = ref.watch(adminSystemSettingProvider('comms_templates'));
    final suppressAsync = ref.watch(adminSystemSettingProvider('comms_suppression'));
    final abAsync = ref.watch(adminSystemSettingProvider('comms_ab_tests'));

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
              Tab(text: 'Templates & TRAI DLT'),
              Tab(text: 'Throttling & Suppression'),
              Tab(text: 'Digest A/B Experiments'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              tmplAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('$e')),
                data: (data) {
                  final items = List<Map<String, dynamic>>.from(
                    (data['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                  );
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      AdminHeaderBanner(
                        tag: '8.1 OMNICHANNEL TEMPLATES',
                        title: 'Email, SMS (DLT), WhatsApp & Push Templates',
                        subtitle: 'Manage dynamic transactional variables & TRAI DLT compliance IDs.',
                        actions: [
                          FilledButton.icon(
                            onPressed: () => _addTemplateDialog(data),
                            icon: const Icon(LucideIcons.plus, size: 15),
                            label: const Text('Add Template'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (items.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: NaukriEmptyState(
                              icon: LucideIcons.send,
                              title: 'No Custom Comms Templates Yet',
                              subtitle: 'Add DLT-approved SMS, WhatsApp, or Job Digest templates to enforce consistent delivery.',
                              action: FilledButton(onPressed: () => _addTemplateDialog(data), child: const Text('Create First Template')),
                            ),
                          ),
                        )
                      else
                        ...items.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final t = entry.value;
                          final active = t['active'] != false;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: SwitchListTile(
                              title: Text('${t['name']} (${t['channel'].toString().toUpperCase()})', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${t['body']}'
                                '${t['dlt_template_id'] != null && t['dlt_template_id'].toString().isNotEmpty ? '\nDLT PE: ${t['dlt_pe_id']} · TID: ${t['dlt_template_id']}' : ''}',
                              ),
                              value: active,
                              onChanged: (next) async {
                                items[idx]['active'] = next;
                                await ref.read(adminRepositoryProvider).saveSystemSetting('comms_templates', {'items': items});
                                ref.invalidate(adminSystemSettingProvider('comms_templates'));
                              },
                            ),
                          );
                        }),
                    ],
                  );
                },
              ),
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  const AdminSettingSwitchesCard(
                    settingKey: 'comms_throttling',
                    title: '8.2 Delivery Frequency Capping & Quiet Hours',
                    subtitle: 'Protect sender reputation across SES, WhatsApp Business & TRAI SMS routes.',
                    options: [
                      (key: 'cap_daily_job_alerts', label: 'Cap Daily Job Alert Emails (Max 2/day/user)', desc: 'Merges multiple job matches into one single crisp digest email.'),
                      (key: 'cap_whatsapp_weekly', label: 'Cap Promotional WhatsApp Pings (Max 3/week)', desc: 'Strictly avoids spamming seekers who did not apply recently.'),
                      (key: 'respect_dnd_hours', label: 'Enforce DND Quiet Hours (9 PM - 8 AM IST)', desc: 'Defers non-OTP SMS and promotional push notifications until morning.'),
                      (key: 'auto_suppress_bounces', label: 'Auto-Suppress Hard Bounced Emails', desc: 'Moves invalid/bounced addresses onto global SES suppression list.'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  suppressAsync.when(
                    loading: () => const NaukriSkeletonBox(height: 100),
                    error: (e, _) => Text('$e'),
                    data: (sup) {
                      final list = List<Map<String, dynamic>>.from(
                        (sup['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                      );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Expanded(child: Text('Manual Bounce & DND Suppression List', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                                  OutlinedButton.icon(
                                    onPressed: () => _addSuppressionOrAbDialog('comms_suppression', 'Add Suppression Entry', 'Email / Phone Number *', 'Reason (Hard Bounce / DND)'),
                                    icon: const Icon(LucideIcons.plus, size: 15),
                                    label: const Text('Suppress Contact'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              if (list.isEmpty)
                                const Text('No manual suppression contacts added.', style: TextStyle(color: NaukriColors.mutedText))
                              else
                                ...list.map((s) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(LucideIcons.ban, size: 16, color: NaukriColors.rose),
                                      title: Text(s['primary'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text(s['secondary']?.toString() ?? ''),
                                    )),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
              abAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('$e')),
                data: (ab) {
                  final list = List<Map<String, dynamic>>.from(
                    (ab['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                  );
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      AdminHeaderBanner(
                        tag: 'DIGEST OPTIMIZATION',
                        title: 'Daily Job Recommendation Digest A/B Suite',
                        subtitle: 'Experiment with subject lines, send windows & CTA wording.',
                        actions: [
                          FilledButton.icon(
                            onPressed: () => _addSuppressionOrAbDialog('comms_ab_tests', 'Launch Digest A/B Experiment', 'Experiment Name & Variant A Subject *', 'Variant B Subject & Traffic Split (e.g. 50/50)'),
                            icon: const Icon(LucideIcons.flaskConical, size: 15),
                            label: const Text('New A/B Test'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (list.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: Text('No active digest A/B tests configured yet.')),
                          ),
                        )
                      else
                        ...list.map((e) => Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: const CircleAvatar(backgroundColor: NaukriColors.primaryBlueTint, child: Icon(LucideIcons.flaskConical, size: 17, color: NaukriColors.primaryBlue)),
                                title: Text(e['primary'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text(e['secondary'].toString()),
                              ),
                            )),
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
// MODULE 10: INTERNAL SECURITY, FIELD-LEVEL PII MASKING & MAKER-CHECKER
// =========================================================================
class AdminRbacSecurityPage extends ConsumerStatefulWidget {
  const AdminRbacSecurityPage({super.key});

  @override
  ConsumerState<AdminRbacSecurityPage> createState() => _AdminRbacSecurityPageState();
}

class _AdminRbacSecurityPageState extends ConsumerState<AdminRbacSecurityPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _auditQueryCtrl = TextEditingController();
  String _auditQuery = '';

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

  Future<void> _submitMakerCheckerRequest(Map<String, dynamic> cur) async {
    String actionType = 'credit_grant_over_500';
    final targetCtrl = TextEditingController();
    final valCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Submit Maker-Checker High-Risk Request'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NaukriSelectField<String>(
                  label: 'High-Risk Operation',
                  value: actionType,
                  options: const [
                    NaukriSelectOption(value: 'refund_over_50k', label: 'Issue Refund > ₹50,000'),
                    NaukriSelectOption(value: 'credit_grant_over_500', label: 'Grant > 500 Free Resdex Credits'),
                    NaukriSelectOption(value: 'bulk_data_export', label: 'Bulk Compliance Data Export'),
                    NaukriSelectOption(value: 'delete_enterprise_org', label: 'Delete Enterprise Org Account'),
                  ],
                  onChanged: (v) => setS(() => actionType = v ?? actionType),
                ),
                const SizedBox(height: 10),
                TextField(controller: targetCtrl, decoration: const InputDecoration(labelText: 'Target Org / User ID *')),
                const SizedBox(height: 10),
                TextField(controller: valCtrl, decoration: const InputDecoration(labelText: 'Requested Amount / Scope *')),
                const SizedBox(height: 10),
                TextField(controller: reasonCtrl, decoration: const InputDecoration(labelText: 'Justification / Ticket ID *')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit for 2nd Approval')),
          ],
        ),
      ),
    );
    if (ok == true && targetCtrl.text.trim().isNotEmpty) {
      final items = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      items.insert(0, {
        'id': DateTime.now().millisecondsSinceEpoch,
        'action_type': actionType,
        'target': targetCtrl.text.trim(),
        'amount': valCtrl.text.trim(),
        'reason': reasonCtrl.text.trim(),
        'status': 'pending_checker',
        'created_at': DateTime.now().toIso8601String(),
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('maker_checker_queue', {'items': items});
      await ref.read(adminRepositoryProvider).logAdminAudit(
            action: 'maker_submitted_$actionType',
            entityType: 'maker_checker',
            entityId: targetCtrl.text.trim(),
            reason: reasonCtrl.text.trim(),
            diffAfter: {'amount': valCtrl.text.trim()},
          );
      ref.invalidate(adminSystemSettingProvider('maker_checker_queue'));
      ref.invalidate(adminAuditLogsProvider);
    }
    targetCtrl.dispose();
    valCtrl.dispose();
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;
    final mcAsync = ref.watch(adminSystemSettingProvider('maker_checker_queue'));
    final auditAsync = ref.watch(adminAuditLogsProvider);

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
              Tab(text: 'RBAC & Field PII Masking'),
              Tab(text: 'Maker-Checker Queue'),
              Tab(text: 'Immutable Audit Ledger'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              ListView(
                padding: EdgeInsets.all(hPad),
                children: const [
                  AdminHeaderBanner(
                    tag: '10.1 GRANULAR RBAC & PRIVACY',
                    title: 'Role Permissions & Field-Level PII Masking',
                    subtitle: 'Enforce Zero-Trust masking across L1/L2 Support, Content Moderators, KYC Officers, Finance & Super Admins.',
                  ),
                  SizedBox(height: 14),
                  AdminSettingSwitchesCard(
                    settingKey: 'rbac_pii_policies',
                    title: 'Field-Level PII Masking Controls',
                    subtitle: 'Audit-logged Click-to-Reveal & strict RBAC isolation rules persisted in system_settings.',
                    options: [
                      (key: 'mask_phone_l1_support', label: 'Mask Candidate Phone & CTC from L1 Support & Moderators', desc: 'Shows masked digits unless an active escalation ticket is linked.'),
                      (key: 'log_pii_reveal_clicks', label: 'Write Audit Record on Every PII Unmask / Reveal', desc: 'Logs Actor ID, Target Candidate ID & Reason cleanly to admin_audit_logs.'),
                      (key: 'require_2nd_admin_refunds', label: 'Require Dual Approval (Maker-Checker) for Refunds > ₹50,000', desc: 'Prevents unilateral high-value credits, refunds, or org deletion.'),
                      (key: 'restrict_finance_to_finance_admin', label: 'Lock GST/TDS & Proforma Adjustments to Finance Admin / Super Admin', desc: 'Blocks KYC/Support staff from altering financial ledger rates.'),
                    ],
                  ),
                ],
              ),
              mcAsync.when(
                loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                error: (e, _) => Center(child: Text('$e')),
                data: (mc) {
                  final items = List<Map<String, dynamic>>.from(
                    (mc['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
                  );
                  return ListView(
                    padding: EdgeInsets.all(hPad),
                    children: [
                      AdminHeaderBanner(
                        tag: '10.2 DUAL APPROVAL WORKFLOW',
                        title: 'Maker-Checker High-Risk Approval Queue',
                        subtitle: 'High-impact credit grants, bulk exports, and large refunds require two-person sign-off.',
                        actions: [
                          FilledButton.icon(
                            onPressed: () => _submitMakerCheckerRequest(mc),
                            icon: const Icon(LucideIcons.plus, size: 15),
                            label: const Text('Raise Approval Request'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (items.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: NaukriEmptyState(
                              icon: LucideIcons.shieldCheck,
                              title: 'Maker-Checker Queue Empty',
                              subtitle: 'High-risk financial or data-purge actions awaiting secondary Admin approval will appear here.',
                            ),
                          ),
                        )
                      else
                        ...items.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          final st = item['status']?.toString() ?? 'pending_checker';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text('${item['action_type'].toString().toUpperCase()} · ${item['target']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                                      ),
                                      Chip(
                                        backgroundColor: st == 'approved'
                                            ? NaukriColors.emeraldTint
                                            : (st == 'rejected' ? NaukriColors.roseTint : NaukriColors.amberTint),
                                        label: Text(st.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text('Scope/Amount: ${item['amount']} · Reason: ${item['reason']}'),
                                  if (st == 'pending_checker') ...[
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        FilledButton.icon(
                                          onPressed: () async {
                                            items[idx]['status'] = 'approved';
                                            await ref.read(adminRepositoryProvider).saveSystemSetting('maker_checker_queue', {'items': items});
                                            await ref.read(adminRepositoryProvider).logAdminAudit(
                                                  action: 'checker_approved_${item['action_type']}',
                                                  entityType: 'maker_checker',
                                                  entityId: item['target'].toString(),
                                                  reason: 'Secondary Admin sign-off completed',
                                                  diffAfter: item,
                                                );
                                            ref.invalidate(adminSystemSettingProvider('maker_checker_queue'));
                                            ref.invalidate(adminAuditLogsProvider);
                                          },
                                          style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                                          icon: const Icon(LucideIcons.circleCheck, size: 15),
                                          label: const Text('Checker Approve'),
                                        ),
                                        OutlinedButton(
                                          onPressed: () async {
                                            items[idx]['status'] = 'rejected';
                                            await ref.read(adminRepositoryProvider).saveSystemSetting('maker_checker_queue', {'items': items});
                                            ref.invalidate(adminSystemSettingProvider('maker_checker_queue'));
                                          },
                                          style: OutlinedButton.styleFrom(foregroundColor: NaukriColors.rose),
                                          child: const Text('Reject'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  );
                },
              ),
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Immutable Admin Action Ledger', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                      IconButton(icon: const Icon(LucideIcons.refreshCw, size: 18), onPressed: () => ref.invalidate(adminAuditLogsProvider)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _auditQueryCtrl,
                    onChanged: (v) => setState(() => _auditQuery = v.trim().toLowerCase()),
                    decoration: const InputDecoration(hintText: 'Search action, entity, or reason...', prefixIcon: Icon(LucideIcons.search)),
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
                        return const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No matching audit logs.')));
                      }
                      return Column(
                        children: filtered.map((l) {
                          return NaukriReveal(
                            offsetY: 6,
                            child: Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: NaukriColors.primaryBlueTint,
                                  child: Icon(LucideIcons.lock, size: 16, color: NaukriColors.primaryBlue),
                                ),
                                title: Text('${l['action']} · ${l['entity_type']} #${l['entity_id']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                subtitle: Text('Reason: ${l['reason'] ?? '-'} · ${l['created_at']}'),
                              ),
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
