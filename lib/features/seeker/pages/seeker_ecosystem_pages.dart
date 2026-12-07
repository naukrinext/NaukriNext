import 'dart:async';
import 'dart:math' as math;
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
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../../../shared/widgets/social_feed_widgets.dart';
import '../providers/seeker_providers.dart';

// =========================================================================
// 1. AMBITIONBOX-STYLE COMPANIES, REVIEWS, SALARIES, INTERVIEWS & REFERRALS
// =========================================================================
class CompaniesDirectoryPage extends ConsumerStatefulWidget {
  const CompaniesDirectoryPage({super.key, this.initialOrgId});
  final int? initialOrgId;

  @override
  ConsumerState<CompaniesDirectoryPage> createState() => _CompaniesDirectoryPageState();
}

class _CompaniesDirectoryPageState extends ConsumerState<CompaniesDirectoryPage> {
  OrganizationSummary? _selected;
  String _search = '';

  @override
  void didUpdateWidget(covariant CompaniesDirectoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialOrgId != null && widget.initialOrgId != oldWidget.initialOrgId) {
      final list = ref.read(seekerCompaniesProvider).value ?? const <OrganizationSummary>[];
      final match = list.where((e) => e.id == widget.initialOrgId).firstOrNull;
      if (match != null) {
        setState(() => _selected = match);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final companiesAsync = ref.watch(seekerCompaniesProvider);
    final tier = Breakpoints.of(context);

    return companiesAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) {
        final filtered = list.where((c) => _search.isEmpty || c.name.toLowerCase().contains(_search.toLowerCase()) || c.industryName.toLowerCase().contains(_search.toLowerCase())).toList();
        if (_selected == null && widget.initialOrgId != null) {
          _selected = list.where((e) => e.id == widget.initialOrgId).firstOrNull;
        }
        _selected ??= filtered.isNotEmpty ? filtered.first : null;

        final listView = Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(hintText: 'Search companies or industries...', prefixIcon: Icon(LucideIcons.search, size: 17)),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _showMyReferralsSheet(context, ref),
                    icon: const Icon(LucideIcons.handshake, size: 15),
                    label: const Text('My Referral Exchange Requests'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final c = filtered[i];
                  return Card(
                    color: _selected?.id == c.id ? NaukriColors.primaryBlueTint.withValues(alpha: 0.5) : NaukriColors.card,
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: NaukriColors.primaryBlueTint,
                        child: Text(c.name.isNotEmpty ? c.name[0].toUpperCase() : 'C', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                      ),
                      title: Row(
                        children: [
                          Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                          if (c.isVerified) const Icon(LucideIcons.badgeCheck, size: 15, color: NaukriColors.primaryBlue),
                        ],
                      ),
                      subtitle: Text('${c.industryName} · ${c.avgRating.toStringAsFixed(1)} ★ (${c.reviewsCount} reviews)', style: const TextStyle(fontSize: 12)),
                      onTap: () {
                        if (tier == ScreenTier.mobile) {
                          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(appBar: AppBar(title: Text(c.name)), body: _CompanyInspector(org: c))));
                        } else {
                          setState(() => _selected = c);
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        );

        if (tier == ScreenTier.mobile) return listView;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 340, child: listView),
            const VerticalDivider(width: 1),
            Expanded(
              child: _selected == null
                  ? const NaukriEmptyState(
                      icon: LucideIcons.building2,
                      title: 'Select a Company',
                      subtitle: 'Choose an employer on the left to inspect ratings, reviews, salary bands, and open mandates.',
                    )
                  : _CompanyInspector(org: _selected!),
            ),
          ],
        );
      },
    );
  }
}

class _CompanyInspector extends ConsumerWidget {
  const _CompanyInspector({required this.org});
  final OrganizationSummary org;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = org;
    final detailsAsync = ref.watch(seekerCompanyDetailsProvider(o.id));
    final data = detailsAsync.value;
    final isFollowingCo = data?['is_following'] == true;
    final followersCnt = (data?['followers_count'] as num?)?.toInt() ?? o.followersCount;
    final reviews = List<Map<String, dynamic>>.from(data?['reviews'] as List? ?? const []);
    final salaries = List<Map<String, dynamic>>.from(data?['salaries'] as List? ?? const []);
    final interviews = List<Map<String, dynamic>>.from(data?['interviews'] as List? ?? const []);
    final jobs = List<JobPosting>.from(data?['jobs'] as List? ?? const []);
    final posts = List<FeedPostItem>.from(data?['posts'] as List? ?? const []);
    final referrers = List<Map<String, dynamic>>.from(data?['referrers'] as List? ?? const []);

    return DefaultTabController(
      length: 6,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Container(
              color: NaukriColors.card,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: NaukriColors.primaryBlueTint,
                        child: Text(o.name.isNotEmpty ? o.name[0].toUpperCase() : 'C', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(child: Text(o.name, style: Theme.of(context).textTheme.headlineSmall)),
                                const SizedBox(width: 6),
                                if (o.isVerified) const Icon(LucideIcons.badgeCheck, size: 18, color: NaukriColors.primaryBlue),
                              ],
                            ),
                            Text('${o.industryName} · ${o.hqCity} · ${o.headcountRange} employees · ${o.avgRating.toStringAsFixed(1)} ★', style: const TextStyle(color: NaukriColors.mutedText)),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          if (!ref.read(authControllerProvider).isSignedIn) {
                            context.go('/auth');
                            return;
                          }
                          await ref.read(seekerRepositoryProvider).toggleFollowOrg(o.id, isFollowingCo);
                          ref.invalidate(seekerCompanyDetailsProvider(o.id));
                          ref.invalidate(seekerFollowingFeedProvider);
                          ref.invalidate(seekerProfileBundleProvider);
                        },
                        icon: Icon(isFollowingCo ? LucideIcons.circleCheck : LucideIcons.plus, size: 15),
                        label: Text('${isFollowingCo ? "Following" : "Follow"} ($followersCnt)'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(o.about, style: const TextStyle(fontSize: 13)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: o.perks.map((p) => Chip(label: Text(p, style: const TextStyle(fontSize: 11)), backgroundColor: NaukriColors.emeraldTint)).toList()),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Material(
              color: NaukriColors.card,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: NaukriColors.primaryBlue,
                tabs: [
                  Tab(text: 'Open Jobs (${jobs.length})'),
                  Tab(text: 'Updates (${posts.length})'),
                  const Tab(text: 'Reviews'),
                  const Tab(text: 'Salaries'),
                  const Tab(text: 'Interviews'),
                  const Tab(text: 'Referrals'),
                ],
              ),
            ),
          ),
        ],
        body: (detailsAsync.isLoading && data == null)
            ? const NaukriListSkeleton()
            : TabBarView(
                    children: [
                      // Open Jobs
                      ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: jobs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => NaukriJobCard(
                          job: jobs[i],
                          onTap: () => context.go('/seeker/jobs/${jobs[i].id}', extra: jobs[i]),
                        ),
                      ),

                      // Posts & Hiring Updates
                      posts.isEmpty
                          ? const NaukriEmptyState(
                              icon: LucideIcons.rss,
                              title: 'No Hiring Updates Yet',
                              subtitle: 'Follow this employer to receive alerts whenever their recruiting team posts new hiring drives.',
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: posts.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final p = posts[i];
                                return FeedPostCard(
                                  post: p,
                                  showFollowButtons: false,
                                  onLikeToggle: () async {
                                    if (!ref.read(authControllerProvider).isSignedIn) {
                                      context.go('/auth');
                                      return;
                                    }
                                    await ref.read(seekerRepositoryProvider).toggleLikePost(p.id, p.isLiked);
                                    ref.invalidate(seekerCompanyDetailsProvider(o.id));
                                    ref.invalidate(seekerFollowingFeedProvider);
                                  },
                                  onCommentTap: () => showPostCommentsSheet(context, ref, p, onUpdated: () => ref.invalidate(seekerCompanyDetailsProvider(o.id))),
                                  onOpenAuthor: () => showRecruiterVCardSheet(context, ref, p.authorId),
                                  onOpenJob: p.jobId == null ? null : () => context.go('/seeker/jobs/${p.jobId}'),
                                );
                              },
                            ),

                          // AmbitionBox Reviews
                          ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton.icon(
                                  onPressed: () => _openAddReviewDialog(context, ref, o.id),
                                  icon: const Icon(LucideIcons.plus, size: 15),
                                  label: const Text('Write Anonymous Review'),
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...reviews.map((r) => Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text('${r['overall_rating']} ★', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.amber)),
                                              const SizedBox(width: 8),
                                              Text('${r['role_title']} (${r['employment_status']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text('Likes: ${r['pros']}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.emerald)),
                                          const SizedBox(height: 4),
                                          Text('Dislikes: ${r['cons']}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                                          if (r['official_reply'] != null) ...[
                                            const SizedBox(height: 8),
                                            Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(color: NaukriColors.primaryBlueTint, borderRadius: BorderRadius.circular(10)),
                                              child: Text('Official Reply: ${r['official_reply']}', style: const TextStyle(fontSize: 12)),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  )),
                            ],
                          ),

                          // Salary Explorer
                          ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton.icon(
                                  onPressed: () => _openAddSalaryDialog(context, ref, o.id),
                                  icon: const Icon(LucideIcons.plus, size: 15),
                                  label: const Text('Contribute Salary'),
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...salaries.map((s) => Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      title: Text('${s['role_title']} (${s['city']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text('${s['experience_years']} Yrs Experience'),
                                      trailing: Text(
                                        NaukriFormatters.formatSingleCtcInr((s['total_ctc'] as num?) ?? 0),
                                        style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue, fontSize: 15),
                                      ),
                                    ),
                                  )),
                            ],
                          ),

                          // Interview Experiences
                          ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton.icon(
                                  onPressed: () => _openAddInterviewExpDialog(context, ref, o.id),
                                  icon: const Icon(LucideIcons.plus, size: 15),
                                  label: const Text('Share Interview Experience'),
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...interviews.map((iv) => Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(child: Text('${iv['role_title']} · ${iv['rounds_count']} Rounds', style: const TextStyle(fontWeight: FontWeight.w700))),
                                              Chip(label: Text('${iv['difficulty'].toString().toUpperCase()} · ${iv['outcome'].toString().toUpperCase()}', style: const TextStyle(fontSize: 10.5))),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(iv['process_summary']?.toString() ?? '', style: const TextStyle(fontSize: 12.5)),
                                          const SizedBox(height: 6),
                                          ...List<String>.from(iv['questions_asked'] ?? const []).map((q) => Text('• $q', style: const TextStyle(fontSize: 12, color: NaukriColors.primaryBlue))),
                                        ],
                                      ),
                                    ),
                                  )),
                            ],
                          ),

                          // Employee Referral Exchange
                          ListView(
                            padding: const EdgeInsets.all(14),
                            children: [
                              Card(
                                color: NaukriColors.primaryBlueTint.withValues(alpha: 0.45),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(LucideIcons.handshake, size: 18, color: NaukriColors.primaryBlue),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Work at ${o.name}? Opt in to refer verified talent or track your referral pitches.',
                                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          OutlinedButton(
                                            onPressed: () => _showMyReferralsSheet(context, ref),
                                            child: const Text('My Referrals'),
                                          ),
                                          FilledButton(
                                            onPressed: () => _openBecomeReferrerDialog(context, ref, o),
                                            child: const Text('Become a Referrer'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              const Text('Verified Employees Willing to Refer', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                              const SizedBox(height: 8),
                              if (referrers.isEmpty)
                                const NaukriEmptyState(
                                  icon: LucideIcons.users,
                                  title: 'No Active Referrers Listed Yet',
                                  subtitle: 'Verified company employees can tap Become a Referrer above to receive referral pitches.',
                                )
                              else
                                ...referrers.map((rp) {
                                  final prof = rp['profiles'] as Map?;
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    child: ListTile(
                                      title: Text(prof?['full_name']?.toString() ?? 'Employee', style: const TextStyle(fontWeight: FontWeight.w700)),
                                      subtitle: Text(rp['designation']?.toString() ?? ''),
                                      trailing: FilledButton(
                                        onPressed: () async {
                                          if (!ref.read(authControllerProvider).isSignedIn) {
                                            context.go('/auth');
                                            return;
                                          }
                                          final refUid = rp['user_id']?.toString() ?? '';
                                          if (refUid.isEmpty) {
                                            showAppSnackBar('Referrer details unavailable.', isError: true);
                                            return;
                                          }
                                          try {
                                            await ref.read(seekerRepositoryProvider).requestReferral(
                                                  orgId: o.id,
                                                  referrerUserId: refUid,
                                                  pitch: 'Hi! Would love a referral for open roles matching my profile.',
                                                );
                                            ref.invalidate(seekerMyReferralRequestsProvider);
                                            showAppSnackBar('Referral pitch sent!');
                                          } catch (e) {
                                            showAppSnackBar('Could not send referral request: $e', isError: true);
                                          }
                                        },
                                        child: const Text('Request Referral'),
                                      ),
                                    ),
                                  );
                                }),
                            ],
                          ),
                        ],
                      ),
      ),
    );
  }

  Future<void> _openAddReviewDialog(BuildContext context, WidgetRef ref, int orgId) async {
    final roleCtrl = TextEditingController(text: 'Software Engineer');
    final prosCtrl = TextEditingController();
    final consCtrl = TextEditingController();
    double rating = 4;
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Add Company Review',
          primaryLabel: 'Publish',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [roleCtrl, prosCtrl, consCtrl],
          onSave: () async {
            if (prosCtrl.text.trim().isEmpty || consCtrl.text.trim().isEmpty) {
              showAppSnackBar('Please share both Pros and Cons.', isError: true, fallbackContext: ctx);
              return;
            }
            setS(() => saving = true);
            try {
              await ref.read(seekerRepositoryProvider).submitCompanyReview({
                'organization_id': orgId,
                'role_title': roleCtrl.text.trim(),
                'overall_rating': rating,
                'pros': prosCtrl.text.trim(),
                'cons': consCtrl.text.trim(),
              });
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              ref.invalidate(seekerCompanyDetailsProvider(orgId));
              ref.invalidate(seekerCompaniesProvider);
              showAppSnackBar('Company review submitted!');
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              showAppSnackBar('Failed to publish review: $e', isError: true);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Your Role')),
              const SizedBox(height: 8),
              Text('Rating: ${rating.toStringAsFixed(1)} ★'),
              Slider(value: rating, min: 1, max: 5, divisions: 8, onChanged: (v) => setS(() => rating = v)),
              TextField(controller: prosCtrl, decoration: const InputDecoration(labelText: 'What you liked (Pros) *')),
              const SizedBox(height: 8),
              TextField(controller: consCtrl, decoration: const InputDecoration(labelText: 'Areas to improve (Cons) *')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddSalaryDialog(BuildContext context, WidgetRef ref, int orgId) async {
    final roleCtrl = TextEditingController();
    final ctcCtrl = TextEditingController();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Share Anonymous Salary',
          primaryLabel: 'Submit',
          saving: saving,
          maxWidth: 440,
          managedDisposables: [roleCtrl, ctcCtrl],
          onSave: () async {
            final amt = num.tryParse(ctcCtrl.text.trim()) ?? 0;
            if (roleCtrl.text.trim().isEmpty || amt <= 0) {
              showAppSnackBar('Enter a valid role title and CTC.', isError: true, fallbackContext: ctx);
              return;
            }
            setS(() => saving = true);
            try {
              await ref.read(seekerRepositoryProvider).submitCompanySalary({
                'organization_id': orgId,
                'role_title': roleCtrl.text.trim(),
                'fixed_ctc': amt,
                'total_ctc': amt,
              });
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              ref.invalidate(seekerCompanyDetailsProvider(orgId));
              showAppSnackBar('Anonymous salary submitted!');
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              showAppSnackBar('Failed to submit salary: $e', isError: true);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Role Title *')),
              const SizedBox(height: 8),
              TextField(controller: ctcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Annual Total CTC (INR) *')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAddInterviewExpDialog(BuildContext context, WidgetRef ref, int orgId) async {
    final roleCtrl = TextEditingController();
    final sumCtrl = TextEditingController();
    final qCtrl = TextEditingController();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Share Interview Questions',
          primaryLabel: 'Submit',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [roleCtrl, sumCtrl, qCtrl],
          onSave: () async {
            if (roleCtrl.text.trim().isEmpty || sumCtrl.text.trim().isEmpty) {
              showAppSnackBar('Role and process summary are required.', isError: true, fallbackContext: ctx);
              return;
            }
            setS(() => saving = true);
            try {
              await ref.read(seekerRepositoryProvider).submitInterviewExperience({
                'organization_id': orgId,
                'role_title': roleCtrl.text.trim(),
                'process_summary': sumCtrl.text.trim(),
                'questions_asked': qCtrl.text.trim().isEmpty ? const <String>[] : [qCtrl.text.trim()],
              });
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              ref.invalidate(seekerCompanyDetailsProvider(orgId));
              showAppSnackBar('Interview experience shared!');
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              showAppSnackBar('Failed to share interview experience: $e', isError: true);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Role Interviewed For *')),
              const SizedBox(height: 8),
              TextField(controller: sumCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Process & Rounds Summary *')),
              const SizedBox(height: 8),
              TextField(controller: qCtrl, decoration: const InputDecoration(labelText: 'Key Question Asked')),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// 2. VERIFIED SKILL ASSESSMENTS & PROCTORED BADGES
// =========================================================================
class SkillAssessmentsPage extends ConsumerWidget {
  const SkillAssessmentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listAsync = ref.watch(seekerAssessmentsProvider);

    return listAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) {
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Verified Skill Assessments & Ranking Badges', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            const Text('Pass timed assessments (70%+) to earn Verified Skill Badges visible to recruiters in Resdex & ATS.'),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (_, constraints) {
                final cardW = Breakpoints.isMobile(context) ? constraints.maxWidth : 340.0;
                return Wrap(
                  spacing: 14,
                  runSpacing: 14,
                  children: list.map((a) {
                    return SizedBox(
                      width: cardW,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.award, size: 22, color: NaukriColors.primaryBlue),
                                  const SizedBox(width: 8),
                                  Flexible(child: Text(a.skillName, style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue))),
                                ],
                              ),
                              Chip(label: Text(a.difficulty.toUpperCase(), style: const TextStyle(fontSize: 10.5))),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(a.description, style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                          const SizedBox(height: 12),
                          Text('${a.questions.length} Questions · ${a.durationMinutes} Mins · Pass ${a.passScorePct}%', style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () {
                                if (!ref.read(authControllerProvider).isSignedIn) {
                                  context.go('/auth');
                                  return;
                                }
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(builder: (_) => _QuizRunnerScreen(assessment: a)),
                                );
                              },
                              child: const Text('Start Proctored Assessment'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                  }).toList(),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _QuizRunnerScreen extends ConsumerStatefulWidget {
  const _QuizRunnerScreen({required this.assessment});
  final SkillAssessmentItem assessment;

  @override
  ConsumerState<_QuizRunnerScreen> createState() => _QuizRunnerScreenState();
}

class _QuizRunnerScreenState extends ConsumerState<_QuizRunnerScreen> with WidgetsBindingObserver {
  late List<int?> _answers;
  int _tabSwitches = 0;
  late int _secondsRemaining;
  Timer? _timer;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _answers = List<int?>.filled(widget.assessment.questions.length, null);
    _secondsRemaining = widget.assessment.durationMinutes * 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secondsRemaining <= 1) {
        t.cancel();
        _submit();
      } else if (mounted) {
        setState(() => _secondsRemaining--);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _tabSwitches++;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    _timer?.cancel();

    int correct = 0;
    for (int i = 0; i < widget.assessment.questions.length; i++) {
      if (_answers[i] == widget.assessment.questions[i]['answer_index']) {
        correct++;
      }
    }
    final pct = widget.assessment.questions.isEmpty ? 0 : (correct / widget.assessment.questions.length) * 100;
    final passed = pct >= widget.assessment.passScorePct;
    final percentile = (pct * 0.95).clamp(10, 99);

    try {
      await ref.read(seekerRepositoryProvider).submitAssessmentAttempt(
            assessmentId: widget.assessment.id,
            scorePct: pct,
            percentile: percentile,
            passed: passed,
            tabSwitches: _tabSwitches,
            answers: _answers,
          );
      ref.invalidate(seekerProfileBundleProvider);
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(passed ? 'Badge Unlocked!' : 'Assessment Complete'),
            content: Text(
              'Score: ${pct.toStringAsFixed(0)}%\n'
              'Percentile: Top ${(100 - percentile).round()}%\n'
              'Proctoring Tab Switches: $_tabSwitches\n\n'
              '${passed ? "Verified ${widget.assessment.skillName} Badge added to your Naukri Profile!" : "Score 70%+ to earn the verified badge."}',
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mins = _secondsRemaining ~/ 60;
    final secs = _secondsRemaining % 60;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.assessment.title),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Chip(
              avatar: const Icon(LucideIcons.clock, size: 14),
              label: Text('${mins.toString().padLeft(2, "0")}:${secs.toString().padLeft(2, "0")}'),
            ),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: widget.assessment.questions.length + 1,
        itemBuilder: (_, i) {
          if (i == widget.assessment.questions.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Submitting...' : 'Submit Assessment'),
              ),
            );
          }
          final q = widget.assessment.questions[i];
          final opts = List<String>.from(q['options'] as List? ?? const []);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Q${i + 1}. ${q['q']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const SizedBox(height: 8),
                  RadioGroup<int>(
                    groupValue: _answers[i],
                    onChanged: (v) => setState(() => _answers[i] = v),
                    child: Column(
                      children: List.generate(opts.length, (oi) {
                        return RadioListTile<int>(
                          value: oi,
                          title: Text(opts[oi], style: const TextStyle(fontSize: 13)),
                          dense: true,
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// =========================================================================
// 3. OFFER VAULT & IN-HAND CTC TAX CALCULATOR
// =========================================================================
class OfferVaultPage extends ConsumerStatefulWidget {
  const OfferVaultPage({super.key});

  @override
  ConsumerState<OfferVaultPage> createState() => _OfferVaultPageState();
}

class _OfferVaultPageState extends ConsumerState<OfferVaultPage> {
  final _fixedCtrl = TextEditingController(text: '2200000');
  final _varCtrl = TextEditingController(text: '300000');
  String _regime = 'new';
  String _benchmarkRoleQuery = '';
  String _benchmarkCityQuery = '';

  @override
  void dispose() {
    _fixedCtrl.dispose();
    _varCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fixed = num.tryParse(_fixedCtrl.text.trim()) ?? 0;
    final variable = num.tryParse(_varCtrl.text.trim()) ?? 0;
    final calc = NaukriFormatters.estimateMonthlyInHand(fixedCtc: fixed, variableCtc: variable, taxRegime: _regime);
    final offersAsync = ref.watch(seekerOffersProvider);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Offer Vault & Monthly In-Hand CTC Calculator', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Live Salary Breakdown Simulator', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (_, constraints) {
                    final isNarrow = constraints.maxWidth < 700;
                    final fixedField = TextField(
                      controller: _fixedCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Annual Fixed CTC (INR)'),
                    );
                    final varField = TextField(
                      controller: _varCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(labelText: 'Annual Variable Bonus (INR)'),
                    );
                    final taxToggle = ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 216),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'new', label: Text('New Tax', softWrap: false, maxLines: 1)),
                          ButtonSegment(value: 'old', label: Text('Old Tax', softWrap: false, maxLines: 1)),
                        ],
                        selected: {_regime},
                        onSelectionChanged: (s) => setState(() => _regime = s.first),
                      ),
                    );
                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          fixedField,
                          const SizedBox(height: 10),
                          varField,
                          const SizedBox(height: 10),
                          taxToggle,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: fixedField),
                        const SizedBox(width: 12),
                        Expanded(child: varField),
                        const SizedBox(width: 12),
                        taxToggle,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    _KpiChip('Monthly In-Hand', '₹ ${calc['monthly_in_hand']}', NaukriColors.emerald),
                    _KpiChip('Monthly Gross', '₹ ${calc['monthly_gross']}', NaukriColors.primaryBlue),
                    _KpiChip('Annual Tax + Cess', '₹ ${calc['annual_tax']}', NaukriColors.coralAccent),
                    _KpiChip('Annual PF', '₹ ${calc['annual_pf']}', NaukriColors.slateText),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        _buildMarketSalaryBenchmarksSection(context, ref),
        const SizedBox(height: 18),
        Row(
          children: [
            const Text('Saved Offer Comparison Vault', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const Spacer(),
            FilledButton.icon(
              onPressed: () {
                if (!ref.read(authControllerProvider).isSignedIn) {
                  context.go('/auth');
                  return;
                }
                _openAddOfferDialog();
              },
              icon: const Icon(LucideIcons.plus, size: 15),
              label: const Text('Add Offer'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        offersAsync.when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.zero),
          error: (e, _) => Text('$e'),
          data: (offers) {
            if (offers.isEmpty) {
              return const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('Add competing job offers to compare Fixed, Variable, ESOPs & Monthly In-Hand side-by-side.')));
            }
            return Column(
              children: offers.map((o) {
                final est = NaukriFormatters.estimateMonthlyInHand(fixedCtc: o.fixedCtc, variableCtc: o.variableCtc, taxRegime: o.taxRegime);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text('${o.roleTitle} at ${o.companyName}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      'Total CTC: ${NaukriFormatters.formatSingleCtcInr(o.fixedCtc + o.variableCtc + o.joiningBonus)} · '
                      'Est. In-Hand: ₹ ${est['monthly_in_hand']}/mo · ESOPs: ${NaukriFormatters.formatSingleCtcInr(o.esopValue)}',
                    ),
                    trailing: IconButton(
                      onPressed: () async {
                        final ok = await showNaukriConfirmDialog(
                          context,
                          title: 'Delete Offer from Vault?',
                          message: 'Remove the offer from ${o.companyName} (${o.roleTitle}) from your Offer Comparison Vault?',
                          confirmLabel: 'Delete Offer',
                          destructive: true,
                          icon: LucideIcons.trash2,
                        );
                        if (!ok) return;
                        await ref.read(seekerRepositoryProvider).deleteOfferVaultItem(o.id);
                        ref.invalidate(seekerOffersProvider);
                      },
                      icon: const Icon(LucideIcons.trash2, size: 16, color: NaukriColors.rose),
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

  Future<void> _openAddOfferDialog() async {
    final compCtrl = TextEditingController();
    final roleCtrl = TextEditingController();
    final locCtrl = TextEditingController(text: 'Bengaluru');
    final fixCtrl = TextEditingController(text: '2400000');
    final varCtrl = TextEditingController(text: '250000');
    final bonusCtrl = TextEditingController(text: '100000');
    final esopCtrl = TextEditingController(text: '400000');
    DateTime? joiningDate = DateTime.now().add(const Duration(days: 30));
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Add Offer to Vault',
          primaryLabel: 'Save Offer',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [compCtrl, roleCtrl, locCtrl, fixCtrl, varCtrl, bonusCtrl, esopCtrl],
          onSave: () async {
            if (compCtrl.text.trim().isEmpty || roleCtrl.text.trim().isEmpty) return;
            setS(() => saving = true);
            try {
              await ref.read(seekerRepositoryProvider).addOfferVaultItem({
                'company_name': compCtrl.text.trim(),
                'role_title': roleCtrl.text.trim(),
                'location': locCtrl.text.trim(),
                'fixed_ctc': num.tryParse(fixCtrl.text) ?? 0,
                'variable_ctc': num.tryParse(varCtrl.text) ?? 0,
                'joining_bonus': num.tryParse(bonusCtrl.text) ?? 0,
                'esop_value': num.tryParse(esopCtrl.text) ?? 0,
                'joining_date': joiningDate?.toIso8601String().split('T').first,
              });
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              ref.invalidate(seekerOffersProvider);
              showAppSnackBar('Offer saved to Vault!');
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              showAppSnackBar('Error saving offer: $e', isError: true);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: compCtrl, decoration: const InputDecoration(labelText: 'Company Name *')),
              const SizedBox(height: 10),
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Offered Role *')),
              const SizedBox(height: 10),
              TextField(controller: locCtrl, decoration: const InputDecoration(labelText: 'Work Location')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: fixCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Fixed CTC (INR)'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: varCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Variable CTC (INR)'))),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(controller: bonusCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Joining Bonus (INR)'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: esopCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ESOP Value (INR)'))),
                ],
              ),
              const SizedBox(height: 10),
              NaukriDatePickerField(
                label: 'Target Joining Date',
                value: joiningDate,
                onChanged: (d) => setS(() => joiningDate = d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarketSalaryBenchmarksSection(BuildContext context, WidgetRef ref) {
    final salariesAsync = ref.watch(seekerSalaryBenchmarksProvider);
    final companies = ref.watch(seekerCompaniesProvider).value ?? const <OrganizationSummary>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(LucideIcons.barChart3, size: 19, color: NaukriColors.primaryBlue),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Market Salary Insights & Role Benchmarks', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                ),
                if (companies.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => _openBenchmarkSalarySubmit(context, ref, companies),
                    icon: const Icon(LucideIcons.plus, size: 14),
                    label: const Text('Submit Salary'),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (_, c) {
                final narrow = c.maxWidth < 520;
                final roleInput = TextField(
                  onChanged: (v) => setState(() => _benchmarkRoleQuery = v),
                  decoration: const InputDecoration(labelText: 'Filter by Role (e.g. Flutter, Backend, PM)', prefixIcon: Icon(LucideIcons.search, size: 16), isDense: true),
                );
                final cityInput = TextField(
                  onChanged: (v) => setState(() => _benchmarkCityQuery = v),
                  decoration: const InputDecoration(labelText: 'City (e.g. Bengaluru)', prefixIcon: Icon(LucideIcons.mapPin, size: 16), isDense: true),
                );
                if (narrow) {
                  return Column(children: [roleInput, const SizedBox(height: 8), cityInput]);
                }
                return Row(children: [Expanded(child: roleInput), const SizedBox(width: 10), Expanded(child: cityInput)]);
              },
            ),
            const SizedBox(height: 12),
            salariesAsync.when(
              loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
              error: (e, _) => Text('Unable to load market salaries: $e', style: const TextStyle(color: NaukriColors.rose)),
              data: (rows) {
                final filtered = rows.where((r) {
                  final role = (r['role_title']?.toString() ?? '').toLowerCase();
                  final city = (r['city']?.toString() ?? '').toLowerCase();
                  final orgName = ((r['organizations'] as Map?)?['name']?.toString() ?? '').toLowerCase();
                  final matchRole = _benchmarkRoleQuery.trim().isEmpty ||
                      role.contains(_benchmarkRoleQuery.trim().toLowerCase()) ||
                      orgName.contains(_benchmarkRoleQuery.trim().toLowerCase());
                  final matchCity = _benchmarkCityQuery.trim().isEmpty ||
                      city.contains(_benchmarkCityQuery.trim().toLowerCase());
                  return matchRole && matchCity;
                }).toList();
                if (filtered.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No matching verified market salaries found for this filter yet.', style: TextStyle(color: NaukriColors.mutedText)),
                  );
                }
                final totals = filtered.map((e) => (e['total_ctc'] as num?) ?? 0).where((v) => v > 0).toList();
                final minCtc = totals.isEmpty ? 0 : totals.reduce(math.min);
                final maxCtc = totals.isEmpty ? 0 : totals.reduce(math.max);
                final avgCtc = totals.isEmpty ? 0 : totals.fold<num>(0, (a, b) => a + b) / totals.length;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        _KpiChip('Market Min', NaukriFormatters.formatSingleCtcInr(minCtc), NaukriColors.slateText),
                        _KpiChip('Market Average', NaukriFormatters.formatSingleCtcInr(avgCtc.round()), NaukriColors.primaryBlue),
                        _KpiChip('Market Max', NaukriFormatters.formatSingleCtcInr(maxCtc), NaukriColors.emerald),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...filtered.take(8).map((s) {
                      final orgName = (s['organizations'] as Map?)?['name']?.toString() ?? 'Verified Employer';
                      final exp = (s['experience_years'] as num?)?.toStringAsFixed(1) ?? '0';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          radius: 16,
                          backgroundColor: NaukriColors.primaryBlueTint,
                          child: Icon(LucideIcons.indianRupee, size: 14, color: NaukriColors.primaryBlue),
                        ),
                        title: Text('${s['role_title']} · $orgName', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text('${s['city']} · $exp Yrs Exp', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                        trailing: Text(
                          NaukriFormatters.formatSingleCtcInr((s['total_ctc'] as num?) ?? 0),
                          style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.emerald, fontSize: 13),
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
    );
  }

  Future<void> _openBenchmarkSalarySubmit(BuildContext context, WidgetRef ref, List<OrganizationSummary> companies) async {
    if (!ref.read(authControllerProvider).isSignedIn) {
      context.go('/auth');
      return;
    }
    int selectedOrgId = companies.first.id;
    final roleCtrl = TextEditingController();
    final cityCtrl = TextEditingController(text: 'Bengaluru');
    final expCtrl = TextEditingController(text: '3');
    final ctcCtrl = TextEditingController(text: '2400000');
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Contribute Anonymous Salary Benchmark',
          primaryLabel: 'Submit',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [roleCtrl, cityCtrl, expCtrl, ctcCtrl],
          onSave: () async {
            final ctc = num.tryParse(ctcCtrl.text.trim()) ?? 0;
            if (roleCtrl.text.trim().isEmpty || ctc <= 0) {
              showAppSnackBar('Role title and positive CTC are required.', isError: true, fallbackContext: ctx);
              return;
            }
            setS(() => saving = true);
            try {
              await ref.read(seekerRepositoryProvider).submitCompanySalary({
                'organization_id': selectedOrgId,
                'role_title': roleCtrl.text.trim(),
                'city': cityCtrl.text.trim().isEmpty ? 'Bengaluru' : cityCtrl.text.trim(),
                'experience_years': num.tryParse(expCtrl.text.trim()) ?? 2.0,
                'fixed_ctc': (ctc * 0.88).round(),
                'variable_ctc': (ctc * 0.12).round(),
                'total_ctc': ctc,
              });
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              ref.invalidate(seekerSalaryBenchmarksProvider);
              ref.invalidate(seekerCompanyDetailsProvider(selectedOrgId));
              showAppSnackBar('Salary benchmark submitted!');
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              showAppSnackBar('Failed to submit benchmark: $e', isError: true);
            }
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<int>(
                label: 'Company',
                value: selectedOrgId,
                options: companies.map((c) => NaukriSelectOption(value: c.id, label: c.name)).toList(),
                onChanged: (v) => setS(() => selectedOrgId = v ?? selectedOrgId),
              ),
              const SizedBox(height: 10),
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Role Title *')),
              const SizedBox(height: 10),
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
              const SizedBox(height: 10),
              TextField(controller: expCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Experience (Years)')),
              const SizedBox(height: 10),
              TextField(controller: ctcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total Annual CTC (INR) *')),
            ],
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// 4. NAUKRI CAMPUS, PATHFINDER CAREER ROADMAP & QR WALK-IN CHECK-IN
// =========================================================================
class CampusPathfinderPage extends ConsumerStatefulWidget {
  const CampusPathfinderPage({super.key});

  @override
  ConsumerState<CampusPathfinderPage> createState() => _CampusPathfinderPageState();
}

class _CampusPathfinderPageState extends ConsumerState<CampusPathfinderPage> {
  String _targetPath = 'Staff Mobile / Flutter Architect';
  final _driveCodeCtrl = TextEditingController(text: 'ACC-K8S-2026');
  Map<String, dynamic>? _checkinResult;
  String _mockTrack = 'Flutter & Mobile Architecture';
  int _mockQuestionIdx = 0;
  final _mockAnswerCtrl = TextEditingController();
  Map<String, dynamic>? _mockFeedback;
  bool _showModelHint = false;

  static const _roadmaps = {
    'Staff Mobile / Flutter Architect': (
      ['Flutter', 'Dart', 'Supabase', 'System Design', 'CI/CD'],
      '₹ 24 - 45 LPA',
      ['Master offline-first state & multi-tier responsive layouts', 'Architect RLS-hardened Postgres & Realtime channels', 'Lead modular monorepo CI/CD pipelines']
    ),
    'Applied AI / GenAI Engineer': (
      ['Python', 'Generative AI', 'PostgreSQL', 'Machine Learning', 'Docker'],
      '₹ 18 - 38 LPA',
      ['Build pgvector RAG pipelines with hybrid FTS reranking', 'Design deterministic eval harnesses & guardrails', 'Deploy containerized inference microservices']
    ),
    'Principal Product Manager': (
      ['Product Management', 'Data Analytics', 'SQL', 'System Design'],
      '₹ 30 - 55 LPA',
      ['Own two-sided marketplace conversion & pricing funnels', 'Run SQL cohort retention & A/B experiments', 'Ship AI-native workflows with crisp PRDs']
    ),
  };

  static const _mockQuestions = <String, List<({String q, List<String> keywords, String hint})>>{
    'Flutter & Mobile Architecture': [
      (
        q: 'How would you prevent unnecessary widget rebuilds and handle responsive desktop/mobile layouts cleanly in Flutter?',
        keywords: ['const', 'riverpod', 'select', 'layoutbuilder', 'sliver', 'isolate', 'cache', 'repaints'],
        hint: 'Discuss targeted state watching (ref.watch(...select)), const leaf widgets, Breakpoints + LayoutBuilder split panes, and list virtualization.'
      ),
      (
        q: 'Walk through designing offline-first sync & auth session recovery across flaky mobile networks.',
        keywords: ['cache', 'token', 'retry', 'optimistic', 'queue', 'hive', 'sharedpreferences', 'stale'],
        hint: 'Cover optimistic hydration from local cache, stale-while-revalidate refresh, idempotent retries, and secure token rotation.'
      ),
      (
        q: 'Tell me about a challenging performance bottleneck you diagnosed and resolved in production.',
        keywords: ['jank', 'frame', 'ms', 'devtools', 'profiler', 'memory', 'reduced', 'percent'],
        hint: 'Use STAR framing with baseline latency/FPS numbers, root cause via DevTools Profiler, fix shipped, and measurable improvement.'
      ),
    ],
    'Applied GenAI & Backend': [
      (
        q: 'Design a hybrid retrieval system in PostgreSQL combining pgvector similarity with full-text search.',
        keywords: ['pgvector', 'tsvector', 'index', 'hnsw', 'rerank', 'chunk', 'latency', 'rls'],
        hint: 'Discuss chunking strategy, HNSW/IVFFlat vector index + GIN FTS index, Reciprocal Rank Fusion (RRF), and tenant RLS filtering.'
      ),
      (
        q: 'How do you enforce multi-tenant data isolation and high throughput on Supabase / Postgres?',
        keywords: ['rls', 'policy', 'index', 'auth.uid', 'connection', 'pool', 'rpc', 'transaction'],
        hint: 'Cover Row-Level Security policies with indexed predicate columns, SECURITY DEFINER RPCs for atomic multi-table writes, and connection pooling.'
      ),
      (
        q: 'Describe a production outage or high-latency regression you owned end-to-end.',
        keywords: ['root cause', 'metrics', 'latency', 'alert', 'mitigated', 'postmortem', 'percent', 'sla'],
        hint: 'Walk through detection signals, immediate mitigation vs long-term fix, quantified impact, and automated regression guardrails.'
      ),
    ],
    'Product & System Design': [
      (
        q: 'How would you improve Verified Recruiter Response Rate on a job portal facing ghosting complaints?',
        keywords: ['sla', 'metric', 'funnel', 'response', 'badge', 'incentive', 'cohort', 'experiment'],
        hint: 'Define North Star metric (48h reply rate), segment causes (stale jobs vs spam applies), introduce Hiring Pulse SLA badges, and A/B test.'
      ),
      (
        q: 'Walk through pricing & packaging credits for an enterprise ATS + Resdex suite.',
        keywords: ['tier', 'conversion', 'ltv', 'cac', 'credit', 'retention', 'enterprise', 'revenue'],
        hint: 'Balance self-serve starter credits (free trial unlock) with usage-based Resdex/NVite consumption tiers and seat expansion.'
      ),
      (
        q: 'Tell me about a time you pushed back on stakeholders using customer data and metrics.',
        keywords: ['cohort', 'user', 'impact', 'tradeoff', 'launched', 'increased', 'reduced', 'aligned'],
        hint: 'Highlight user research evidence, quantifiable tradeoff framing, alignment on MVP scope, and post-launch results.'
      ),
    ],
  };

  @override
  void dispose() {
    _driveCodeCtrl.dispose();
    _mockAnswerCtrl.dispose();
    super.dispose();
  }

  void _evaluateMockAnswer() {
    final questions = _mockQuestions[_mockTrack]!;
    final current = questions[_mockQuestionIdx];
    final ans = _mockAnswerCtrl.text.trim();
    if (ans.length < 25) {
      setState(() {
        _mockFeedback = {
          'score': 28,
          'matched': <String>[],
          'missing': current.keywords.take(4).toList(),
          'hasMetrics': false,
          'advice': 'Your answer is quite short. Aim for 60-150 words covering architecture choices, edge cases, and measurable results.',
        };
      });
      return;
    }
    final lower = ans.toLowerCase();
    final matched = current.keywords.where((k) => lower.contains(k)).toList();
    final missing = current.keywords.where((k) => !lower.contains(k)).take(4).toList();
    final hasNumbers = RegExp(r'\d').hasMatch(ans);
    final wordCount = ans.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    final conceptScore = ((matched.length / current.keywords.length) * 55).round();
    final depthScore = (math.min(wordCount, 90) / 90 * 25).round();
    final starScore = hasNumbers ? 20 : 8;
    final total = math.min(98, math.max(35, conceptScore + depthScore + starScore));
    final advice = [
      if (matched.length < 3) 'Weave in deeper domain concepts (${missing.take(2).join(', ')}).',
      if (!hasNumbers) 'Add concrete numbers (e.g., latency in ms, % improvement, user scale) to strengthen STAR impact.',
      if (wordCount < 45) 'Expand slightly on trade-offs and edge-case handling.',
      if (total >= 80) 'Strong structured answer with solid technical precision and measurable framing!',
    ].join(' ');
    setState(() {
      _mockFeedback = {
        'score': total,
        'matched': matched,
        'missing': missing,
        'hasMetrics': hasNumbers,
        'advice': advice,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final minis = ref.watch(cmsMinisProvider).value ?? const [];
    final campusItems = minis.where((m) => m.kind == 'campus_contest' || m.kind == 'webinar').toList();
    final pathData = _roadmaps[_targetPath]!;
    final bundle = ref.watch(seekerProfileBundleProvider).value;
    final userSkillNames = (bundle?.skills ?? const []).map((s) => s.skillName.toLowerCase()).toSet();
    final requiredSkills = pathData.$1;
    final matchedSkills = requiredSkills.where((s) => userSkillNames.contains(s.toLowerCase())).toList();
    final readinessPct = requiredSkills.isEmpty ? 0 : ((matchedSkills.length / requiredSkills.length) * 100).round();
    final mockList = _mockQuestions[_mockTrack]!;
    final currentMock = mockList[_mockQuestionIdx];

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Naukri Campus, Pathfinder & QR Walk-In Drives', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),

        // QR Walk-In Check-In Card
        Card(
          color: NaukriColors.purpleTint.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.qrCode, size: 20, color: NaukriColors.purple),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Walk-In & Campus Drive Instant QR Check-In', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text('Enter Drive Code from the job fair QR poster (try sample code ACC-K8S-2026) to get a live digital interview token.'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _driveCodeCtrl,
                        decoration: const InputDecoration(labelText: 'Drive Code'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () async {
                        if (!ref.read(authControllerProvider).isSignedIn) {
                          context.go('/auth');
                          return;
                        }
                        if (_driveCodeCtrl.text.trim().isEmpty) {
                          showAppSnackBar('Enter a Drive Code to check in.', isError: true);
                          return;
                        }
                        try {
                          final res = await ref.read(seekerRepositoryProvider).checkInQrDrive(_driveCodeCtrl.text);
                          if (mounted) setState(() => _checkinResult = res);
                        } catch (e) {
                          showAppSnackBar('$e', isError: true);
                        }
                      },
                      child: const Text('Check In'),
                    ),
                  ],
                ),
                if (_checkinResult != null) ...[
                  const SizedBox(height: 12),
                  NaukriReveal(
                    offsetY: 6,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: NaukriColors.emerald)),
                      child: Text(
                        'Checked In: ${_checkinResult!['title']} at ${_checkinResult!['venue']}\n'
                        'Digital Queue Token: #${(_checkinResult!['checkin'] as Map)['token_number']} · Status: ${(_checkinResult!['checkin'] as Map)['status'].toString().toUpperCase()}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.emerald),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Naukri Pathfinder Roadmap & Skill Gap Visualizer
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.trendingUp, size: 20, color: NaukriColors.primaryBlue),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('Naukri Pathfinder — Role Transition Roadmap', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                NaukriSelectField<String>(
                  label: 'Select Target Career Destination',
                  value: _targetPath,
                  options: _roadmaps.keys.map((k) => NaukriSelectOption(value: k, label: k)).toList(),
                  onChanged: (v) => setState(() => _targetPath = v ?? _targetPath),
                ),
                const SizedBox(height: 12),
                Text('Expected Market Compensation: ${pathData.$2}', style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.emerald)),
                const SizedBox(height: 6),
                Text(
                  bundle == null
                      ? 'Core Skills Required (Sign in to match against your profile skills):'
                      : 'Profile Skill Readiness: $readinessPct% (${matchedSkills.length}/${requiredSkills.length} target skills on your profile)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: readinessPct >= 60 ? NaukriColors.emerald : NaukriColors.slateText),
                ),
                if (bundle != null) ...[
                  const SizedBox(height: 6),
                  NaukriAnimatedProgressBar(
                    progress: readinessPct / 100.0,
                    color: readinessPct >= 60 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: requiredSkills.map((s) {
                    final hasIt = userSkillNames.contains(s.toLowerCase());
                    return Chip(
                      avatar: Icon(
                        hasIt ? LucideIcons.circleCheck : LucideIcons.sparkles,
                        size: 14,
                        color: hasIt ? NaukriColors.emerald : NaukriColors.primaryBlue,
                      ),
                      label: Text(hasIt ? '$s · Matched' : s),
                      backgroundColor: hasIt ? NaukriColors.emeraldTint : NaukriColors.primaryBlueTint,
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                ...pathData.$3.map((step) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.circleCheck, size: 15, color: NaukriColors.primaryBlue),
                          const SizedBox(width: 8),
                          Expanded(child: Text(step, style: const TextStyle(fontSize: 13))),
                        ],
                      ),
                    )),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => context.go('/seeker/assessments'),
                  icon: const Icon(LucideIcons.award, size: 15),
                  label: const Text('Verify Missing Skills via Assessments'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // AI Mock Interview Coach
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(LucideIcons.mic, size: 20, color: NaukriColors.primaryBlue),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text('AI Mock Interview Practice Coach', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                NaukriSelectField<String>(
                  label: 'Select Interview Track',
                  value: _mockTrack,
                  options: _mockQuestions.keys.map((k) => NaukriSelectOption(value: k, label: k)).toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _mockTrack = v;
                        _mockQuestionIdx = 0;
                        _mockFeedback = null;
                        _showModelHint = false;
                      });
                    }
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: List.generate(mockList.length, (idx) {
                    return ChoiceChip(
                      label: Text('Question ${idx + 1}'),
                      selected: _mockQuestionIdx == idx,
                      onSelected: (_) => setState(() {
                        _mockQuestionIdx = idx;
                        _mockFeedback = null;
                        _showModelHint = false;
                      }),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FB),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: NaukriColors.hairline),
                  ),
                  child: Text(currentMock.q, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _mockAnswerCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Draft your structured STAR / technical answer',
                    hintText: 'Include architecture decisions, trade-offs, and quantified metrics...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _evaluateMockAnswer,
                      icon: const Icon(LucideIcons.sparkles, size: 15),
                      label: const Text('Evaluate Answer'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _showModelHint = !_showModelHint),
                      icon: const Icon(LucideIcons.lightbulb, size: 15),
                      label: Text(_showModelHint ? 'Hide Coach Hint' : 'Show Coach Hint'),
                    ),
                  ],
                ),
                if (_showModelHint) ...[
                  const SizedBox(height: 10),
                  NaukriReveal(
                    offsetY: 6,
                    duration: NaukriMotion.fast,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: NaukriColors.amberTint, borderRadius: BorderRadius.circular(10)),
                      child: Text('Coach Hint: ${currentMock.hint}', style: const TextStyle(fontSize: 12.5)),
                    ),
                  ),
                ],
                if (_mockFeedback != null) ...[
                  const SizedBox(height: 12),
                  NaukriReveal(
                    offsetY: 8,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: NaukriColors.primaryBlue.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mock Interview Rubric Score: ${_mockFeedback!['score']}/100',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: NaukriColors.primaryBlue),
                          ),
                          const SizedBox(height: 6),
                          NaukriAnimatedProgressBar(
                            progress: ((_mockFeedback!['score'] as num).toDouble() / 100.0),
                            color: (_mockFeedback!['score'] as num) >= 75 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                          ),
                          const SizedBox(height: 8),
                          Text(_mockFeedback!['advice'].toString(), style: const TextStyle(fontSize: 13)),
                          if ((_mockFeedback!['matched'] as List).isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text('Covered Concepts: ${(_mockFeedback!['matched'] as List).join(', ')}', style: const TextStyle(fontSize: 12, color: NaukriColors.emerald, fontWeight: FontWeight.w600)),
                          ],
                          if ((_mockFeedback!['missing'] as List).isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text('Suggested Additions: ${(_mockFeedback!['missing'] as List).join(', ')}', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Campus Contests & Webinars
        const Text('Naukri Campus Contests, Hackathons & Webinars', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 10),
        ...campusItems.map((c) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(backgroundColor: NaukriColors.coralTint, child: Icon(LucideIcons.graduationCap, color: NaukriColors.coralAccent)),
                        const SizedBox(width: 12),
                        Expanded(child: Text(c.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5))),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('${c.subtitle}\n${c.bodyMd}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: () => context.go(c.actionRoute ?? '/seeker/assessments'),
                        child: const Text('Explore'),
                      ),
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }
}

class _KpiChip extends StatelessWidget {
  const _KpiChip(this.label, this.val, this.color);
  final String label;
  final String val;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final numericSuffix = val.startsWith('₹ ') ? int.tryParse(val.substring(2).trim()) : null;
    return AnimatedContainer(
      duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
          if (numericSuffix != null)
            NaukriAnimatedCounter(
              value: numericSuffix,
              builder: (_, v) => Text('₹ $v', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
            )
          else
            Text(val, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}

Future<void> _openBecomeReferrerDialog(BuildContext context, WidgetRef ref, OrganizationSummary org) async {
  if (!ref.read(authControllerProvider).isSignedIn) {
    context.go('/auth');
    return;
  }
  final existing = await ref.read(seekerMyReferralProfileProvider.future);
  final desigCtrl = TextEditingController(text: existing?['designation']?.toString() ?? 'Senior Software Engineer');
  final deptCtrl = TextEditingController(text: ((existing?['departments'] as List?) ?? const ['Engineering']).join(', '));
  int maxPerMonth = (existing?['max_referrals_month'] as num?)?.toInt() ?? 5;
  bool isActive = existing?['is_active'] != false;
  bool saving = false;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => NaukriFormDialog(
        title: 'Referrer Opt-In · ${org.name}',
        primaryLabel: 'Save Referrer Profile',
        saving: saving,
        maxWidth: 460,
        managedDisposables: [desigCtrl, deptCtrl],
        onSave: () async {
          setS(() => saving = true);
          try {
            final depts = deptCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
            await ref.read(seekerRepositoryProvider).upsertMyReferralProfile(
                  orgId: org.id,
                  designation: desigCtrl.text.trim().isEmpty ? 'Employee' : desigCtrl.text.trim(),
                  departments: depts.isEmpty ? const ['Engineering'] : depts,
                  maxPerMonth: maxPerMonth,
                  isActive: isActive,
                );
            if (ctx.mounted) {
              FocusScope.of(ctx).unfocus();
              Navigator.pop(ctx);
            }
            ref.invalidate(seekerMyReferralProfileProvider);
            ref.invalidate(seekerCompanyDetailsProvider(org.id));
            showAppSnackBar('Referral Exchange profile updated!');
          } catch (e) {
            if (ctx.mounted) setS(() => saving = false);
            showAppSnackBar('Failed to save referrer profile: $e', isError: true);
          }
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: desigCtrl, decoration: const InputDecoration(labelText: 'Your Role / Designation *')),
            const SizedBox(height: 10),
            TextField(controller: deptCtrl, decoration: const InputDecoration(labelText: 'Departments you refer for (comma-separated)')),
            const SizedBox(height: 10),
            NaukriSelectField<int>(
              label: 'Monthly Referral Limit',
              value: maxPerMonth,
              options: const [
                NaukriSelectOption(value: 3, label: 'Up to 3 / month'),
                NaukriSelectOption(value: 5, label: 'Up to 5 / month'),
                NaukriSelectOption(value: 10, label: 'Up to 10 / month'),
              ],
              onChanged: (v) => setS(() => maxPerMonth = v ?? 5),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Visible for Referral Pitches', style: TextStyle(fontSize: 13)),
              value: isActive,
              onChanged: (v) => setS(() => isActive = v),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showMyReferralsSheet(BuildContext context, WidgetRef ref) async {
  if (!ref.read(authControllerProvider).isSignedIn) {
    context.go('/auth');
    return;
  }
  final uid = ref.read(authControllerProvider).profile?.id;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final reqsAsync = ref.watch(seekerMyReferralRequestsProvider);
        return FractionallySizedBox(
          heightFactor: 0.78,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('My Referral Exchange Activity', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Expanded(
                  child: reqsAsync.when(
                    loading: () => const NaukriListSkeleton(),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (rows) {
                      if (rows.isEmpty) {
                        return const NaukriEmptyState(
                          icon: LucideIcons.handshake,
                          title: 'No Referral Pitches Yet',
                          subtitle: 'Request a referral on a company page or opt in as an employee referrer.',
                        );
                      }
                      return ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          final id = (r['id'] as num).toInt();
                          final isIncoming = r['referrer_user_id']?.toString() == uid;
                          final orgName = (r['organizations'] as Map?)?['name']?.toString() ?? 'Company';
                          final jobTitle = (r['jobs'] as Map?)?['title']?.toString() ?? 'Open Roles';
                          final status = r['status']?.toString() ?? 'pending';
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Chip(
                                        label: Text(isIncoming ? 'Incoming Request' : 'Sent Pitch', style: const TextStyle(fontSize: 11)),
                                        backgroundColor: isIncoming ? NaukriColors.purpleTint : NaukriColors.primaryBlueTint,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text('$orgName · $jobTitle', style: const TextStyle(fontWeight: FontWeight.w700))),
                                      Chip(label: Text(status.toUpperCase(), style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact),
                                    ],
                                  ),
                                  if ((r['pitch_note']?.toString() ?? '').isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(r['pitch_note'].toString(), style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                                  ],
                                  if (isIncoming && status == 'pending') ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        FilledButton(
                                          onPressed: () async {
                                            await ref.read(seekerRepositoryProvider).respondReferralRequest(requestId: id, status: 'referred');
                                            ref.invalidate(seekerMyReferralRequestsProvider);
                                          },
                                          child: const Text('Mark Referred'),
                                        ),
                                        OutlinedButton(
                                          onPressed: () async {
                                            await ref.read(seekerRepositoryProvider).respondReferralRequest(requestId: id, status: 'declined');
                                            ref.invalidate(seekerMyReferralRequestsProvider);
                                          },
                                          child: const Text('Decline'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
