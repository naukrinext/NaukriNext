import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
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
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class RecruiterDashboardPage extends ConsumerStatefulWidget {
  const RecruiterDashboardPage({super.key});

  @override
  ConsumerState<RecruiterDashboardPage> createState() => _RecruiterDashboardPageState();
}

class _RecruiterDashboardPageState extends ConsumerState<RecruiterDashboardPage> {
  final _jobSearchCtrl = TextEditingController();
  String _statusFilter = 'all';

  @override
  void dispose() {
    _jobSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmAndUpdateStatus(JobPosting job, String nextStatus) async {
    final verb = nextStatus == 'closed'
        ? 'Close'
        : nextStatus == 'paused'
            ? 'Pause'
            : 'Re-Activate';
    final isDestructive = nextStatus == 'closed';
    final ok = await showNaukriConfirmDialog(
      context,
      title: '$verb "${job.title}"?',
      message: nextStatus == 'closed'
          ? 'Closing this requisition hides it from candidate search and prevents new applications.'
          : nextStatus == 'paused'
              ? 'Pausing hides this job from search results until you resume it.'
              : 'Make this requisition active and visible to Naukri Next candidates again?',
      confirmLabel: '$verb Requisition',
      destructive: isDestructive,
      icon: nextStatus == 'active' ? LucideIcons.play : LucideIcons.pauseCircle,
    );
    if (!ok) return;
    await ref.read(recruiterRepositoryProvider).updateJobStatus(job.id, nextStatus);
    ref.invalidate(recruiterOrgJobsProvider);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${job.title} marked ${nextStatus.toUpperCase()}.')),
      );
    }
  }

  Future<void> _bumpJobRank(JobPosting job) async {
    try {
      await ref.read(recruiterRepositoryProvider).refreshJobFreshness(job.id);
      ref.invalidate(recruiterOrgJobsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Freshness activity boosted for "${job.title}".')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not boost freshness: $e'), backgroundColor: NaukriColors.rose),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final org = auth.activeOrg;
    if (org == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: NaukriColors.card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: NaukriColors.hairline),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: NaukriColors.primaryBlueTint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(LucideIcons.building2, size: 34, color: NaukriColors.primaryBlue),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Create Your Employer Studio',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Unlock 5 Free Job Posts, 20 Resdex Unlocks, 30 NVites & full candidate ATS.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: NaukriColors.slateText),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => context.go('/auth/recruiter-onboarding'),
                      icon: const Icon(LucideIcons.rocket, size: 16),
                      label: const Text('Setup Employer Workspace'),
                    ),
                  ),
                ],
              ),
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
    final convsAsync = ref.watch(recruiterConversationsProvider);
    final offersAsync = ref.watch(recruiterOffersProvider);
    final tier = Breakpoints.of(context);

    final credits = creditsAsync.value;
    final jobs = jobsAsync.value ?? const <JobPosting>[];
    final interviews = interviewsAsync.value ?? const <InterviewItem>[];
    final scorecards = scorecardsAsync.value ?? const <Map<String, dynamic>>[];
    final convs = convsAsync.value ?? const <Map<String, dynamic>>[];
    final offers = offersAsync.value ?? const <Map<String, dynamic>>[];
    final feedData = feedAsync.value ?? const <String, dynamic>{};
    final coFollowers = (feedData['org_followers_count'] as num?)?.toInt() ?? 0;
    final myFollowers = (feedData['my_followers_count'] as num?)?.toInt() ?? 0;
    final feedPosts = List<FeedPostItem>.from(feedData['posts'] as List? ?? const []);

    final activeJobs = jobs.where((j) => j.status == 'active').toList();
    final hotJobsCount = jobs.where((j) => j.jobType == 'hot_vacancy' && j.status == 'active').length;
    final totalApplicants = jobs.fold<int>(0, (sum, j) => sum + j.applicantsCount);

    final q = _jobSearchCtrl.text.trim().toLowerCase();
    final filteredJobs = jobs.where((j) {
      if (_statusFilter != 'all' && j.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      return j.title.toLowerCase().contains(q) ||
          j.cityNames.any((c) => c.toLowerCase().contains(q)) ||
          j.mustHaveSkills.any((s) => s.toLowerCase().contains(q));
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(recruiterCreditsProvider);
        ref.invalidate(recruiterOrgJobsProvider);
        ref.invalidate(recruiterInterviewsProvider);
        ref.invalidate(recruiterScorecardsProvider);
        ref.invalidate(recruiterOrgFeedProvider);
        ref.invalidate(recruiterConversationsProvider);
        ref.invalidate(recruiterOffersProvider);
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (tier == ScreenTier.mobile)
            // Edge-to-edge Royal Blue Mobile Hero matching User Side Home
            Container(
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
                              tooltip: 'Open Recruiter Menu',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                              icon: const Icon(LucideIcons.menu, size: 20, color: Colors.white),
                              onPressed: () => Scaffold.maybeOf(ctx)?.openDrawer(),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: NaukriBrandLogo(portalLabel: 'RMS STUDIO', compact: true, onDark: true),
                          ),
                          if (auth.isSignedIn) const NaukriNotificationsBellButton(onDark: true),
                          NaukriAccountMenuButton(auth: auth, onDark: true),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(13),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                            ),
                            clipBehavior: Clip.antiAlias,
                            alignment: Alignment.center,
                            child: (org.logoUrl != null && org.logoUrl!.isNotEmpty)
                                ? CachedNetworkImage(
                                    imageUrl: org.logoUrl!,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => Text(
                                      org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O',
                                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                                    ),
                                  )
                                : Text(
                                    org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O',
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      org.name,
                                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: org.isVerified ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        org.isVerified ? 'KYC VERIFIED' : 'KYC ${org.kycStatus.toUpperCase()}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: org.isVerified ? NaukriColors.emerald : NaukriColors.amber,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${activeJobs.length} Active Roles · $totalApplicants Applicants · $coFollowers Followers',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.90)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (!org.isVerified) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: NaukriColors.amberTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            children: [
                              Icon(LucideIcons.shieldAlert, size: 14, color: NaukriColors.amber),
                              SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  'KYC Verification in progress — Draft jobs now.',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: NaukriColors.navyInk),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Material(
                        elevation: 6,
                        shadowColor: const Color(0x33072B7E),
                        color: NaukriColors.card,
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: NaukriColors.card,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.search, size: 17, color: NaukriColors.mutedText),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _jobSearchCtrl,
                                  onChanged: (_) => setState(() {}),
                                  onSubmitted: (_) => context.go('/recruiter/resdex'),
                                  decoration: const InputDecoration(
                                    hintText: 'Filter jobs or tap -> for Resdex talent...',
                                    hintStyle: TextStyle(fontSize: 13, color: NaukriColors.mutedText),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Open Resdex Talent Search',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => context.go('/recruiter/resdex'),
                                icon: const CircleAvatar(
                                  radius: 15,
                                  backgroundColor: NaukriColors.primaryBlueTint,
                                  child: Icon(LucideIcons.radar, size: 15, color: NaukriColors.primaryBlue),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
              child: NaukriReveal(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [NaukriColors.heroNavyDark, NaukriColors.heroBlueMid, NaukriColors.primaryBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 16,
                        runSpacing: 14,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 460,
                            child: Row(
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  alignment: Alignment.center,
                                  child: (org.logoUrl != null && org.logoUrl!.isNotEmpty)
                                      ? CachedNetworkImage(
                                          imageUrl: org.logoUrl!,
                                          width: 54,
                                          height: 54,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, _, _) => Text(
                                            org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O',
                                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                                          ),
                                        )
                                      : Text(
                                          org.name.isNotEmpty ? org.name[0].toUpperCase() : 'O',
                                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            org.name,
                                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: org.isVerified ? NaukriColors.emeraldTint : NaukriColors.amberTint,
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              org.isVerified ? 'KYC VERIFIED' : 'KYC ${org.kycStatus.toUpperCase()}',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: org.isVerified ? NaukriColors.emerald : NaukriColors.amber,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${org.industryName} · ${org.hqCity} · $coFollowers Org Followers · $myFollowers Personal',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.88)),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: () => context.go('/recruiter/post-job'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: NaukriColors.primaryBlue,
                                ),
                                icon: const Icon(LucideIcons.plus, size: 15),
                                label: const Text('Post Job'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go('/recruiter/resdex'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                                ),
                                icon: const Icon(LucideIcons.radar, size: 15),
                                label: const Text('Search Resdex'),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Employer Brand & Studio Actions',
                                onSelected: (v) {
                                  if (v == 'brand') _openCompanyBrandingDialog(org);
                                  if (v == 'vcard') _openEditVcardDialog(org.id);
                                  if (v == 'post') _openComposePostDialog(org.id, jobs);
                                  if (v == 'inbox') context.go('/recruiter/inbox');
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: 'brand',
                                    child: ListTile(leading: Icon(LucideIcons.building2, size: 17), title: Text('Edit Company Brand & Logo'), dense: true),
                                  ),
                                  PopupMenuItem(
                                    value: 'vcard',
                                    child: ListTile(leading: Icon(LucideIcons.userCheck, size: 17), title: Text('Edit Public Recruiter vCard'), dense: true),
                                  ),
                                  PopupMenuItem(
                                    value: 'post',
                                    child: ListTile(leading: Icon(LucideIcons.megaphone, size: 17), title: Text('Publish Follower Hiring Update'), dense: true),
                                  ),
                                  PopupMenuDivider(),
                                  PopupMenuItem(
                                    value: 'inbox',
                                    child: ListTile(leading: Icon(LucideIcons.messagesSquare, size: 17), title: Text('Candidate Chat, Offers & Team'), dense: true),
                                  ),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(LucideIcons.sparkles, size: 15, color: Colors.white),
                                      SizedBox(width: 6),
                                      Flexible(
                                        child: Text('Brand & Tools', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                                      ),
                                      SizedBox(width: 4),
                                      Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.white),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (!org.isVerified) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: NaukriColors.amberTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            children: [
                              Icon(LucideIcons.shieldAlert, size: 16, color: NaukriColors.amber),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'KYC Verification in progress — Draft & queue jobs now; verified organizations publish instantaneously.',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: NaukriColors.navyInk),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

          Padding(
            padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 14 : 24, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [

          // 8-Tile Pastel Recruiter Quick-Action Grid matching Seeker Mobile UI
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 960 ? 8 : 4;
              const spacing = 10.0;
              final itemW = ((c.maxWidth - spacing * (cols - 1)) / cols).clamp(64.0, 220.0);
              final tiles = [
                NaukriQuickActionTile(
                  icon: LucideIcons.plusCircle,
                  label: 'Post Job',
                  iconColor: NaukriColors.primaryBlue,
                  iconBgColor: const Color(0xFFEAF1FF),
                  onTap: () => context.go('/recruiter/post-job'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.radar,
                  label: 'Resdex',
                  iconColor: const Color(0xFF0F9D7A),
                  iconBgColor: const Color(0xFFE6FAF5),
                  onTap: () => context.go('/recruiter/resdex'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.columns3,
                  label: 'ATS Board',
                  iconColor: const Color(0xFF2563EB),
                  iconBgColor: const Color(0xFFEBF5FF),
                  onTap: () => context.go('/recruiter/ats'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.messagesSquare,
                  label: 'Chat Inbox',
                  iconColor: const Color(0xFF0EA5A4),
                  iconBgColor: const Color(0xFFE8FBF4),
                  onTap: () => context.go('/recruiter/inbox'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.indianRupee,
                  label: 'Offers',
                  iconColor: NaukriColors.purple,
                  iconBgColor: const Color(0xFFF3EEFF),
                  onTap: () => context.go('/recruiter/inbox?tab=1'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.users,
                  label: 'Team',
                  iconColor: const Color(0xFF4F46E5),
                  iconBgColor: const Color(0xFFEEF2FF),
                  onTap: () => context.go('/recruiter/inbox?tab=2'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.qrCode,
                  label: 'Pools & QR',
                  iconColor: const Color(0xFF0284C7),
                  iconBgColor: const Color(0xFFE0F2FE),
                  onTap: () => context.go('/recruiter/pools'),
                ),
                NaukriQuickActionTile(
                  icon: LucideIcons.barChart3,
                  label: 'Analytics',
                  iconColor: NaukriColors.coralAccent,
                  iconBgColor: NaukriColors.coralTint,
                  onTap: () => context.go('/recruiter/billing'),
                ),
              ];
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: tiles.map((t) => SizedBox(width: itemW, child: t)).toList(),
              );
            },
          ),

          const SizedBox(height: 16),

          // 2. 4 Executive Hiring Pulse KPI Cards
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 960 ? 4 : 2;
              const spacing = 12.0;
              final itemW = ((c.maxWidth - spacing * (cols - 1)) / cols).clamp(140.0, 400.0);
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  _PulseKpiCard(
                    width: itemW,
                    title: 'Active Requisitions',
                    value: activeJobs.length,
                    subtitle: hotJobsCount > 0 ? '$hotJobsCount Hot Vacancy live' : '${jobs.length} total jobs created',
                    icon: LucideIcons.briefcase,
                    color: NaukriColors.primaryBlue,
                    onTap: () => context.go('/recruiter/ats'),
                  ),
                  _PulseKpiCard(
                    width: itemW,
                    title: 'Pipeline Applicants',
                    value: totalApplicants,
                    subtitle: '${interviews.length} interviews · ${offers.length} offers',
                    icon: LucideIcons.users,
                    color: NaukriColors.emerald,
                    onTap: () => context.go('/recruiter/ats'),
                  ),
                  _PulseKpiCard(
                    width: itemW,
                    title: 'Resdex & NVite Credits',
                    value: (credits?.resdexUnlock ?? 0) + (credits?.nvite ?? 0),
                    subtitle: '${credits?.jobPost ?? 0} Job Posts · ${credits?.hotVacancy ?? 0} Hot',
                    icon: LucideIcons.wallet,
                    color: NaukriColors.purple,
                    onTap: () => context.go('/recruiter/billing'),
                  ),
                  _PulseKpiCard(
                    width: itemW,
                    title: 'Candidate Threads',
                    value: convs.length,
                    subtitle: '${scorecards.length} interview scorecards',
                    icon: LucideIcons.messagesSquare,
                    color: NaukriColors.coralAccent,
                    onTap: () => context.go('/recruiter/inbox'),
                  ),
                ],
              );
            },
          ),

          const SizedBox(height: 18),

          // 3. Managed Requisitions + Agenda/Brand Split
          if (tier == ScreenTier.desktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: _buildRequisitionsSection(jobsAsync, filteredJobs, org.name)),
                const SizedBox(width: 18),
                Expanded(flex: 5, child: _buildSideAgendaSection(org, jobs, interviews, scorecards, convs, feedPosts)),
              ],
            )
          else ...[
            _buildRequisitionsSection(jobsAsync, filteredJobs, org.name),
            const SizedBox(height: 16),
            _buildSideAgendaSection(org, jobs, interviews, scorecards, convs, feedPosts),
          ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequisitionsSection(AsyncValue<List<JobPosting>> jobsAsync, List<JobPosting> filteredJobs, String orgName) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: NaukriColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Managed Job Requisitions', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                  Text('Review pipeline, bump rank activity, clone, or adjust hiring status.', style: TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () => context.go('/recruiter/post-job'),
                icon: const Icon(LucideIcons.plus, size: 14),
                label: const Text('New Job'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: TextField(
                  controller: _jobSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Filter requisitions by title, city, or skill...',
                    isDense: true,
                    prefixIcon: const Icon(LucideIcons.search, size: 16, color: NaukriColors.mutedText),
                    suffixIcon: _jobSearchCtrl.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(LucideIcons.x, size: 15),
                            onPressed: () => setState(() => _jobSearchCtrl.clear()),
                          ),
                  ),
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: const [
                  ('all', 'All'),
                  ('active', 'Active'),
                  ('paused', 'Paused'),
                  ('closed', 'Closed'),
                ].map((pair) {
                  return ChoiceChip(
                    label: Text(pair.$2),
                    selected: _statusFilter == pair.$1,
                    onSelected: (_) => setState(() => _statusFilter = pair.$1),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          jobsAsync.when(
            loading: () => const NaukriListSkeleton(count: 3, padding: EdgeInsets.zero),
            error: (e, _) => Text('Failed to load requisitions: $e', style: const TextStyle(color: NaukriColors.rose)),
            data: (allJobs) {
              if (allJobs.isEmpty) {
                return NaukriEmptyState(
                  icon: LucideIcons.briefcase,
                  title: 'No Job Requisitions Yet',
                  subtitle: 'Use role templates to publish your first opening and receive ranked applicants.',
                  action: FilledButton.icon(
                    onPressed: () => context.go('/recruiter/post-job'),
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('Post First Job'),
                  ),
                );
              }
              if (filteredJobs.isEmpty) {
                return const NaukriEmptyState(
                  icon: LucideIcons.filterX,
                  title: 'No Matching Requisitions',
                  subtitle: 'Clear the search text or switch status tabs to view all requisitions.',
                );
              }
              return Column(
                children: filteredJobs.map((j) {
                  final fillTarget = (j.openingsCount * 10).clamp(10, 100);
                  final progress = (j.applicantsCount / fillTarget).clamp(0.06, 1.0);
                  final statusColor = j.status == 'active'
                      ? NaukriColors.emerald
                      : (j.status == 'paused' ? NaukriColors.amber : NaukriColors.mutedText);
                  final statusBg = j.status == 'active'
                      ? NaukriColors.emeraldTint
                      : (j.status == 'paused' ? NaukriColors.amberTint : NaukriColors.canvas);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      Text(j.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                                      if (j.jobType == 'hot_vacancy')
                                        const _StatusPill(label: 'HOT VACANCY', color: NaukriColors.coralAccent, bgColor: NaukriColors.coralTint),
                                      if (j.jobType == 'walk_in')
                                        const _StatusPill(label: 'WALK-IN DRIVE', color: NaukriColors.purple, bgColor: NaukriColors.purpleTint),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  if (j.clientOrgName != null && j.clientOrgName!.trim().isNotEmpty) ...[
                                    Text(
                                      'Hiring Company: ${j.clientOrgName!.trim()}',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                                    ),
                                    const SizedBox(height: 2),
                                  ],
                                  Text(
                                    '${j.cityNames.join(', ')} · ${NaukriFormatters.formatSalaryRange(minAmount: j.salaryMin, maxAmount: j.salaryMax, currency: j.salaryCurrency, hideSalary: j.hideSalary)} · ${j.openingsCount} Openings',
                                    style: const TextStyle(fontSize: 12, color: NaukriColors.slateText),
                                  ),
                                ],
                              ),
                            ),
                            _StatusPill(label: j.status.toUpperCase(), color: statusColor, bgColor: statusBg),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (Breakpoints.of(context) == ScreenTier.mobile) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 6,
                              backgroundColor: NaukriColors.canvas,
                              color: j.applicantsCount >= 5 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${j.applicantsCount} applicants · ${j.viewsCount} views',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.slateText),
                          ),
                        ] else
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 6,
                                    backgroundColor: NaukriColors.canvas,
                                    color: j.applicantsCount >= 5 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  '${j.applicantsCount} applicants · ${j.viewsCount} views',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.slateText),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => context.go('/recruiter/ats?jobId=${j.id}'),
                              icon: const Icon(LucideIcons.columns3, size: 14),
                              label: Text('Review ATS (${j.applicantsCount})'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.go('/recruiter/post-job?jobId=${j.id}', extra: j),
                              icon: const Icon(LucideIcons.pencil, size: 14),
                              label: const Text('Edit'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => context.go('/recruiter/post-job?cloneId=${j.id}', extra: j),
                              icon: const Icon(LucideIcons.copy, size: 14),
                              label: const Text('Clone'),
                            ),
                            TextButton.icon(
                              onPressed: () => _bumpJobRank(j),
                              icon: const Icon(LucideIcons.trendingUp, size: 14),
                              label: const Text('Bump Rank'),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Change Requisition Status',
                              onSelected: (nextStatus) => _confirmAndUpdateStatus(j, nextStatus),
                              itemBuilder: (_) => [
                                if (j.status != 'active')
                                  const PopupMenuItem(value: 'active', child: Text('Activate / Resume')),
                                if (j.status == 'active')
                                  const PopupMenuItem(value: 'paused', child: Text('Pause Listing')),
                                if (j.status != 'closed')
                                  const PopupMenuItem(
                                    value: 'closed',
                                    child: Text('Close Requisition', style: TextStyle(color: NaukriColors.rose)),
                                  ),
                              ],
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: NaukriColors.hairline),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.slidersHorizontal, size: 14, color: NaukriColors.slateText),
                                    SizedBox(width: 4),
                                    Text('Status', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: NaukriColors.slateText)),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSideAgendaSection(
    OrganizationSummary org,
    List<JobPosting> jobs,
    List<InterviewItem> interviews,
    List<Map<String, dynamic>> scorecards,
    List<Map<String, dynamic>> convs,
    List<FeedPostItem> feedPosts,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Card A: Upcoming Interviews & Inbox Shortcut
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: NaukriColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: NaukriColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Hiring Agenda & Inbox', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                  ),
                  TextButton(
                    onPressed: () => context.go('/recruiter/inbox'),
                    child: Text('Inbox (${convs.length})'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (interviews.isEmpty)
                const Text(
                  'No interviews scheduled yet. Move applicants to Shortlisted in ATS and send 3 self-service slots.',
                  style: TextStyle(fontSize: 12.5, color: NaukriColors.mutedText),
                )
              else
                ...interviews.take(3).map((iv) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: NaukriColors.primaryBlueTint,
                      child: Icon(
                        iv.mode == 'in_person' ? LucideIcons.mapPin : LucideIcons.video,
                        size: 15,
                        color: NaukriColors.primaryBlue,
                      ),
                    ),
                    title: Text('${iv.roundTitle} · ${iv.jobTitle}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(
                      iv.confirmedStartAt != null ? 'Booked by candidate' : '${iv.proposedSlots.length} self-service slots proposed',
                      style: const TextStyle(fontSize: 11.5, color: NaukriColors.slateText),
                    ),
                    trailing: TextButton(
                      onPressed: () => context.go('/recruiter/ats?jobId=${iv.jobId}'),
                      child: const Text('ATS'),
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Card B: Interview Panel Scorecards
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: NaukriColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: NaukriColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Recent Interview Scorecards', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
              const SizedBox(height: 8),
              if (scorecards.isEmpty)
                const Text(
                  'Submit structured Technical, Architecture & Ownership ratings inside the ATS panel.',
                  style: TextStyle(fontSize: 12.5, color: NaukriColors.mutedText),
                )
              else
                ...scorecards.take(3).map((sc) {
                  final iv = sc['interviews'] as Map? ?? const {};
                  final jobTitle = (iv['jobs'] as Map?)?['title']?.toString() ?? 'Interview Round';
                  final interviewer = (sc['profiles'] as Map?)?['full_name']?.toString() ?? 'Interviewer';
                  final rec = sc['overall_recommendation']?.toString() ?? 'hire';
                  final isPositive = rec.contains('hire') && !rec.contains('no_hire');
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 15,
                      backgroundColor: isPositive ? NaukriColors.emeraldTint : NaukriColors.roseTint,
                      child: Icon(
                        isPositive ? LucideIcons.thumbsUp : LucideIcons.thumbsDown,
                        size: 14,
                        color: isPositive ? NaukriColors.emerald : NaukriColors.rose,
                      ),
                    ),
                    title: Text(jobTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text('$interviewer · ${sc['strengths'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                    trailing: _StatusPill(
                      label: rec.replaceAll('_', ' ').toUpperCase(),
                      color: isPositive ? NaukriColors.emerald : NaukriColors.rose,
                      bgColor: isPositive ? NaukriColors.emeraldTint : NaukriColors.roseTint,
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Card C: Employer Feed & Public vCard
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: NaukriColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: NaukriColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Employer Brand Feed', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(onPressed: () => _openEditVcardDialog(org.id), child: const Text('vCard')),
                      FilledButton.tonalIcon(
                        onPressed: () => _openComposePostDialog(org.id, jobs),
                        icon: const Icon(LucideIcons.plus, size: 14),
                        label: const Text('Post'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (feedPosts.isEmpty)
                const Text(
                  'Share hiring alerts, culture snapshots, or walk-in announcements to engage followers.',
                  style: TextStyle(fontSize: 12.5, color: NaukriColors.mutedText),
                )
              else
                ...feedPosts.take(3).map((p) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: NaukriColors.canvas,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: NaukriColors.hairline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            ),
                            IconButton(
                              tooltip: p.isPinned ? 'Unpin Post' : 'Pin Post',
                              visualDensity: VisualDensity.compact,
                              onPressed: () async {
                                await ref.read(recruiterRepositoryProvider).togglePinPost(p.id, !p.isPinned);
                                ref.invalidate(recruiterOrgFeedProvider);
                              },
                              icon: Icon(LucideIcons.pin, size: 14, color: p.isPinned ? NaukriColors.primaryBlue : NaukriColors.mutedText),
                            ),
                            IconButton(
                              tooltip: 'Delete Post',
                              visualDensity: VisualDensity.compact,
                              onPressed: () async {
                                final ok = await showNaukriConfirmDialog(
                                  context,
                                  title: 'Delete Hiring Post?',
                                  message: 'Remove "${p.title}" from the public company feed?',
                                  confirmLabel: 'Delete Post',
                                  destructive: true,
                                  icon: LucideIcons.trash2,
                                );
                                if (!ok) return;
                                await ref.read(recruiterRepositoryProvider).deleteFeedPost(p.id);
                                ref.invalidate(recruiterOrgFeedProvider);
                              },
                              icon: const Icon(LucideIcons.trash2, size: 14, color: NaukriColors.rose),
                            ),
                          ],
                        ),
                        Text(p.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openCompanyBrandingDialog(OrganizationSummary org) async {
    final taxonomy = ref.read(taxonomyProvider).value;
    final nameCtrl = TextEditingController(text: org.name);
    final webCtrl = TextEditingController(text: org.websiteUrl ?? '');
    final cityCtrl = TextEditingController(text: org.hqCity);
    final aboutCtrl = TextEditingController(text: org.about);
    String companyType = org.companyType;
    String industry = org.industryName;
    String headcount = org.headcountRange;
    List<String> perks = List<String>.from(org.perks);
    String? logoUrl = org.logoUrl;
    bool saving = false;

    final industries = <String>{
      'Software Product & SaaS',
      'IT Services & Consulting',
      'FinTech & Banking',
      'E-Commerce & Quick Commerce',
      'AI & DeepTech',
      ...?taxonomy?.industries,
      industry,
    }.toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Edit Company Branding & Logo',
          primaryLabel: 'Save Profile',
          saving: saving,
          maxWidth: 560,
          managedDisposables: [nameCtrl, webCtrl, cityCtrl, aboutCtrl],
          onSave: () async {
            if (nameCtrl.text.trim().isEmpty) return;
            final web = webCtrl.text.trim();
            if (web.isNotEmpty && SecurityValidators.parseSafeExternalUri(web) == null) {
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Enter a valid http/https company website URL.'), backgroundColor: NaukriColors.rose),
                );
              }
              return;
            }
            setS(() => saving = true);
            try {
              await ref.read(recruiterRepositoryProvider).updateOrganizationBranding(
                    orgId: org.id,
                    name: nameCtrl.text,
                    websiteUrl: web,
                    companyType: companyType,
                    industryName: industry,
                    headcountRange: headcount,
                    hqCity: cityCtrl.text,
                    about: aboutCtrl.text,
                    perks: perks,
                  );
              await ref.read(authControllerProvider.notifier).reloadSession(force: true);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Company profile updated!')));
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
                            setS(() => saving = true);
                            try {
                              final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg', 'webp']);
                              if (file == null) {
                                if (ctx.mounted) setS(() => saving = false);
                                return;
                              }
                              final bytes = await file.readAsBytes();
                              if (bytes.isEmpty) {
                                if (ctx.mounted) setS(() => saving = false);
                                return;
                              }
                              final url = await ref.read(recruiterRepositoryProvider).uploadOrgLogo(orgId: org.id, fileName: file.name, bytes: bytes);
                              if (ctx.mounted) {
                                setS(() {
                                  logoUrl = url;
                                  saving = false;
                                });
                              }
                            } catch (e) {
                              if (ctx.mounted) setS(() => saving = false);
                              showAppSnackBar('Logo upload failed: $e', isError: true);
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
          managedDisposables: [desigCtrl, bioCtrl],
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
  }

  Future<void> _openComposePostDialog(int orgId, List<JobPosting> jobs) async {
    String postType = 'hiring_alert';
    int? selectedJobId = jobs.isNotEmpty ? jobs.first.id : null;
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
          managedDisposables: [titleCtrl, bodyCtrl, tagsCtrl],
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
                    ...jobs.map((j) => NaukriSelectOption<int?>(value: j.id, label: j.title)),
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
  }
}

class _PulseKpiCard extends StatelessWidget {
  const _PulseKpiCard({
    required this.width,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final double width;
  final String title;
  final int value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: NaukriHoverSurface(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        borderRadius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: color.withValues(alpha: 0.12),
                  child: Icon(icon, size: 17, color: color),
                ),
                const Spacer(),
                const Icon(LucideIcons.arrowUpRight, size: 15, color: NaukriColors.mutedText),
              ],
            ),
            const SizedBox(height: 12),
            NaukriAnimatedCounter(
              value: value,
              builder: (_, v) => Text(
                '$v',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
              ),
            ),
            const SizedBox(height: 2),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
            const SizedBox(height: 2),
            Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color, required this.bgColor});

  final String label;
  final Color color;
  final Color bgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}
