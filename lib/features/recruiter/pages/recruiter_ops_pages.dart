import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../../../shared/widgets/social_feed_widgets.dart';
import '../providers/recruiter_providers.dart';

class TalentPoolsVendorsQrPage extends ConsumerStatefulWidget {
  const TalentPoolsVendorsQrPage({super.key});

  @override
  ConsumerState<TalentPoolsVendorsQrPage> createState() => _TalentPoolsVendorsQrPageState();
}

class _TalentPoolsVendorsQrPageState extends ConsumerState<TalentPoolsVendorsQrPage> with SingleTickerProviderStateMixin {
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

  Future<void> _createPool(int orgId) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Silver-Medalist Talent Pool'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Pool Name (e.g. Senior Flutter Finalists)')),
            const SizedBox(height: 10),
            TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description / Criteria')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create Pool')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(recruiterRepositoryProvider).createTalentPool(orgId, nameCtrl.text.trim(), descCtrl.text.trim());
      ref.invalidate(recruiterTalentPoolsProvider);
    }
    disposeAfterDialogTransition([nameCtrl, descCtrl]);
  }

  Future<void> _createQrDrive(int orgId) async {
    final jobs = await ref.read(recruiterOrgJobsProvider.future);
    if (!mounted) return;
    if (jobs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Post a job first to host a Walk-In QR Drive.')));
      return;
    }
    int jobId = jobs.first.id;
    final titleCtrl = TextEditingController(text: 'Weekend Walk-In Hiring Drive');
    final codeCtrl = TextEditingController(text: 'DRV-${DateTime.now().millisecondsSinceEpoch % 10000}');
    final venueCtrl = TextEditingController(text: 'HQ Tech Park, Tower B, Floor 4');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Launch Walk-In QR Drive'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NaukriSelectField<int>(
                  label: 'Linked Job Requisition',
                  value: jobId,
                  searchable: true,
                  options: jobs.map((j) => NaukriSelectOption(value: j.id, label: j.title)).toList(),
                  onChanged: (v) => setLocal(() => jobId = v ?? jobId),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Drive Title')),
                const SizedBox(height: 10),
                TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Walk-In Code (Uppercase)')),
                const SizedBox(height: 10),
                TextField(controller: venueCtrl, decoration: const InputDecoration(labelText: 'Venue Address')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate QR Drive')),
          ],
        ),
      ),
    );
    if (ok == true && codeCtrl.text.trim().isNotEmpty) {
      await ref.read(recruiterRepositoryProvider).createQrDrive(
            jobId: jobId,
            orgId: orgId,
            title: titleCtrl.text.trim(),
            driveCode: codeCtrl.text.trim(),
            venue: venueCtrl.text.trim(),
          );
      ref.invalidate(recruiterQrDrivesProvider);
    }
    disposeAfterDialogTransition([titleCtrl, codeCtrl, venueCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final org = ref.watch(authControllerProvider).activeOrg;
    if (org == null) {
      return const NaukriEmptyState(
        icon: LucideIcons.building2,
        title: 'Employer Workspace Required',
        subtitle: 'Complete Recruiter Onboarding to access Talent Pools, QR Drives & Vendor Partners.',
      );
    }

    final poolsAsync = ref.watch(recruiterTalentPoolsProvider);
    final drivesAsync = ref.watch(recruiterQrDrivesProvider);
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Material(
          color: NaukriColors.card,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
            ),
            padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 4 : hPad),
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: tier == ScreenTier.mobile,
              tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
              labelColor: NaukriColors.primaryBlue,
              unselectedLabelColor: NaukriColors.slateText,
              indicatorColor: NaukriColors.primaryBlue,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Talent Pools CRM'),
                Tab(text: 'QR Walk-In Drives'),
                Tab(text: 'Hiring Posts & VCard'),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              // Tab 1: Talent Pools
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Silver-Medalist Talent Pools', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      FilledButton.icon(
                        onPressed: () => _createPool(org.id),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('New Pool'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  poolsAsync.when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
                    error: (e, _) => Text('Error: $e'),
                    data: (pools) => pools.isEmpty
                        ? const NaukriEmptyState(
                            icon: LucideIcons.users,
                            title: 'No Talent Pools Created',
                            subtitle: 'Group strong silver-medalist applicants from ATS to fast-track future openings.',
                          )
                        : Column(
                            children: pools.map((p) {
                              final members = List<Map<String, dynamic>>.from(
                                (p['talent_pool_members'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                              );
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ExpansionTile(
                                  leading: CircleAvatar(
                                    backgroundColor: NaukriColors.primaryBlueTint,
                                    child: Text('${members.length}', style: const TextStyle(color: NaukriColors.primaryBlue, fontWeight: FontWeight.w800)),
                                  ),
                                  title: Text(p['name']?.toString() ?? 'Pool', style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text(p['description']?.toString() ?? 'Curated talent pipeline'),
                                  children: members.isEmpty
                                      ? const [Padding(padding: EdgeInsets.all(14), child: Text('No candidates added yet. Add from ATS Inspector!'))]
                                      : members.map((m) {
                                          return ListTile(
                                            dense: true,
                                            leading: const Icon(LucideIcons.user, size: 16),
                                            title: Text('Candidate ID: ${m['candidate_id']}'),
                                            subtitle: Text('${m['tag'] ?? 'Silver Medalist'} ${m['note'] ?? ''}'),
                                          );
                                        }).toList(),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
              // Tab 2: QR Walk-In Drives
              ListView(
                padding: EdgeInsets.all(hPad),
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text('QR Code Walk-In & Campus Drives', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      ),
                      FilledButton.icon(
                        onPressed: () => _createQrDrive(org.id),
                        icon: const Icon(LucideIcons.qrCode, size: 16),
                        label: const Text('Host QR Drive'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  drivesAsync.when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
                    error: (e, _) => Text('Error: $e'),
                    data: (drives) => drives.isEmpty
                        ? const NaukriEmptyState(
                            icon: LucideIcons.qrCode,
                            title: 'No QR Drives Active',
                            subtitle: 'Create a Walk-In QR Drive so candidates scan and receive automated digital token queues.',
                          )
                        : Column(
                            children: drives.map((d) {
                              final checkins = List<Map<String, dynamic>>.from(
                                (d['walkin_checkins'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                              );
                              final code = d['drive_code']?.toString() ?? 'DRIVE';
                              return Card(
                                margin: const EdgeInsets.only(bottom: 14),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 16,
                                        runSpacing: 12,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(6),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              border: Border.all(color: NaukriColors.hairline),
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: QrImageView(data: 'naukri-next://walkin/$code', size: 88),
                                          ),
                                          Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(d['title']?.toString() ?? 'Walk-In Drive', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                              const SizedBox(height: 4),
                                              Text('Role: ${(d['jobs'] as Map?)?['title'] ?? 'Hiring'}', style: const TextStyle(color: NaukriColors.slateText)),
                                              Text('Venue: ${d['venue'] ?? ''}', style: const TextStyle(color: NaukriColors.mutedText, fontSize: 12.5)),
                                              const SizedBox(height: 6),
                                              Chip(
                                                backgroundColor: NaukriColors.primaryBlueTint,
                                                label: Text('Code: $code · ${checkins.length} Checked-In', style: const TextStyle(color: NaukriColors.primaryBlue, fontWeight: FontWeight.w700)),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      if (checkins.isNotEmpty) ...[
                                        const Divider(height: 22),
                                        const Text('Live Walk-In Token Queue', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                        const SizedBox(height: 6),
                                        ...checkins.map((c) {
                                          final cid = (c['id'] as num).toInt();
                                          final st = c['status']?.toString() ?? 'waiting';
                                          return ListTile(
                                            dense: true,
                                            leading: CircleAvatar(
                                              backgroundColor: NaukriColors.coralTint,
                                              child: Text('#${c['token_number']}', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.coralAccent)),
                                            ),
                                            title: Text('Candidate ${c['candidate_id']}'),
                                            subtitle: Text('Status: ${st.toUpperCase()} · Room: ${c['assigned_room'] ?? 'Lobby'}'),
                                            trailing: PopupMenuButton<String>(
                                              onSelected: (next) async {
                                                await ref.read(recruiterRepositoryProvider).updateCheckinStatus(cid, next, 'Cabin ${cid % 4 + 1}');
                                                ref.invalidate(recruiterQrDrivesProvider);
                                              },
                                              itemBuilder: (_) => const [
                                                PopupMenuItem(value: 'in_interview', child: Text('Call into Interview Room')),
                                                PopupMenuItem(value: 'completed', child: Text('Mark Completed')),
                                              ],
                                            ),
                                          );
                                        }),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                  ),
                ],
              ),
              // Tab 3: Vendors & Recruiter VCard
              _VendorsAndVCardTab(orgId: org.id),
            ],
          ),
        ),
      ],
    );
  }
}

class _VendorsAndVCardTab extends ConsumerStatefulWidget {
  const _VendorsAndVCardTab({required this.orgId});
  final int orgId;

  @override
  ConsumerState<_VendorsAndVCardTab> createState() => _VendorsAndVCardTabState();
}

class _VendorsAndVCardTabState extends ConsumerState<_VendorsAndVCardTab> {
  final _desigCtrl = TextEditingController(text: 'Talent Acquisition Lead');
  final _bioCtrl = TextEditingController(text: 'Hiring passionate builders for product engineering & platform teams.');
  final _domainsCtrl = TextEditingController(text: 'Flutter, Full-Stack, Cloud, Product');
  final _postTitleCtrl = TextEditingController();
  final _postBodyCtrl = TextEditingController();
  final _postTagsCtrl = TextEditingController(text: 'HiringNow, Engineering, India');
  String _postType = 'hiring_alert';
  int? _attachedJobId;
  bool _pinPost = false;
  bool _publishingPost = false;
  bool _isPublic = true;
  bool _saving = false;

  @override
  void dispose() {
    _desigCtrl.dispose();
    _bioCtrl.dispose();
    _domainsCtrl.dispose();
    _postTitleCtrl.dispose();
    _postBodyCtrl.dispose();
    _postTagsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final jobs = ref.watch(recruiterOrgJobsProvider).value ?? const [];
    final feedAsync = ref.watch(recruiterOrgFeedProvider);
    final feedData = feedAsync.value ?? const <String, dynamic>{};
    final coFollowers = (feedData['org_followers_count'] as num?)?.toInt() ?? 0;
    final myFollowers = (feedData['my_followers_count'] as num?)?.toInt() ?? 0;
    final posts = List<FeedPostItem>.from(feedData['posts'] as List? ?? const []);

    return ListView(
      padding: EdgeInsets.all(tier == ScreenTier.mobile ? 14 : 24),
      children: [
        // Follower Pulse Strip
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            Chip(avatar: const Icon(LucideIcons.building2, size: 15, color: NaukriColors.primaryBlue), label: Text('Company Followers: $coFollowers')),
            Chip(avatar: const Icon(LucideIcons.userCheck, size: 15, color: NaukriColors.emerald), label: Text('My VCard Followers: $myFollowers')),
            Chip(avatar: const Icon(LucideIcons.rss, size: 15, color: NaukriColors.coralAccent), label: Text('Published Posts: ${posts.length}')),
          ],
        ),
        const SizedBox(height: 14),

        // Publish Hiring Post Composer
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.rss, size: 18, color: NaukriColors.primaryBlue),
                    SizedBox(width: 8),
                    Expanded(child: Text('Publish Update to Followers & Seekers Feed', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                  ],
                ),
                const SizedBox(height: 6),
                const Text('Notify everyone following your Company or Recruiter VCard with live hiring announcements, walk-in schedules, or prep guides.', style: TextStyle(color: NaukriColors.slateText, fontSize: 12.5)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    SizedBox(
                      width: 240,
                      child: NaukriSelectField<String>(
                        label: 'Post Category',
                        value: _postType,
                        options: const [
                          NaukriSelectOption(value: 'hiring_alert', label: 'Hiring Alert'),
                          NaukriSelectOption(value: 'walkin_update', label: 'Walk-In Update'),
                          NaukriSelectOption(value: 'company_culture', label: 'Company Culture'),
                          NaukriSelectOption(value: 'interview_tip', label: 'Interview Prep Tip'),
                          NaukriSelectOption(value: 'referral_open', label: 'Referral Open'),
                          NaukriSelectOption(value: 'leadership_note', label: 'Leadership Note'),
                        ],
                        onChanged: (v) => setState(() => _postType = v ?? 'hiring_alert'),
                      ),
                    ),
                    if (jobs.isNotEmpty)
                      SizedBox(
                        width: 280,
                        child: NaukriSelectField<int?>(
                          label: 'Attach Open Job (Optional)',
                          value: jobs.any((j) => j.id == _attachedJobId) ? _attachedJobId : null,
                          searchable: true,
                          options: [
                            const NaukriSelectOption<int?>(value: null, label: 'No Linked Job'),
                            ...jobs.map((j) => NaukriSelectOption<int?>(value: j.id, label: j.title)),
                          ],
                          onChanged: (v) => setState(() => _attachedJobId = v),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(controller: _postTitleCtrl, decoration: const InputDecoration(labelText: 'Post Headline *', hintText: 'e.g. We are actively hiring Flutter & Supabase Engineers in Bengaluru!')),
                const SizedBox(height: 10),
                TextField(controller: _postBodyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Update Body *')),
                const SizedBox(height: 10),
                TextField(controller: _postTagsCtrl, decoration: const InputDecoration(labelText: 'Hashtags (comma-separated)')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _pinPost,
                  onChanged: (v) => setState(() => _pinPost = v),
                  title: const Text('Pin to top of Company Profile & Following Feeds'),
                ),
                FilledButton.icon(
                  onPressed: _publishingPost
                      ? null
                      : () async {
                          if (_postTitleCtrl.text.trim().isEmpty || _postBodyCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter post headline and body first.')));
                            return;
                          }
                          setState(() => _publishingPost = true);
                          try {
                            await ref.read(recruiterRepositoryProvider).createFeedPost(
                                  orgId: widget.orgId,
                                  postType: _postType,
                                  title: _postTitleCtrl.text,
                                  body: _postBodyCtrl.text,
                                  jobId: _attachedJobId,
                                  tags: _postTagsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                                  isPinned: _pinPost,
                                );
                            _postTitleCtrl.clear();
                            _postBodyCtrl.clear();
                            ref.invalidate(recruiterOrgFeedProvider);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Hiring post published to all followers!')));
                            }
                          } finally {
                            if (mounted) setState(() => _publishingPost = false);
                          }
                        },
                  icon: const Icon(LucideIcons.send, size: 15),
                  label: Text(_publishingPost ? 'Publishing...' : 'Publish Post Now'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        if (posts.isNotEmpty) ...[
          const Text('Published Hiring Updates & Company Posts', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          ...posts.map((p) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FeedPostCard(
                  post: p,
                  showFollowButtons: false,
                  trailingWidget: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: p.isPinned ? 'Unpin Post' : 'Pin Post',
                        onPressed: () async {
                          await ref.read(recruiterRepositoryProvider).togglePinPost(p.id, !p.isPinned);
                          ref.invalidate(recruiterOrgFeedProvider);
                        },
                        icon: Icon(p.isPinned ? Icons.push_pin : Icons.push_pin_outlined, size: 17, color: p.isPinned ? NaukriColors.amber : NaukriColors.mutedText),
                      ),
                      IconButton(
                        tooltip: 'Delete Post',
                        onPressed: () async {
                          final ok = await showNaukriConfirmDialog(
                            context,
                            title: 'Delete Employer Post?',
                            message: 'Permanently delete this employer feed post? Followers will no longer see it.',
                            confirmLabel: 'Delete Post',
                            destructive: true,
                            icon: LucideIcons.trash2,
                          );
                          if (!ok) return;
                          await ref.read(recruiterRepositoryProvider).deleteFeedPost(p.id);
                          ref.invalidate(recruiterOrgFeedProvider);
                        },
                        icon: const Icon(LucideIcons.trash2, size: 17, color: NaukriColors.rose),
                      ),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 16),
        ],

        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Public Recruiter Profile / VCard', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                const Text('Visible to Naukri job seekers so they can follow your hiring updates directly.', style: TextStyle(color: NaukriColors.slateText, fontSize: 12.5)),
                const SizedBox(height: 12),
                TextField(controller: _desigCtrl, decoration: const InputDecoration(labelText: 'Public Designation')),
                const SizedBox(height: 10),
                TextField(controller: _bioCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Hiring Focus Bio')),
                const SizedBox(height: 10),
                TextField(controller: _domainsCtrl, decoration: const InputDecoration(labelText: 'Hiring Domains (comma-separated)')),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show on Public Naukri Recruiter Directory'),
                  value: _isPublic,
                  onChanged: (v) => setState(() => _isPublic = v),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          await ref.read(recruiterRepositoryProvider).updateRecruiterVcard(
                                orgId: widget.orgId,
                                designation: _desigCtrl.text.trim(),
                                bio: _bioCtrl.text.trim(),
                                isPublic: _isPublic,
                                hiringDomains: _domainsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                              );
                          ref.invalidate(recruiterOrgFeedProvider);
                          if (!context.mounted) return;
                          setState(() => _saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recruiter VCard updated!')));
                        },
                  child: const Text('Save Public VCard'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Empaneled Placement Agency Partners', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ref.watch(recruiterVendorLinksProvider(widget.orgId)).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Center(child: Text('$e')),
          data: (links) {
            if (links.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No external placement agencies linked yet. Direct internal hiring is active.'),
                ),
              );
            }
            return Column(
              children: links.map((l) {
                final agency = l['agency'] as Map?;
                return Card(
                  child: ListTile(
                    leading: const Icon(LucideIcons.briefcaseBusiness, color: NaukriColors.primaryBlue),
                    title: Text(agency?['name']?.toString() ?? 'Agency Partner'),
                    subtitle: Text('City: ${agency?['hq_city'] ?? 'India'} · Duplicate Lock: ${l['duplicate_lock_days'] ?? 90}d · Commission: ${l['fee_pct'] ?? 8.33}%'),
                    trailing: Chip(label: Text(l['status']?.toString().toUpperCase() ?? 'ACTIVE')),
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

class RecruiterBillingAnalyticsPage extends ConsumerStatefulWidget {
  const RecruiterBillingAnalyticsPage({super.key});

  @override
  ConsumerState<RecruiterBillingAnalyticsPage> createState() => _RecruiterBillingAnalyticsPageState();
}

class _RecruiterBillingAnalyticsPageState extends ConsumerState<RecruiterBillingAnalyticsPage> with SingleTickerProviderStateMixin {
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

  @override
  Widget build(BuildContext context) {
    final org = ref.watch(authControllerProvider).activeOrg;
    if (org == null) {
      return const NaukriEmptyState(
        icon: LucideIcons.barChart3,
        title: 'Workspace Not Found',
        subtitle: 'Set up an employer workspace to view hiring funnel analytics & billing.',
      );
    }

    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Material(
          color: NaukriColors.card,
          child: Container(
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
            ),
            padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 4 : hPad),
            child: TabBar(
              controller: _tabCtrl,
              isScrollable: tier == ScreenTier.mobile,
              tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
              labelColor: NaukriColors.primaryBlue,
              unselectedLabelColor: NaukriColors.slateText,
              indicatorColor: NaukriColors.primaryBlue,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'Hiring Funnel'),
                Tab(text: 'Plans & Credit Ledger'),
                Tab(text: 'Microsite & Reviews'),
              ],
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _HiringFunnelTab(orgId: org.id),
              _BillingLedgerTab(orgId: org.id),
              _MicrositeReviewsTab(org: org),
            ],
          ),
        ),
      ],
    );
  }
}

class _HiringFunnelTab extends ConsumerWidget {
  const _HiringFunnelTab({required this.orgId});
  final int orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobsAsync = ref.watch(recruiterOrgJobsProvider);
    final funnelAsync = ref.watch(recruiterFunnelCountsProvider(orgId));

    return funnelAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (agg) {
        final stages = ['applied', 'shortlisted', 'tech_round', 'offered', 'hired'];
        final counts = stages.map((s) => agg[s] ?? 0).toList();
        final totalApps = agg['total'] ?? 0;
        final maxY = (counts.fold<int>(0, (m, v) => v > m ? v : m) + 3).toDouble();
        final jobs = jobsAsync.value ?? const [];
        final shortlistedPct = totalApps == 0 ? 0 : ((counts[1] / totalApps) * 100).round();
        final avgAppsPerJob = jobs.isEmpty ? '0' : (totalApps / jobs.length).toStringAsFixed(1);
        final offerHirePct = counts[3] == 0 ? 0 : ((counts[4] / counts[3]) * 100).round();

        final tier = Breakpoints.of(context);
        final isMobile = tier == ScreenTier.mobile;

        return ListView(
          padding: EdgeInsets.all(isMobile ? 14 : 20),
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 760 ? 4 : 2;
                const gap = 10.0;
                final tileW = (constraints.maxWidth - (gap * (cols - 1))) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    _AnalyticsKpiBox(width: tileW, label: 'Total Applicants', value: '$totalApps', icon: LucideIcons.users, color: NaukriColors.primaryBlue),
                    _AnalyticsKpiBox(width: tileW, label: 'Shortlist Conversion', value: '$shortlistedPct%', icon: LucideIcons.checkCircle2, color: NaukriColors.emerald),
                    _AnalyticsKpiBox(width: tileW, label: 'Avg Applicants / Job', value: avgAppsPerJob, icon: LucideIcons.briefcase, color: NaukriColors.purple),
                    _AnalyticsKpiBox(width: tileW, label: 'Offer -> Hire Yield', value: '$offerHirePct%', icon: LucideIcons.badgeCheck, color: NaukriColors.coralAccent),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: NaukriColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: NaukriColors.hairline),
              ),
              child: Padding(
                padding: EdgeInsets.all(isMobile ? 14 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Live Organization Hiring Funnel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: NaukriColors.primaryBlueTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${jobs.length} active jobs',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('Total applications tracked: $totalApps across ${jobs.length} jobs', style: const TextStyle(color: NaukriColors.slateText, fontSize: 12.5)),
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 220,
                      child: BarChart(
                        BarChartData(
                          maxY: maxY,
                          borderData: FlBorderData(show: false),
                          gridData: FlGridData(
                            drawVerticalLine: false,
                            getDrawingHorizontalLine: (_) => const FlLine(color: NaukriColors.hairline, strokeWidth: 1, dashArray: [4, 4]),
                          ),
                          titlesData: FlTitlesData(
                            topTitles: const AxisTitles(),
                            rightTitles: const AxisTitles(),
                            leftTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 28,
                                getTitlesWidget: (val, _) => Text(
                                  val.toInt().toString(),
                                  style: const TextStyle(fontSize: 10.5, color: NaukriColors.mutedText),
                                ),
                              ),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (val, _) {
                                  final idx = val.toInt();
                                  if (idx < 0 || idx >= stages.length) return const SizedBox.shrink();
                                  final labels = ['Applied', 'Shortlist', 'Interview', 'Offered', 'Hired'];
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(labels[idx], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: NaukriColors.slateText)),
                                  );
                                },
                              ),
                            ),
                          ),
                          barGroups: List.generate(stages.length, (i) {
                            return BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: counts[i].toDouble(),
                                  width: isMobile ? 22 : 30,
                                  color: i == 4 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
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
            const SizedBox(height: 18),
            const Text('Per-Requisition Performance', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
            const SizedBox(height: 10),
            ...jobs.map((j) {
              final ratio = j.viewsCount > 0 ? (j.applicantsCount / j.viewsCount).clamp(0.0, 1.0) : 0.0;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: NaukriColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NaukriColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            j.title,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: NaukriColors.navyInk),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: NaukriColors.primaryBlueTint,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${j.openingsCount} Openings',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: j.status == 'active' ? NaukriColors.emeraldTint : NaukriColors.surfaceSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            j.status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: j.status == 'active' ? NaukriColors.emerald : NaukriColors.slateText,
                            ),
                          ),
                        ),
                        Text('Views: ${j.viewsCount}', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText, fontWeight: FontWeight.w600)),
                        Text('Applicants: ${j.applicantsCount}', style: const TextStyle(fontSize: 12, color: NaukriColors.navyInk, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio > 0 ? ratio : 0.04,
                        minHeight: 5,
                        backgroundColor: NaukriColors.surfaceSoft,
                        color: NaukriColors.primaryBlue,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _BillingLedgerTab extends ConsumerWidget {
  const _BillingLedgerTab({required this.orgId});
  final int orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final creditsAsync = ref.watch(recruiterCreditsProvider);
    final credits = creditsAsync.value;

    final tier = Breakpoints.of(context);
    final isMobile = tier == ScreenTier.mobile;

    return ListView(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      children: [
        if (credits != null)
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 760 ? 5 : 2;
              const gap = 10.0;
              final tileW = (constraints.maxWidth - (gap * (cols - 1))) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  _AnalyticsKpiBox(width: tileW, label: 'Job Posts', value: '${credits.jobPost}', icon: LucideIcons.briefcase, color: NaukriColors.primaryBlue),
                  _AnalyticsKpiBox(width: tileW, label: 'Hot Vacancy', value: '${credits.hotVacancy}', icon: LucideIcons.flame, color: NaukriColors.coralAccent),
                  _AnalyticsKpiBox(width: tileW, label: 'Resdex Unlocks', value: '${credits.resdexUnlock}', icon: LucideIcons.unlock, color: NaukriColors.emerald),
                  _AnalyticsKpiBox(width: tileW, label: 'NVites', value: '${credits.nvite}', icon: LucideIcons.send, color: NaukriColors.purple),
                  _AnalyticsKpiBox(width: tileW, label: 'AI Match', value: '${credits.aiMatch}', icon: LucideIcons.sparkles, color: NaukriColors.primaryBlue),
                ],
              );
            },
          ),
        const SizedBox(height: 18),
        const Text('Available Recruiter & Resdex Plans', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
        const SizedBox(height: 10),
        ref.watch(recruiterPlansProvider).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Text('$e'),
          data: (plans) {
            return Column(
              children: plans.map((p) {
                final priceLabel = NaukriFormatters.formatSingleCtcInr((p['price_inr'] as num?) ?? 0);
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: NaukriColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: NaukriColors.hairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${p['name']}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: NaukriColors.navyInk),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: NaukriColors.emeraldTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              priceLabel,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: NaukriColors.emerald),
                            ),
                          ),
                        ],
                      ),
                      if ((p['description']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(p['description'].toString(), style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                      ],
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Contact Super Admin Credit Top-Up or enterprise billing desk to activate plan.')),
                            );
                          },
                          child: const Text('Request Plan'),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
        const SizedBox(height: 18),
        const Text('Credit Transaction Ledger', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
        const SizedBox(height: 10),
        ref.watch(recruiterCreditLedgerProvider(orgId)).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Text('$e'),
          data: (entries) {
            if (entries.isEmpty) return const Text('No ledger entries yet.');
            return Column(
              children: entries.map((e) {
                final delta = (e['delta'] as num?)?.toInt() ?? 0;
                final positive = delta >= 0;
                final badgeColor = positive ? NaukriColors.emerald : NaukriColors.coralAccent;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NaukriColors.card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: NaukriColors.hairline),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: badgeColor.withValues(alpha: 0.12),
                        child: Icon(
                          positive ? LucideIcons.trendingUp : LucideIcons.activity,
                          size: 16,
                          color: badgeColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e['credit_type'].toString().toUpperCase(),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                            ),
                            Text(
                              '${e['reason'] ?? ''} · Balance after: ${e['balance_after']}',
                              style: const TextStyle(fontSize: 12, color: NaukriColors.slateText),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          positive ? '+$delta' : '$delta',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: badgeColor),
                        ),
                      ),
                    ],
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

class _MicrositeReviewsTab extends ConsumerStatefulWidget {
  const _MicrositeReviewsTab({required this.org});
  final dynamic org;

  @override
  ConsumerState<_MicrositeReviewsTab> createState() => _MicrositeReviewsTabState();
}

class _MicrositeReviewsTabState extends ConsumerState<_MicrositeReviewsTab> {
  late final TextEditingController _aboutCtrl;
  late final TextEditingController _perksCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _aboutCtrl = TextEditingController(text: widget.org.about as String);
    _perksCtrl = TextEditingController(text: (widget.org.perks as List<String>).join(', '));
  }

  @override
  void dispose() {
    _aboutCtrl.dispose();
    _perksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = ref.read(supabaseClientProvider);
    final int orgId = widget.org.id as int;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Company Microsite Profile', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextField(controller: _aboutCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'About Company')),
                const SizedBox(height: 10),
                TextField(controller: _perksCtrl, decoration: const InputDecoration(labelText: 'Benefits & Perks (comma-separated)')),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          final perks = _perksCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                          await client.from('organizations').update({'about': _aboutCtrl.text.trim(), 'perks': perks}).eq('id', orgId);
                          await ref.read(authControllerProvider.notifier).reloadSession(force: true);
                          if (!context.mounted) return;
                          setState(() => _saving = false);
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Company microsite updated!')));
                        },
                  child: const Text('Update Microsite'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('AmbitionBox-Style Employee Reviews · Official Reply', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ref.watch(recruiterOrgReviewsProvider(orgId)).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Text('$e'),
          data: (reviews) {
            if (reviews.isEmpty) return const Text('No employee reviews posted for this organization yet.');
            return Column(
              children: reviews.map((r) {
                final reply = r['official_reply']?.toString() ?? '';
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(r['role_title']?.toString() ?? 'Employee', style: const TextStyle(fontWeight: FontWeight.w700))),
                            Chip(label: Text('${r['overall_rating']} ★')),
                          ],
                        ),
                        Text('Pros: ${r['pros'] ?? ''}'),
                        Text('Cons: ${r['cons'] ?? ''}'),
                        if (reply.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: NaukriColors.primaryBlueTint, borderRadius: BorderRadius.circular(8)),
                            child: Text('Official Employer Reply: $reply', style: const TextStyle(fontSize: 12.5)),
                          ),
                        ] else ...[
                          const SizedBox(height: 6),
                          TextButton.icon(
                            onPressed: () async {
                              final ctrl = TextEditingController();
                              final send = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Official Management Response'),
                                  content: TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Public Employer Reply')),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish Reply')),
                                  ],
                                ),
                              );
                              if (send == true && ctrl.text.trim().isNotEmpty) {
                                await client.from('company_reviews').update({
                                  'official_reply': ctrl.text.trim(),
                                  'official_replied_at': DateTime.now().toIso8601String(),
                                }).eq('id', r['id']);
                                ref.invalidate(recruiterOrgReviewsProvider(orgId));
                              }
                              disposeAfterDialogTransition([ctrl]);
                            },
                            icon: const Icon(LucideIcons.messageSquare, size: 14),
                            label: const Text('Post Official Reply'),
                          ),
                        ],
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

class _AnalyticsKpiBox extends StatelessWidget {
  const _AnalyticsKpiBox({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.width = 200,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: NaukriColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color.withValues(alpha: 0.12),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
