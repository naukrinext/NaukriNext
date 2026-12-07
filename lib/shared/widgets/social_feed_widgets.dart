import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../app/theme/naukri_colors.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/utils/formatters.dart';
import '../../features/seeker/providers/seeker_providers.dart';
import '../models/job_models.dart';
import '../models/resdex_models.dart';
import 'naukri_widgets.dart';

class FeedPostCard extends StatelessWidget {
  const FeedPostCard({
    super.key,
    required this.post,
    this.onLikeToggle,
    this.onCommentTap,
    this.onFollowAuthorToggle,
    this.onFollowOrgToggle,
    this.onOpenJob,
    this.onOpenAuthor,
    this.onOpenOrg,
    this.showFollowButtons = true,
    this.trailingWidget,
  });

  final FeedPostItem post;
  final VoidCallback? onLikeToggle;
  final VoidCallback? onCommentTap;
  final VoidCallback? onFollowAuthorToggle;
  final VoidCallback? onFollowOrgToggle;
  final VoidCallback? onOpenJob;
  final VoidCallback? onOpenAuthor;
  final VoidCallback? onOpenOrg;
  final bool showFollowButtons;
  final Widget? trailingWidget;

  @override
  Widget build(BuildContext context) {
    final (typeLabel, typeColor, typeBg) = switch (post.postType) {
      'walkin_update' => ('WALK-IN UPDATE', NaukriColors.amber, NaukriColors.amberTint),
      'company_culture' => ('COMPANY CULTURE', NaukriColors.purple, NaukriColors.purpleTint),
      'interview_tip' => ('INTERVIEW PREP', NaukriColors.emerald, NaukriColors.emeraldTint),
      'leadership_note' => ('LEADERSHIP NOTE', NaukriColors.navyInk, const Color(0xFFE2E8F0)),
      'referral_open' => ('REFERRAL OPEN', NaukriColors.coralAccent, NaukriColors.coralTint),
      _ => ('HIRING ALERT', NaukriColors.primaryBlue, NaukriColors.primaryBlueTint),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Author & Follow Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: onOpenAuthor,
                  borderRadius: BorderRadius.circular(20),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: NaukriColors.primaryBlueTint,
                    child: Text(
                      post.authorName.trim().isNotEmpty ? post.authorName.trim()[0].toUpperCase() : 'R',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            onTap: onOpenAuthor,
                            child: Text(
                              post.authorName,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: NaukriColors.navyInk),
                            ),
                          ),
                          if (post.orgKycStatus == 'verified')
                            const Icon(LucideIcons.badgeCheck, size: 14, color: NaukriColors.primaryBlue),
                          if (post.isPinned)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(color: NaukriColors.amberTint, borderRadius: BorderRadius.circular(999)),
                              child: const Text('PINNED', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: NaukriColors.amber)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      InkWell(
                        onTap: onOpenOrg,
                        child: Text(
                          '${post.authorDesignation} at ${post.orgName} · ${NaukriFormatters.formatRelativeTime(post.createdAt)}',
                          style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText),
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailingWidget != null)
                  trailingWidget!
                else if (showFollowButtons && onFollowAuthorToggle != null)
                  TextButton.icon(
                    onPressed: onFollowAuthorToggle,
                    icon: Icon(post.isFollowingAuthor ? Icons.check_circle : LucideIcons.userPlus, size: 15),
                    label: Text(post.isFollowingAuthor ? 'Following' : 'Follow'),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // Type Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: typeBg, borderRadius: BorderRadius.circular(999)),
              child: Text(typeLabel, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: typeColor)),
            ),
            const SizedBox(height: 8),

            // Title & Body
            Text(post.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
            const SizedBox(height: 6),
            Text(post.body, style: const TextStyle(fontSize: 13.5, color: NaukriColors.slateText, height: 1.45)),

            if (post.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: post.tags
                    .map((t) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: NaukriColors.canvas, borderRadius: BorderRadius.circular(999), border: Border.all(color: NaukriColors.hairline)),
                          child: Text(t.startsWith('#') ? t : '#$t', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: NaukriColors.primaryBlue)),
                        ))
                    .toList(),
              ),
            ],

            if (post.jobId != null) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: onOpenJob,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NaukriColors.primaryBlueTint.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: NaukriColors.primaryBlue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.briefcase, size: 17, color: NaukriColors.primaryBlue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              post.jobTitle ?? 'Open Role at ${post.orgName}',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: NaukriColors.navyInk),
                            ),
                            Text('Tap to view full JD, AI ATS match & Apply', style: const TextStyle(fontSize: 11.5, color: NaukriColors.slateText)),
                          ],
                        ),
                      ),
                      const Icon(LucideIcons.arrowRight, size: 16, color: NaukriColors.primaryBlue),
                    ],
                  ),
                ),
              ),
            ],

            const Divider(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: onLikeToggle,
                  icon: Icon(
                    post.isLiked ? Icons.favorite_rounded : LucideIcons.heart,
                    size: 16,
                    color: post.isLiked ? NaukriColors.rose : NaukriColors.slateText,
                  ),
                  label: Text('${post.likesCount} Likes', style: TextStyle(color: post.isLiked ? NaukriColors.rose : NaukriColors.slateText)),
                ),
                TextButton.icon(
                  onPressed: onCommentTap,
                  icon: const Icon(LucideIcons.messageSquare, size: 15, color: NaukriColors.slateText),
                  label: Text('${post.commentsCount} Comments', style: const TextStyle(color: NaukriColors.slateText)),
                ),
                if (showFollowButtons && onFollowOrgToggle != null)
                  TextButton.icon(
                    onPressed: onFollowOrgToggle,
                    icon: Icon(post.isFollowingOrg ? LucideIcons.building2 : LucideIcons.plus, size: 15),
                    label: Text(post.isFollowingOrg ? 'Following Co.' : 'Follow Co.'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showPostCommentsSheet(BuildContext context, WidgetRef ref, FeedPostItem post, {VoidCallback? onUpdated}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _PostCommentsSheetBody(
      post: post,
      onUpdated: onUpdated,
      onRequireAuth: () {
        Navigator.pop(ctx);
        context.go('/auth');
      },
    ),
  );
}

class _PostCommentsSheetBody extends ConsumerStatefulWidget {
  const _PostCommentsSheetBody({
    required this.post,
    required this.onRequireAuth,
    this.onUpdated,
  });

  final FeedPostItem post;
  final VoidCallback onRequireAuth;
  final VoidCallback? onUpdated;

  @override
  ConsumerState<_PostCommentsSheetBody> createState() => _PostCommentsSheetBodyState();
}

class _PostCommentsSheetBodyState extends ConsumerState<_PostCommentsSheetBody> {
  final _commentCtrl = TextEditingController();
  bool _posting = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: 440,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Discussion · ${post.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                  IconButton(
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<List<FeedPostCommentItem>>(
                future: ref.read(seekerRepositoryProvider).fetchPostComments(post.id),
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final comments = snap.data ?? const [];
                  if (comments.isEmpty) {
                    return const NaukriEmptyState(
                      icon: LucideIcons.messageCircle,
                      title: 'No Comments Yet',
                      subtitle: 'Ask a question about this role, tech stack, or hiring timeline.',
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: comments.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final c = comments[i];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor: NaukriColors.primaryBlueTint,
                            child: Text(c.authorName.isNotEmpty ? c.authorName[0].toUpperCase() : 'U', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(color: NaukriColors.canvas, borderRadius: BorderRadius.circular(10)),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text(c.authorName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                                      Text(NaukriFormatters.formatRelativeTime(c.createdAt), style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(c.body, style: const TextStyle(fontSize: 13)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentCtrl,
                      decoration: const InputDecoration(hintText: 'Write a question or comment...', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _posting
                        ? null
                        : () async {
                            final auth = ref.read(authControllerProvider);
                            if (!auth.isSignedIn) {
                              widget.onRequireAuth();
                              return;
                            }
                            if (_commentCtrl.text.trim().isEmpty) return;
                            setState(() => _posting = true);
                            try {
                              await ref.read(seekerRepositoryProvider).addPostComment(post.id, _commentCtrl.text);
                              _commentCtrl.clear();
                              ref.invalidate(seekerFollowingFeedProvider);
                              widget.onUpdated?.call();
                            } finally {
                              if (mounted) setState(() => _posting = false);
                            }
                          },
                    child: Text(_posting ? '...' : 'Post'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showRecruiterVCardSheet(BuildContext context, WidgetRef ref, String recruiterUserId) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Consumer(
      builder: (ctx, ref, _) {
        final asyncData = ref.watch(recruiterVCardDetailsProvider(recruiterUserId));
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.82,
          child: asyncData.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error loading recruiter vCard: $e')),
            data: (data) {
              final vcard = data['vcard'] as OrgMemberItem?;
              if (vcard == null) {
                return const Center(child: Text('Recruiter profile is private or inactive.'));
              }
              final isFollowingRec = data['is_following_recruiter'] == true;
              final jobs = List<JobPosting>.from(data['jobs'] as List? ?? const []);
              final posts = List<FeedPostItem>.from(data['posts'] as List? ?? const []);

              return Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    color: NaukriColors.card,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: NaukriColors.primaryBlueTint,
                              child: Text(vcard.displayName[0].toUpperCase(), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(vcard.displayName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                                  Text('${vcard.designation} · ${vcard.orgName}', style: const TextStyle(fontSize: 13, color: NaukriColors.slateText)),
                                  Text('${vcard.followersCount} Followers · ${posts.length} Posts · ${jobs.length} Open Jobs', style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                                ],
                              ),
                            ),
                            IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                          ],
                        ),
                        if (vcard.bio.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(vcard.bio, style: const TextStyle(fontSize: 13)),
                        ],
                        if (vcard.hiringDomains.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: vcard.hiringDomains.map((d) => Chip(label: Text(d, style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact)).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: () async {
                                if (!ref.read(authControllerProvider).isSignedIn) {
                                  Navigator.pop(ctx);
                                  context.go('/auth');
                                  return;
                                }
                                await ref.read(seekerRepositoryProvider).toggleFollowRecruiter(recruiterUserId, isFollowingRec);
                                ref.invalidate(recruiterVCardDetailsProvider(recruiterUserId));
                                ref.invalidate(seekerFollowingFeedProvider);
                                ref.invalidate(seekerPublicRecruitersProvider);
                                ref.invalidate(seekerFollowedRecruitersProvider);
                              },
                              icon: Icon(isFollowingRec ? LucideIcons.circleCheck : LucideIcons.userPlus, size: 15),
                              label: Text(isFollowingRec ? 'Following' : 'Follow Recruiter'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(ctx);
                                context.go('/seeker/companies?orgId=${vcard.organizationId}');
                              },
                              icon: const Icon(LucideIcons.building2, size: 15),
                              label: const Text('Company Microsite'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        if (posts.isNotEmpty) ...[
                          const Text('Recent Hiring Posts & Updates', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                          const SizedBox(height: 8),
                          ...posts.map((p) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: FeedPostCard(
                                  post: p,
                                  showFollowButtons: false,
                                  onLikeToggle: () async {
                                    await ref.read(seekerRepositoryProvider).toggleLikePost(p.id, p.isLiked);
                                    ref.invalidate(recruiterVCardDetailsProvider(recruiterUserId));
                                    ref.invalidate(seekerFollowingFeedProvider);
                                  },
                                  onCommentTap: () => showPostCommentsSheet(ctx, ref, p, onUpdated: () => ref.invalidate(recruiterVCardDetailsProvider(recruiterUserId))),
                                  onOpenJob: p.jobId == null
                                      ? null
                                      : () {
                                          Navigator.pop(ctx);
                                          context.go('/seeker/jobs/${p.jobId}');
                                        },
                                ),
                              )),
                        ],
                        const SizedBox(height: 8),
                        Text('Active Jobs (${jobs.length})', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                        const SizedBox(height: 8),
                        if (jobs.isEmpty)
                          const Text('No active jobs right now.')
                        else
                          ...jobs.map((j) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  title: Text(j.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                                  subtitle: Text('${j.cityNames.join(", ")} · ${NaukriFormatters.formatExperienceMonths(j.expMinMonths, j.expMaxMonths)}'),
                                  trailing: const Icon(LucideIcons.chevronRight, size: 16),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    context.go('/seeker/jobs/${j.id}', extra: j);
                                  },
                                ),
                              )),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
}
