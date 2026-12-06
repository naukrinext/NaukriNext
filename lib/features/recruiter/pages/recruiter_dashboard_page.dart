import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../providers/recruiter_providers.dart';

class RecruiterDashboardPage extends ConsumerStatefulWidget {
  const RecruiterDashboardPage({super.key});

  @override
  ConsumerState<RecruiterDashboardPage> createState() => _RecruiterDashboardPageState();
}

class _RecruiterDashboardPageState extends ConsumerState<RecruiterDashboardPage> {
  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final org = auth.activeOrg;
    if (org == null) {
      return Center(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.building2, size: 40, color: NaukriColors.primaryBlue),
                const SizedBox(height: 12),
                const Text('Create your Employer / Agency Workspace', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('Get 5 Free Job Posts, 20 Resdex Unlocks, 30 NVites & full ATS.'),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => context.go('/auth/recruiter-onboarding'), child: const Text('Setup Employer Workspace')),
              ],
            ),
          ),
        ),
      );
    }

    final creditsAsync = ref.watch(recruiterCreditsProvider);
    final jobsAsync = ref.watch(recruiterOrgJobsProvider);
    final interviewsAsync = ref.watch(recruiterInterviewsProvider);
    final scorecardsAsync = ref.watch(recruiterScorecardsProvider);
    final feedAsync = ref.watch(recruiterOrgFeedProvider);
    final tier = Breakpoints.of(context);

    final credits = creditsAsync.value;
    final jobs = jobsAsync.value ?? const [];
    final interviews = interviewsAsync.value ?? const [];
    final scorecards = scorecardsAsync.value ?? const [];
    final feedData = feedAsync.value ?? const <String, dynamic>{};
    final coFollowers = (feedData['org_followers_count'] as num?)?.toInt() ?? 0;
    final myFollowers = (feedData['my_followers_count'] as num?)?.toInt() ?? 0;
    final feedPosts = List<FeedPostItem>.from(feedData['posts'] as List? ?? const []);
    final totalApplicants = jobs.fold<int>(0, (sum, j) => sum + j.applicantsCount);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(recruiterCreditsProvider);
        ref.invalidate(recruiterOrgJobsProvider);
        ref.invalidate(recruiterInterviewsProvider);
        ref.invalidate(recruiterScorecardsProvider);
        ref.invalidate(recruiterOrgFeedProvider);
      },
      child: ListView(
        padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 14 : 24, vertical: 18),
        children: [
          // KYC Trust Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: org.isVerified ? NaukriColors.emeraldTint : NaukriColors.amberTint,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: org.isVerified ? NaukriColors.emerald.withValues(alpha: 0.4) : NaukriColors.amber.withValues(alpha: 0.4)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  org.isVerified ? LucideIcons.badgeCheck : LucideIcons.shieldAlert,
                  color: org.isVerified ? NaukriColors.emerald : NaukriColors.amber,
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: tier == ScreenTier.mobile ? 280 : 720),
                  child: Text(
                    org.isVerified
                        ? '${org.name} is KYC Verified — Your jobs publish live immediately with the Zero-Fee Verified Shield!'
                        : '${org.name} KYC Status: ${org.kycStatus.toUpperCase()} — Newly posted jobs enter Admin Trust Queue until KYC approval.',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => context.go('/recruiter/post-job'),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Post a Job'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // KPI & Credit Wallet Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final w = tier == ScreenTier.mobile ? (constraints.maxWidth - 12) / 2 : 176.0;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _StatCard('Active Jobs', '${jobs.where((j) => j.status == 'active').length}', LucideIcons.briefcase, NaukriColors.primaryBlue, width: w),
                  _StatCard('Total Applicants', '$totalApplicants', LucideIcons.users, NaukriColors.emerald, width: w),
                  _StatCard('Interviews', '${interviews.length}', LucideIcons.calendar, NaukriColors.purple, width: w),
                  _StatCard('Co. Followers', '$coFollowers', LucideIcons.building2, NaukriColors.primaryBlue, width: w),
                  _StatCard('My Followers', '$myFollowers', LucideIcons.userCheck, NaukriColors.emerald, width: w),
                  _StatCard('Feed Posts', '${feedPosts.length}', LucideIcons.rss, NaukriColors.coralAccent, width: w),
                  _StatCard('Job Credits', '${credits?.jobPost ?? 0}', LucideIcons.fileText, NaukriColors.navyInk, width: w),
                  _StatCard('Hot Vacancy', '${credits?.hotVacancy ?? 0}', LucideIcons.flame, NaukriColors.coralAccent, width: w),
                  _StatCard('Resdex Unlocks', '${credits?.resdexUnlock ?? 0}', LucideIcons.radar, NaukriColors.primaryBlue, width: w),
                  _StatCard('NVite Credits', '${credits?.nvite ?? 0}', LucideIcons.mailCheck, NaukriColors.amber, width: w),
                ],
              );
            },
          ),
          const SizedBox(height: 22),

          // Quick Shortcuts (Naukri Recruiter Ecosystem)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(onPressed: () => context.go('/recruiter/resdex'), icon: const Icon(LucideIcons.radar, size: 16), label: const Text('Search Resdex Database')),
              OutlinedButton.icon(onPressed: () => context.go('/recruiter/ats'), icon: const Icon(LucideIcons.columns3, size: 16), label: const Text('Open RMS ATS Board')),
              OutlinedButton.icon(onPressed: () => context.go('/recruiter/pools'), icon: const Icon(LucideIcons.qrCode, size: 16), label: const Text('Pools, Posts & QR')),
              OutlinedButton.icon(onPressed: () => context.go('/recruiter/billing'), icon: const Icon(LucideIcons.barChart3, size: 16), label: const Text('Analytics & Plans')),
              OutlinedButton.icon(onPressed: () => _openEditVcardDialog(org.id), icon: const Icon(LucideIcons.user, size: 16), label: const Text('Edit Public Recruiter vCard')),
              OutlinedButton.icon(onPressed: () => _openCompanyBrandingDialog(org), icon: const Icon(LucideIcons.building2, size: 16), label: const Text('Company Branding & Logo')),
              FilledButton.tonalIcon(onPressed: () => _openComposePostDialog(org.id, jobs), icon: const Icon(LucideIcons.rss, size: 16), label: const Text('Publish Hiring Post')),
            ],
          ),
          const SizedBox(height: 22),

          // Active Job Mandates Table / Cards
          Text('Your Job Mandates & ATS Pipelines', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 10),
          if (jobs.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text('No jobs posted under this workspace yet.', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    FilledButton(onPressed: () => context.go('/recruiter/post-job'), child: const Text('Post Your First Job')),
                  ],
                ),
              ),
            )
          else
            ...jobs.map((j) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(j.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                            const SizedBox(width: 8),
                            Chip(
                              label: Text(j.status.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
                              backgroundColor: j.status == 'active' ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${j.jobType.toUpperCase()} · ${j.applicantsCount} Applicants · '
                          '${NaukriFormatters.formatRelativeTime(j.publishedAt)}'
                          '${j.blindHiring ? " · Blind Hiring ON" : ""}',
                          style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => context.go('/recruiter/ats?jobId=${j.id}'),
                              icon: const Icon(LucideIcons.columns3, size: 15),
                              label: Text('Open ATS (${j.applicantsCount})'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.go('/recruiter/post-job?jobId=${j.id}', extra: j),
                              icon: const Icon(LucideIcons.pencil, size: 15),
                              label: const Text('Edit Job'),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Change Job Status',
                              onSelected: (st) async {
                                await ref.read(recruiterRepositoryProvider).updateJobStatus(j.id, st);
                                ref.invalidate(recruiterOrgJobsProvider);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'active', child: Text('Set Active')),
                                PopupMenuItem(value: 'paused', child: Text('Pause Hiring')),
                                PopupMenuItem(value: 'closed', child: Text('Close Position')),
                              ],
                              child: const Chip(
                                avatar: Icon(LucideIcons.slidersHorizontal, size: 14),
                                label: Text('Status', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )),
          const SizedBox(height: 22),

          // Interviews & Submitted Panel Scorecards
          Text('Upcoming Interviews & Submitted Panel Scorecards', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 10),
          if (interviews.isEmpty && scorecards.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text('No interviews or evaluation scorecards yet. Schedule interview rounds from RMS ATS.', style: TextStyle(color: NaukriColors.mutedText)),
              ),
            )
          else ...[
            ...interviews.take(5).map((iv) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: NaukriColors.purpleTint,
                      child: Icon(LucideIcons.calendar, size: 17, color: NaukriColors.purple),
                    ),
                    title: Text('${iv.roundTitle} · ${iv.jobTitle}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: Text('${iv.mode.toUpperCase()} · Status: ${iv.status.toUpperCase()}', style: const TextStyle(fontSize: 12)),
                    trailing: TextButton(
                      onPressed: () => context.go('/recruiter/ats?jobId=${iv.jobId}'),
                      child: const Text('ATS'),
                    ),
                  ),
                )),
            ...scorecards.take(5).map((sc) {
              final iv = sc['interviews'] as Map?;
              final jobTitle = (iv?['jobs'] as Map?)?['title']?.toString() ?? 'Mandate';
              final interviewer = (sc['profiles'] as Map?)?['full_name']?.toString() ?? 'Panelist';
              final rec = sc['overall_recommendation']?.toString() ?? '';
              final scores = Map<String, dynamic>.from(sc['criteria_scores'] as Map? ?? const {});
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${iv?['round_title'] ?? 'Interview'} ($jobTitle) · Reviewed by $interviewer', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          ),
                          Chip(
                            label: Text(rec.toUpperCase().replaceAll('_', ' '), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            backgroundColor: rec.contains('hire') && !rec.contains('no_') ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Scores — Tech: ${scores['technical'] ?? '-'}/5 · Architecture: ${scores['architecture'] ?? '-'}/5 · Communication: ${scores['communication'] ?? '-'}/5',
                        style: const TextStyle(fontSize: 12, color: NaukriColors.slateText),
                      ),
                      if ((sc['strengths']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('Strengths: ${sc['strengths']}', style: const TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Future<void> _openCompanyBrandingDialog(OrganizationSummary org) async {
    final nameCtrl = TextEditingController(text: org.name);
    final webCtrl = TextEditingController(text: org.websiteUrl ?? '');
    final cityCtrl = TextEditingController(text: org.hqCity);
    final aboutCtrl = TextEditingController(text: org.about);
    final tax = ref.read(taxonomyProvider).value;
    final industries = tax?.industries ?? const ['Software Product & SaaS', 'IT Services & Consulting', 'FinTech & Banking', 'E-Commerce & Retail'];
    String companyType = org.companyType;
    String industry = org.industryName.isNotEmpty ? org.industryName : industries.first;
    String headcount = org.headcountRange.isNotEmpty ? org.headcountRange : '51-200';
    List<String> perks = List<String>.from(org.perks);
    String? logoUrl = org.logoUrl;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Company Microsite Branding & Logo',
          subtitle: 'Updates your Company Showcase, Job Cards & Follow feed presence.',
          primaryLabel: 'Save Branding',
          saving: saving,
          maxWidth: 540,
          onSave: () async {
            if (nameCtrl.text.trim().isEmpty) return;
            setS(() => saving = true);
            try {
              await ref.read(recruiterRepositoryProvider).updateOrganizationBranding(
                    orgId: org.id,
                    name: nameCtrl.text,
                    websiteUrl: webCtrl.text,
                    companyType: companyType,
                    industryName: industry,
                    headcountRange: headcount,
                    hqCity: cityCtrl.text,
                    about: aboutCtrl.text,
                    perks: perks,
                  );
              await ref.read(authControllerProvider.notifier).reloadSession(force: true);
              ref.invalidate(recruiterOrgJobsProvider);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Company branding updated!')));
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update error: $e'), backgroundColor: NaukriColors.rose));
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: NaukriColors.primaryBlueTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: NaukriColors.hairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: (logoUrl != null && logoUrl!.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: logoUrl!,
                            width: 58,
                            height: 58,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => Text(
                              org.name.isNotEmpty ? org.name[0].toUpperCase() : 'C',
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                            ),
                          )
                        : Text(org.name.isNotEmpty ? org.name[0].toUpperCase() : 'C', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg', 'webp']);
                            if (file == null) return;
                            final bytes = await file.readAsBytes();
                            if (bytes.isEmpty) return;
                            setS(() => saving = true);
                            try {
                              final url = await ref.read(recruiterRepositoryProvider).uploadOrgLogo(orgId: org.id, fileName: file.name, bytes: bytes);
                              setS(() {
                                logoUrl = url;
                                saving = false;
                              });
                            } catch (e) {
                              setS(() => saving = false);
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Logo upload failed: $e')));
                            }
                          },
                    icon: const Icon(LucideIcons.upload, size: 15),
                    label: const Text('Upload Company Logo'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Brand / Display Name *')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: webCtrl, decoration: const InputDecoration(labelText: 'Official Website URL'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'Headquarters City'))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Company Type',
                      value: companyType,
                      options: const [
                        NaukriSelectOption(value: 'startup', label: 'Startup'),
                        NaukriSelectOption(value: 'unicorn', label: 'Unicorn'),
                        NaukriSelectOption(value: 'indian_mnc', label: 'Indian MNC'),
                        NaukriSelectOption(value: 'foreign_mnc', label: 'Foreign MNC'),
                        NaukriSelectOption(value: 'corporate', label: 'Corporate'),
                        NaukriSelectOption(value: 'agency', label: 'Agency / Consultancy'),
                      ],
                      onChanged: (v) => setS(() => companyType = v ?? companyType),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Headcount',
                      value: headcount,
                      options: const ['1-10', '11-50', '51-200', '201-500', '501-1000', '1001-5000', '10000+']
                          .map((h) => NaukriSelectOption(value: h, label: h))
                          .toList(),
                      onChanged: (v) => setS(() => headcount = v ?? headcount),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              NaukriSelectField<String>(
                label: 'Primary Industry',
                value: industry,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                options: industries.map((i) => NaukriSelectOption(value: i, label: i)).toList(),
                onChanged: (v) => setS(() => industry = v ?? industry),
              ),
              const SizedBox(height: 10),
              NaukriMultiSelectField(
                label: 'Employer Benefits & Culture Perks',
                selectedValues: perks,
                options: const ['Health Insurance', 'ESOPs', 'Remote Friendly', 'Flexible Hours', '5-Day Week', 'Learning Budget', 'Free Meals'],
                onChanged: (vals) => setS(() => perks = vals),
              ),
              const SizedBox(height: 10),
              TextField(controller: aboutCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'About Company & Mission')),
            ],
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    webCtrl.dispose();
    cityCtrl.dispose();
    aboutCtrl.dispose();
  }

  Future<void> _openEditVcardDialog(int orgId) async {
    final desigCtrl = TextEditingController(text: 'Lead Technical Recruiter');
    final bioCtrl = TextEditingController(text: 'Hiring Flutter, Backend, and Product talent. Fast 24h feedback!');
    List<String> domains = ['Flutter', 'Full-Stack', 'Cloud', 'Product'];
    bool pub = true;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Public Recruiter vCard & Follower Profile',
          primaryLabel: 'Save vCard',
          saving: saving,
          maxWidth: 480,
          onSave: () async {
            setS(() => saving = true);
            try {
              await ref.read(recruiterRepositoryProvider).updateRecruiterVcard(
                    orgId: orgId,
                    designation: desigCtrl.text.trim(),
                    bio: bioCtrl.text.trim(),
                    isPublic: pub,
                    hiringDomains: domains,
                  );
              ref.invalidate(recruiterOrgFeedProvider);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recruiter vCard updated!')));
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e'), backgroundColor: NaukriColors.rose));
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: desigCtrl, decoration: const InputDecoration(labelText: 'Designation')),
              const SizedBox(height: 12),
              TextField(controller: bioCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Recruiter Bio & Hiring Focus')),
              const SizedBox(height: 12),
              NaukriMultiSelectField(
                label: 'Hiring Domains',
                selectedValues: domains,
                options: const ['Flutter', 'Full-Stack', 'Backend', 'AI & ML', 'Cloud & DevOps', 'Product', 'Data Engineering', 'Design'],
                onChanged: (vals) => setS(() => domains = vals),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                value: pub,
                onChanged: (v) => setS(() => pub = v),
                title: const Text('Allow candidates to Follow my Recruiter Profile'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
    desigCtrl.dispose();
    bioCtrl.dispose();
  }

  Future<void> _openComposePostDialog(int orgId, List<dynamic> jobs) async {
    String postType = 'hiring_alert';
    int? selectedJobId = jobs.isNotEmpty ? jobs.first.id as int : null;
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final tagsCtrl = TextEditingController(text: 'HiringNow, Engineering, India');
    bool pin = false;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Publish Hiring Post to Followers Feed',
          primaryLabel: 'Publish Post',
          saving: saving,
          maxWidth: 500,
          onSave: () async {
            if (titleCtrl.text.trim().isEmpty || bodyCtrl.text.trim().isEmpty) return;
            setS(() => saving = true);
            try {
              await ref.read(recruiterRepositoryProvider).createFeedPost(
                    orgId: orgId,
                    postType: postType,
                    title: titleCtrl.text,
                    body: bodyCtrl.text,
                    jobId: selectedJobId,
                    tags: tagsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
                    isPinned: pin,
                  );
              ref.invalidate(recruiterOrgFeedProvider);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Hiring post published & followers notified!')));
              }
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: NaukriColors.rose));
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Post Category',
                value: postType,
                options: const [
                  NaukriSelectOption(value: 'hiring_alert', label: 'Hiring Alert'),
                  NaukriSelectOption(value: 'walkin_update', label: 'Walk-In Drive Announcement'),
                  NaukriSelectOption(value: 'company_culture', label: 'Company Culture & Life'),
                  NaukriSelectOption(value: 'interview_tip', label: 'Interview Prep Guide'),
                  NaukriSelectOption(value: 'referral_open', label: 'Referral & FastForward Open'),
                  NaukriSelectOption(value: 'leadership_note', label: 'Engineering / Leadership Note'),
                ],
                onChanged: (v) => setS(() => postType = v ?? 'hiring_alert'),
              ),
              const SizedBox(height: 12),
              if (jobs.isNotEmpty) ...[
                NaukriSelectField<int?>(
                  label: 'Attach Open Job (Optional 1-Tap Apply)',
                  value: selectedJobId,
                  searchable: true,
                  options: [
                    const NaukriSelectOption<int?>(value: null, label: 'No Attached Job'),
                    ...jobs.map((j) => NaukriSelectOption<int?>(value: j.id as int, label: j.title as String)),
                  ],
                  onChanged: (v) => setS(() => selectedJobId = v),
                ),
                const SizedBox(height: 12),
              ],
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Headline *')),
              const SizedBox(height: 10),
              TextField(controller: bodyCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Update / Message for Followers *')),
              const SizedBox(height: 10),
              TextField(controller: tagsCtrl, decoration: const InputDecoration(labelText: 'Hashtags (comma-separated)')),
              SwitchListTile(
                value: pin,
                onChanged: (v) => setS(() => pin = v),
                title: const Text('Pin Post to Top of Company & Following Feed'),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
    tagsCtrl.dispose();
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.label, this.val, this.icon, this.color, {this.width = 172});
  final String label;
  final String val;
  final IconData icon;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final parsed = int.tryParse(val.trim());
    return SizedBox(
      width: width,
      child: NaukriHoverSurface(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, size: 18, color: color)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (parsed != null)
                    NaukriAnimatedCounter(
                      value: parsed,
                      builder: (_, v) => Text('$v', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
                    )
                  else
                    Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
