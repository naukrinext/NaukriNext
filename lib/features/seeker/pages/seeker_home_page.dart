import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../../../shared/widgets/social_feed_widgets.dart';
import '../providers/seeker_providers.dart';

class SeekerHomePage extends ConsumerStatefulWidget {
  const SeekerHomePage({super.key});

  @override
  ConsumerState<SeekerHomePage> createState() => _SeekerHomePageState();
}

class _SeekerHomePageState extends ConsumerState<SeekerHomePage> {
  final _mobileSearchCtrl = TextEditingController();
  String _feedTab = 'recommended'; // recommended | hot | early | remote | campus | saved | following

  @override
  void dispose() {
    _mobileSearchCtrl.dispose();
    super.dispose();
  }

  void _triggerSearch(String query, [int? exp, String city = '']) {
    final params = <String, String>{};
    if (query.trim().isNotEmpty) params['q'] = query.trim();
    if (city.trim().isNotEmpty) params['city'] = city.trim();
    if (exp != null) params['exp'] = exp.toString();
    final uri = Uri(path: '/seeker/search', queryParameters: params.isEmpty ? null : params);
    context.go(uri.toString());
  }

  void _openMoreActionsSheet() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Explore More Career Tools', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.05,
                children: [
                  NaukriQuickActionTile(
                    icon: LucideIcons.building2,
                    label: 'Companies',
                    iconColor: NaukriColors.primaryBlue,
                    iconBgColor: NaukriColors.primaryBlueTint,
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/companies');
                    },
                  ),
                  NaukriQuickActionTile(
                    icon: LucideIcons.fileText,
                    label: 'Applies',
                    iconColor: NaukriColors.emerald,
                    iconBgColor: NaukriColors.emeraldTint,
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/applications');
                    },
                  ),
                  NaukriQuickActionTile(
                    icon: LucideIcons.mailCheck,
                    label: 'Inbox',
                    iconColor: NaukriColors.coralAccent,
                    iconBgColor: NaukriColors.coralTint,
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/inbox');
                    },
                  ),
                  NaukriQuickActionTile(
                    icon: LucideIcons.graduationCap,
                    label: 'Campus',
                    iconColor: NaukriColors.purple,
                    iconBgColor: NaukriColors.purpleTint,
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/campus');
                    },
                  ),
                  NaukriQuickActionTile(
                    icon: LucideIcons.calculator,
                    label: 'Offer Vault',
                    iconColor: const Color(0xFF0284C7),
                    iconBgColor: const Color(0xFFE0F2FE),
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/offer-vault');
                    },
                  ),
                  NaukriQuickActionTile(
                    icon: LucideIcons.user,
                    label: 'My Profile',
                    iconColor: NaukriColors.amber,
                    iconBgColor: NaukriColors.amberTint,
                    onTap: () {
                      Navigator.pop(ctx);
                      context.go('/seeker/profile');
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final auth = ref.watch(authControllerProvider);
    final bundleAsync = ref.watch(seekerProfileBundleProvider);
    final jobsAsync = ref.watch(seekerDashboardJobsProvider);
    final companiesAsync = ref.watch(seekerCompaniesProvider);
    final nvitesAsync = ref.watch(seekerNvitesProvider);

    final isMobile = tier == ScreenTier.mobile;
    final hPad = isMobile ? 14.0 : 24.0;

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(seekerDashboardJobsProvider);
        ref.invalidate(seekerProfileBundleProvider);
        ref.invalidate(seekerFollowingFeedProvider);
      },
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Royal Blue Hero + Portrait strictly on Mobile; Desktop/Tablet keeps clean crisp white search hero
            if (isMobile) _buildRoyalBlueMobileHero(context, auth),

            Padding(
              padding: EdgeInsets.fromLTRB(hPad, isMobile ? 16 : 18, hPad, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isMobile) ...[
                    _buildDesktopHeroSearchCard(context, auth),
                    const SizedBox(height: 20),
                  ] else ...[
                    // 8-Tile Rounded Quick-Action Icon Grid (mobile layout)
                    _buildQuickActionGrid(context, tier),
                    const SizedBox(height: 20),
                  ],

                  // 3-Column Desktop / 2-Column Tablet / 1-Column Mobile Feed & Rails
                  if (tier == ScreenTier.desktop)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 280,
                          child: _buildLeftProfileRail(context, auth, bundleAsync.value),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: _buildCenterJobFeed(context, jobsAsync, companiesAsync),
                        ),
                        const SizedBox(width: 20),
                        SizedBox(
                          width: 300,
                          child: _buildRightInsightsRail(context, auth, bundleAsync.value, nvitesAsync.value ?? const []),
                        ),
                      ],
                    )
                  else if (tier == ScreenTier.tablet)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 260,
                          child: Column(
                            children: [
                              _buildLeftProfileRail(context, auth, bundleAsync.value),
                              const SizedBox(height: 16),
                              _buildRightInsightsRail(context, auth, bundleAsync.value, nvitesAsync.value ?? const []),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: _buildCenterJobFeed(context, jobsAsync, companiesAsync)),
                      ],
                    )
                  else
                    Column(
                      children: [
                        _buildCenterJobFeed(context, jobsAsync, companiesAsync),
                        const SizedBox(height: 18),
                        _buildLeftProfileRail(context, auth, bundleAsync.value),
                        const SizedBox(height: 16),
                        _buildRightInsightsRail(context, auth, bundleAsync.value, nvitesAsync.value ?? const []),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopHeroSearchCard(BuildContext context, AuthSessionState auth) {
    final fullName = auth.profile?.fullName.trim() ?? '';
    final firstName = auth.isSignedIn && fullName.isNotEmpty ? fullName.split(' ').first : '';
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: NaukriColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: NaukriColors.hairline),
        boxShadow: const [
          BoxShadow(color: Color(0x06121224), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            auth.isSignedIn && firstName.isNotEmpty
                ? 'Find your dream job, $firstName'
                : 'Find your dream job now',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 4),
          const Text(
            '100% KYC-Verified Employers · Anti-Ghost Hiring Pulse · AI ATS Resume Diff',
            style: TextStyle(fontSize: 14, color: NaukriColors.slateText),
          ),
          const SizedBox(height: 16),
          NaukriPillSearchBar(
            onSearch: (q, exp, city) => _triggerSearch(q, exp, city),
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _QuickDiscoverChip(LucideIcons.laptop, 'Remote', () => context.go('/seeker/search?mode=wfh')),
                _QuickDiscoverChip(LucideIcons.flame, 'Hot Vacancies', () => context.go('/seeker/search?type=hot_vacancy')),
                _QuickDiscoverChip(LucideIcons.building2, 'MNCs & Unicorns', () => context.go('/seeker/companies')),
                _QuickDiscoverChip(LucideIcons.graduationCap, 'Naukri Campus', () => context.go('/seeker/campus')),
                _QuickDiscoverChip(LucideIcons.qrCode, 'Walk-In QR Drives', () => context.go('/seeker/campus?tab=qr')),
                _QuickDiscoverChip(LucideIcons.award, 'Skill Badges', () => context.go('/seeker/assessments')),
                _QuickDiscoverChip(LucideIcons.calculator, 'Offer Calculator', () => context.go('/seeker/offer-vault')),
                _QuickDiscoverChip(LucideIcons.bookmark, 'Saved Jobs', () => context.go('/seeker/applications?tab=1')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoyalBlueMobileHero(BuildContext context, AuthSessionState auth) {
    final w = MediaQuery.sizeOf(context).width;
    final showPortrait = w >= 350;
    final portraitWidth = w < 400 ? 132.0 : 156.0;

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
        bottom: false,
        top: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: NaukriBrandLogo(portalLabel: 'Dream • Apply • Grow', compact: true, onDark: true),
                  ),
                  if (auth.isSignedIn) const NaukriNotificationsBellButton(onDark: true),
                  NaukriAccountMenuButton(auth: auth, onDark: true),
                ],
              ),
              const SizedBox(height: 10),
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomLeft,
                children: [
                  if (showPortrait)
                    Positioned(
                      right: -6,
                      bottom: 0,
                      width: portraitWidth + 24,
                      height: 172,
                      child: Image.asset(
                        'assets/images/hero_career_portrait.png',
                        fit: BoxFit.contain,
                        alignment: Alignment.bottomRight,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: showPortrait ? 168 : 0),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(6, 8, showPortrait ? portraitWidth - 2 : 6, 18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Next\nCareer Move\nStarts Here!',
                            style: TextStyle(
                              fontSize: w < 360 ? 20 : 23,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.15,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Find Genuine Jobs, Walk-in Interviews & Grow Your Career',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.90),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              // Crisp white pill search bar strictly inside the Royal Blue container
              Material(
                elevation: 6,
                shadowColor: const Color(0x33072B7E),
                color: NaukriColors.card,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: NaukriColors.card,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.search, size: 18, color: NaukriColors.mutedText),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _mobileSearchCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (v) => _triggerSearch(v),
                          decoration: const InputDecoration(
                            hintText: 'Search jobs by skills, location...',
                            hintStyle: TextStyle(fontSize: 13.5, color: NaukriColors.mutedText),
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
                        tooltip: 'Search Jobs',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _triggerSearch(_mobileSearchCtrl.text),
                        icon: const CircleAvatar(
                          radius: 15,
                          backgroundColor: NaukriColors.primaryBlueTint,
                          child: Icon(LucideIcons.arrowRight, size: 15, color: NaukriColors.primaryBlue),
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
    );
  }

  Widget _buildQuickActionGrid(BuildContext context, ScreenTier tier) {
    final tiles = [
      NaukriQuickActionTile(
        icon: LucideIcons.briefcase,
        label: 'All Jobs',
        iconColor: NaukriColors.primaryBlue,
        iconBgColor: const Color(0xFFEAF1FF),
        onTap: () => context.go('/seeker/search'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.qrCode,
        label: 'Walk-ins',
        iconColor: const Color(0xFF0F9D7A),
        iconBgColor: const Color(0xFFE6FAF5),
        onTap: () => context.go('/seeker/campus?tab=qr'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.sparkles,
        label: 'Freshers',
        iconColor: const Color(0xFF2563EB),
        iconBgColor: const Color(0xFFEBF5FF),
        onTap: () => context.go('/seeker/search?exp=0'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.laptop,
        label: 'Remote',
        iconColor: const Color(0xFF0EA5A4),
        iconBgColor: const Color(0xFFE8FBF4),
        onTap: () => context.go('/seeker/search?mode=wfh'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.bookmark,
        label: 'Saved Jobs',
        iconColor: NaukriColors.purple,
        iconBgColor: const Color(0xFFF3EEFF),
        onTap: () => context.go('/seeker/applications?tab=1'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.circleCheck,
        label: 'Skill Test',
        iconColor: const Color(0xFF4F46E5),
        iconBgColor: const Color(0xFFEEF2FF),
        onTap: () => context.go('/seeker/assessments'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.calculator,
        label: 'Offer Calc',
        iconColor: const Color(0xFF1D4ED8),
        iconBgColor: const Color(0xFFEDF2FF),
        onTap: () => context.go('/seeker/offer-vault'),
      ),
      NaukriQuickActionTile(
        icon: LucideIcons.ellipsis,
        label: 'More',
        iconColor: const Color(0xFF0284C7),
        iconBgColor: const Color(0xFFEBF5FF),
        onTap: _openMoreActionsSheet,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = tier == ScreenTier.desktop ? 8 : 4;
        const spacing = 10.0;
        final itemW = ((constraints.maxWidth - spacing * (cols - 1)) / cols).clamp(64.0, 220.0);
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: tiles.map((t) => SizedBox(width: itemW, child: t)).toList(),
        );
      },
    );
  }

  Widget _buildLeftProfileRail(BuildContext context, AuthSessionState auth, dynamic bundle) {
    if (!auth.isSignedIn) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('New to Naukri Next?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              const Text('Create your profile in 2 mins with Smart Resume Parse & get spotted by verified recruiters.', style: TextStyle(fontSize: 12.5)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => context.go('/auth?mode=register'),
                  child: const Text('Register for Free'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => context.go('/auth'),
                  child: const Text('Login'),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final prof = auth.profile!;
    final cp = bundle?.profile;
    final pct = cp?.completenessScore ?? 20;
    final initials = prof.fullName.trim().isEmpty
        ? 'U'
        : prof.fullName.trim().split(' ').take(2).map((e) => e.isEmpty ? '' : e[0].toUpperCase()).join();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            ProfileCompletenessRing(percentage: pct, initials: initials, avatarUrl: prof.avatarUrl, size: 78),
            const SizedBox(height: 10),
            Text(prof.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
            const SizedBox(height: 3),
            Text(
              (cp?.headline.isNotEmpty ?? false) ? cp!.headline : 'Add Resume Headline to boost visibility',
              style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (cp?.profileRefreshedAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Updated ${NaukriFormatters.formatRelativeTime(cp!.profileRefreshedAt!)}',
                style: const TextStyle(fontSize: 11, color: NaukriColors.emerald, fontWeight: FontWeight.w600),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: NaukriColors.primaryBlueTint.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text('${bundle?.profileViewsCount ?? 0}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                        const Text('Search Views', style: TextStyle(fontSize: 10.5, color: NaukriColors.slateText), textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 28, color: NaukriColors.hairline),
                  Expanded(
                    child: Column(
                      children: [
                        Text('${bundle?.followedOrgsCount ?? 0}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                        const Text('Following', style: TextStyle(fontSize: 10.5, color: NaukriColors.slateText), textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => context.go('/seeker/profile'),
                child: Text(pct < 100 ? 'Complete Profile ($pct%)' : 'Manage My Profile'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await ref.read(seekerRepositoryProvider).updateCandidateProfile({});
                    ref.invalidate(seekerProfileBundleProvider);
                    showAppSnackBar('Profile freshness timestamp boosted for Resdex search!');
                  } catch (e) {
                    showAppSnackBar('Could not boost profile rank: $e', isError: true);
                  }
                },
                icon: const Icon(LucideIcons.sparkles, size: 15),
                label: const Text('Refresh Profile Rank'),
              ),
            ),
            const SizedBox(height: 10),
            const Divider(),
            _RailLink(LucideIcons.fileText, 'My Applications', () => context.go('/seeker/applications')),
            _RailLink(LucideIcons.bookmark, 'Saved Jobs', () => context.go('/seeker/applications?tab=1')),
            _RailLink(LucideIcons.mailCheck, 'NVites & Recruiter Chat', () => context.go('/seeker/inbox')),
            _RailLink(LucideIcons.award, 'Verified Skill Badges', () => context.go('/seeker/assessments')),
            _RailLink(LucideIcons.calculator, 'Offer Vault & CTC Calc', () => context.go('/seeker/offer-vault')),
            _RailLink(LucideIcons.graduationCap, 'Campus & Pathfinder', () => context.go('/seeker/campus')),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterJobFeed(
    BuildContext context,
    AsyncValue<List<JobPosting>> jobsAsync,
    AsyncValue<List<OrganizationSummary>> companiesAsync,
  ) {
    final allJobs = jobsAsync.value ?? const [];
    final companies = companiesAsync.value ?? const [];

    final savedAsync = ref.watch(seekerSavedJobsProvider);
    final followAsync = (_feedTab == 'following')
        ? ref.watch(seekerFollowingFeedProvider)
        : const AsyncData<Map<String, dynamic>>({});

    final savedJobs = savedAsync.value ?? const [];
    final followData = followAsync.value ?? const <String, dynamic>{};
    final followedOrgs = List<OrganizationSummary>.from(followData['followed_orgs'] as List? ?? const []);
    final followedRecruiters = List<OrgMemberItem>.from(followData['followed_recruiters'] as List? ?? const []);
    final followingPosts = List<FeedPostItem>.from(followData['following_posts'] as List? ?? const []);
    final followingJobs = List<JobPosting>.from(followData['following_jobs'] as List? ?? const []);

    List<JobPosting> filtered;
    switch (_feedTab) {
      case 'following':
        filtered = followingJobs;
      case 'hot':
        filtered = allJobs.where((j) => j.jobType == 'hot_vacancy').toList();
      case 'early':
        filtered = allJobs.where((j) => j.isEarlyApplicant).toList();
      case 'remote':
        filtered = allJobs.where((j) => j.workMode == 'wfh' || j.workMode == 'hybrid').toList();
      case 'campus':
        filtered = allJobs.where((j) => j.jobType == 'internship' || j.jobType == 'walk_in').toList();
      case 'saved':
        filtered = savedJobs;
      default:
        filtered = allJobs;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Recommended Jobs Section Header matching reference image
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recommended Jobs',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
              ),
            ),
            TextButton(
              onPressed: () => context.go('/seeker/search'),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('See All', style: TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                  SizedBox(width: 4),
                  Icon(LucideIcons.arrowRight, size: 15, color: NaukriColors.primaryBlue),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Clean Horizontal Feed Filter Tabs
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FeedTabChip('Recommended (${allJobs.length})', _feedTab == 'recommended', () => setState(() => _feedTab = 'recommended')),
              _FeedTabChip('Saved (${savedJobs.length})', _feedTab == 'saved', () => setState(() => _feedTab = 'saved')),
              _FeedTabChip('Following', _feedTab == 'following', () => setState(() => _feedTab = 'following')),
              _FeedTabChip('Hot Vacancies', _feedTab == 'hot', () => setState(() => _feedTab = 'hot')),
              _FeedTabChip('Early Applicant', _feedTab == 'early', () => setState(() => _feedTab = 'early')),
              _FeedTabChip('Remote & Hybrid', _feedTab == 'remote', () => setState(() => _feedTab = 'remote')),
              _FeedTabChip('Walk-In & Campus', _feedTab == 'campus', () => setState(() => _feedTab = 'campus')),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (_feedTab == 'following' && followAsync.isLoading && followedOrgs.isEmpty && followedRecruiters.isEmpty)
          const NaukriJobListSkeleton(count: 2)
        else if (_feedTab == 'following') ...[
          if (followedOrgs.isEmpty && followedRecruiters.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  children: [
                    const Icon(LucideIcons.users, size: 34, color: NaukriColors.primaryBlue),
                    const SizedBox(height: 8),
                    const Text('Follow Companies & Recruiters for Instant Posts & Jobs', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 6),
                    const Text('Posts, walk-in announcements, interview tips, and newly opened roles from companies & HR leads you follow appear here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton(onPressed: () => context.go('/seeker/companies'), child: const Text('Explore Companies')),
                        OutlinedButton(onPressed: () => context.go('/seeker/inbox'), child: const Text('Discover Recruiters')),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ...followedOrgs.map((o) => ActionChip(
                      avatar: const Icon(LucideIcons.building2, size: 14, color: NaukriColors.primaryBlue),
                      label: Text(o.name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      onPressed: () => context.go('/seeker/companies?orgId=${o.id}'),
                    )),
                ...followedRecruiters.map((r) => ActionChip(
                      avatar: const Icon(LucideIcons.userCheck, size: 14, color: NaukriColors.emerald),
                      label: Text('${r.displayName} (${r.orgName})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      onPressed: () => showRecruiterVCardSheet(context, ref, r.userId),
                    )),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (followingPosts.isNotEmpty) ...[
            const Text('Posts from Companies & Recruiters You Follow', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...followingPosts.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FeedPostCard(
                    post: p,
                    onLikeToggle: () async {
                      await ref.read(seekerRepositoryProvider).toggleLikePost(p.id, p.isLiked);
                      ref.invalidate(seekerFollowingFeedProvider);
                    },
                    onCommentTap: () => showPostCommentsSheet(context, ref, p),
                    onFollowAuthorToggle: () async {
                      await ref.read(seekerRepositoryProvider).toggleFollowRecruiter(p.authorId, p.isFollowingAuthor);
                      ref.invalidate(seekerFollowingFeedProvider);
                    },
                    onFollowOrgToggle: () async {
                      await ref.read(seekerRepositoryProvider).toggleFollowOrg(p.organizationId, p.isFollowingOrg);
                      ref.invalidate(seekerFollowingFeedProvider);
                    },
                    onOpenAuthor: () => showRecruiterVCardSheet(context, ref, p.authorId),
                    onOpenOrg: () => context.go('/seeker/companies?orgId=${p.organizationId}'),
                    onOpenJob: p.jobId == null ? null : () => context.go('/seeker/jobs/${p.jobId}'),
                  ),
                )),
            const SizedBox(height: 12),
          ],
          if (followingJobs.isNotEmpty) ...[
            const Text('Jobs from Followed Companies & Recruiters', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
          ],
        ],

        if ((jobsAsync.isLoading && allJobs.isEmpty) || (_feedTab == 'saved' && savedAsync.isLoading && savedJobs.isEmpty))
          const NaukriJobListSkeleton(count: 4)
        else if (filtered.isEmpty)
          Card(
            child: NaukriEmptyState(
              icon: LucideIcons.search,
              title: 'No Jobs Matched This Tab Yet',
              subtitle: 'Explore all verified active jobs across Engineering, Product, Design & Campus roles.',
              action: OutlinedButton(
                onPressed: () => context.go('/seeker/search'),
                child: const Text('Explore All Jobs'),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (_, i) {
              final j = filtered[i];
              return NaukriJobCard(
                job: j,
                onTap: () => context.push('/seeker/jobs/${j.id}', extra: j),
                onSaveToggle: () async {
                  try {
                    final next = await ref.read(seekerRepositoryProvider).toggleSaveJob(j.id, j.isSaved);
                    ref.invalidate(seekerDashboardJobsProvider);
                    ref.invalidate(seekerSavedJobsProvider);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(next ? 'Saved "${j.title}" to Saved Jobs.' : 'Removed "${j.title}" from Saved Jobs.'),
                          action: next
                              ? SnackBarAction(
                                  label: 'View Saved',
                                  onPressed: () => context.go('/seeker/applications?tab=1'),
                                )
                              : null,
                        ),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                  }
                },
                onQuickApply: () => context.push('/seeker/jobs/${j.id}', extra: j),
              );
            },
          ),

        // Top Companies Hiring Now
        if (companies.isNotEmpty) ...[
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: Text('Top Verified Employers', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
              ),
              TextButton(onPressed: () => context.go('/seeker/companies'), child: const Text('See All →')),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 520;
              final tileW = twoCol ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: companies.take(4).map((c) {
                  return SizedBox(
                    width: tileW,
                    child: NaukriHoverSurface(
                      onTap: () => context.go('/seeker/companies?orgId=${c.id}'),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: NaukriColors.primaryBlueTint,
                            child: Text(
                              c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                                    ),
                                    if (c.isVerified) ...[
                                      const SizedBox(width: 5),
                                      const Icon(LucideIcons.circleCheck, size: 14, color: NaukriColors.emerald),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${c.industryName} · ${c.hqCity}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildRightInsightsRail(BuildContext context, AuthSessionState auth, dynamic bundle, List<NviteItem> nvites) {
    final pendingNvites = nvites.where((n) => n.status == 'sent' || n.status == 'opened').toList();

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(LucideIcons.mailCheck, size: 18, color: NaukriColors.primaryBlue),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('NVites & Recruiter Pings', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                    ),
                    if (pendingNvites.isNotEmpty)
                      Badge(label: Text('${pendingNvites.length}'), backgroundColor: NaukriColors.coralAccent),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  pendingNvites.isEmpty
                      ? 'Direct recruiter job invitations appear here when your profile matches Resdex searches.'
                      : 'You have ${pendingNvites.length} direct job invites waiting!',
                  style: const TextStyle(fontSize: 12, color: NaukriColors.slateText),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => context.go('/seeker/inbox'),
                    child: const Text('Open Inbox & Chat'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.zap, size: 18, color: NaukriColors.primaryBlue),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('FastForward Spotlight', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Boost your profile rank 3x in Resdex searches and unlock Priority Applicant badges.',
                  style: TextStyle(fontSize: 12, color: NaukriColors.slateText),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      if (!auth.isSignedIn) {
                        context.go('/auth');
                        return;
                      }
                      final cur = bundle?.profile.isSpotlightActive == true;
                      await ref.read(seekerRepositoryProvider).updateCandidateProfile({
                        'is_spotlight_active': !cur,
                      });
                      ref.invalidate(seekerProfileBundleProvider);
                    },
                    child: Text(bundle?.profile.isSpotlightActive == true ? 'Spotlight Active ★' : 'Activate Spotlight'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Naukri Next Career Tools', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 8),
                _RailLink(LucideIcons.award, 'Take Skill Badge Assessment', () => context.go('/seeker/assessments')),
                _RailLink(LucideIcons.rss, 'Following Feed & Recruiters', () => context.go('/seeker/inbox')),
                _RailLink(LucideIcons.calculator, 'Offer Vault & Tax Calculator', () => context.go('/seeker/offer-vault')),
                _RailLink(LucideIcons.graduationCap, 'Pathfinder & Campus Hub', () => context.go('/seeker/campus')),
                _RailLink(LucideIcons.building2, 'Company Reviews & Salaries', () => context.go('/seeker/companies')),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FeedTabChip extends StatelessWidget {
  const _FeedTabChip(this.label, this.selected, this.onTap);
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fast = NaukriMotion.durationOf(context, NaukriMotion.fast);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: NaukriPressableScale(
        onTap: onTap,
        child: AnimatedContainer(
          duration: fast,
          curve: NaukriMotion.curve,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? NaukriColors.primaryBlueTint : NaukriColors.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? NaukriColors.primaryBlue.withValues(alpha: 0.65) : NaukriColors.hairline,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(LucideIcons.check, size: 14, color: NaukriColors.primaryBlue),
                const SizedBox(width: 5),
              ],
              AnimatedDefaultTextStyle(
                duration: fast,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? NaukriColors.primaryBlue : NaukriColors.slateText,
                ),
                child: Text(label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickDiscoverChip extends StatelessWidget {
  const _QuickDiscoverChip(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 15, color: NaukriColors.primaryBlue),
        label: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        onPressed: onTap,
      ),
    );
  }
}

class _RailLink extends StatelessWidget {
  const _RailLink(this.icon, this.title, this.onTap);
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NaukriPressableScale(
      onTap: onTap,
      pressedScale: 0.985,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        child: Row(
          children: [
            Icon(icon, size: 16, color: NaukriColors.primaryBlue),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: NaukriColors.slateText))),
            const Icon(LucideIcons.chevronRight, size: 15, color: NaukriColors.mutedText),
          ],
        ),
      ),
    );
  }
}
