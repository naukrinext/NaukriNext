import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class RecruiterInboxOffersPage extends ConsumerStatefulWidget {
  const RecruiterInboxOffersPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<RecruiterInboxOffersPage> createState() => _RecruiterInboxOffersPageState();
}

class _RecruiterInboxOffersPageState extends ConsumerState<RecruiterInboxOffersPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this, initialIndex: widget.initialTabIndex.clamp(0, 2));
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
        icon: LucideIcons.messagesSquare,
        title: 'Workspace Required',
        subtitle: 'Setup an employer workspace to manage candidate chats, digital offers, and hiring team members.',
      );
    }

    final convs = ref.watch(recruiterConversationsProvider).value ?? const [];
    final offers = ref.watch(recruiterOffersProvider).value ?? const [];
    final team = ref.watch(recruiterTeamMembersProvider).value ?? const [];
    final tier = Breakpoints.of(context);
    final isUltraNarrow = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(1) > 1.3;

    return Column(
      children: [
        Material(
          color: NaukriColors.card,
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: isUltraNarrow || tier == ScreenTier.mobile,
            tabAlignment: (isUltraNarrow || tier == ScreenTier.mobile) ? TabAlignment.start : TabAlignment.fill,
            labelPadding: EdgeInsets.symmetric(horizontal: isUltraNarrow ? 12 : 16),
            labelColor: NaukriColors.primaryBlue,
            unselectedLabelColor: NaukriColors.slateText,
            tabs: [
              Tab(text: 'Candidate Chat (${convs.length})'),
              Tab(text: 'Released Offers (${offers.length})'),
              Tab(text: 'Hiring Team (${team.length})'),
            ],
          ),
        ),
        const Divider(height: 1, color: NaukriColors.hairline),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              const _CandidateInboxTab(),
              const _OffersTrackerTab(),
              const _TeamDirectoryTab(),
            ],
          ),
        ),
      ],
    );
  }
}

class _CandidateInboxTab extends ConsumerStatefulWidget {
  const _CandidateInboxTab();

  @override
  ConsumerState<_CandidateInboxTab> createState() => _CandidateInboxTabState();
}

class _CandidateInboxTabState extends ConsumerState<_CandidateInboxTab> {
  final _searchCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  Map<String, dynamic>? _activeConv;
  bool _sending = false;

  static const _quickReplies = [
    'Hi! Are you available for a quick 20-min discussion tomorrow?',
    'Please choose your preferred interview slot in the portal.',
    'Sharing compensation & role expectations — let us know your thoughts.',
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final convsAsync = ref.watch(recruiterConversationsProvider);
    final tier = Breakpoints.of(context);
    final myUid = ref.watch(authControllerProvider).profile?.id;

    return convsAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('Inbox load failed: $e')),
      data: (rows) {
        if (rows.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.messagesSquare,
            title: 'No Candidate Conversations Yet',
            subtitle: 'Open any applicant inside the RMS ATS Board and click Message to start a real-time thread.',
            action: FilledButton.icon(
              onPressed: () => context.go('/recruiter/ats'),
              icon: const Icon(LucideIcons.columns3, size: 15),
              label: const Text('Open ATS Pipeline'),
            ),
          );
        }

        final q = _searchCtrl.text.trim().toLowerCase();
        final filtered = rows.where((c) {
          if (q.isEmpty) return true;
          final cand = (c['profiles'] as Map?)?['full_name']?.toString().toLowerCase() ?? '';
          final job = (c['jobs'] as Map?)?['title']?.toString().toLowerCase() ?? '';
          final prev = c['last_message_preview']?.toString().toLowerCase() ?? '';
          return cand.contains(q) || job.contains(q) || prev.contains(q);
        }).toList();

        if (_activeConv == null && tier != ScreenTier.mobile && filtered.isNotEmpty) {
          _activeConv = filtered.first;
        }

        final threadList = Container(
          color: NaukriColors.card,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Search candidates or role...',
                    isDense: true,
                    prefixIcon: Icon(LucideIcons.search, size: 16, color: NaukriColors.mutedText),
                  ),
                ),
              ),
              const Divider(height: 1, color: NaukriColors.hairline),
              Expanded(
                child: ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, color: NaukriColors.hairline),
                  itemBuilder: (_, i) {
                    final c = filtered[i];
                    final id = (c['id'] as num?)?.toInt();
                    final active = (_activeConv?['id'] as num?)?.toInt() == id;
                    final candName = (c['profiles'] as Map?)?['full_name']?.toString() ?? 'Candidate';
                    final jobTitle = (c['jobs'] as Map?)?['title']?.toString() ?? 'Open Requisition';
                    final preview = c['last_message_preview']?.toString() ?? '';
                    final dt = DateTime.tryParse(c['last_message_at']?.toString() ?? '');
                    return InkWell(
                      onTap: () => setState(() => _activeConv = c),
                      child: Container(
                        color: active ? NaukriColors.primaryBlueTint : NaukriColors.card,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: NaukriColors.primaryBlueTint,
                              child: Text(
                                candName.isNotEmpty ? candName[0].toUpperCase() : 'C',
                                style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(candName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                      ),
                                      if (dt != null)
                                        Text(NaukriFormatters.formatRelativeTime(dt), style: const TextStyle(fontSize: 10.5, color: NaukriColors.mutedText)),
                                    ],
                                  ),
                                  Text(jobTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: NaukriColors.primaryBlue, fontWeight: FontWeight.w600)),
                                  if (preview.isNotEmpty)
                                    Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: NaukriColors.slateText)),
                                ],
                              ),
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
        );

        Widget chatPane() {
          final c = _activeConv;
          if (c == null) {
            return const NaukriEmptyState(
              icon: LucideIcons.messageSquare,
              title: 'Select a Candidate Thread',
              subtitle: 'Choose a conversation on the left to review history or send quick interview updates.',
            );
          }
          final convId = (c['id'] as num).toInt();
          final candName = (c['profiles'] as Map?)?['full_name']?.toString() ?? 'Candidate';
          final candEmail = (c['profiles'] as Map?)?['email']?.toString() ?? '';
          final jobTitle = (c['jobs'] as Map?)?['title']?.toString() ?? 'Open Requisition';

          return Container(
            color: NaukriColors.card,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: const BoxDecoration(
                    color: NaukriColors.card,
                    border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
                  ),
                  child: Row(
                    children: [
                      if (tier == ScreenTier.mobile)
                        IconButton(
                          icon: const Icon(LucideIcons.arrowLeft, size: 18),
                          onPressed: () => setState(() => _activeConv = null),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(candName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: NaukriColors.navyInk)),
                            Text('$jobTitle${candEmail.isNotEmpty ? ' · $candEmail' : ''}', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: StreamBuilder<List<ChatMessageItem>>(
                    stream: ref.read(recruiterRepositoryProvider).streamConversationMessages(convId),
                    builder: (_, snap) {
                      if (snap.hasError) {
                        return Center(child: Text('Could not load messages: ${snap.error}'));
                      }
                      final msgs = snap.data ?? const <ChatMessageItem>[];
                      if (msgs.isEmpty) {
                        return const NaukriEmptyState(
                          icon: LucideIcons.send,
                          title: 'Send First Message',
                          subtitle: 'Use a quick template below or write a personalized note to the candidate.',
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: msgs.length,
                        itemBuilder: (_, idx) {
                          final m = msgs[idx];
                          final mine = m.senderId == myUid;
                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              constraints: const BoxConstraints(maxWidth: 420),
                              decoration: BoxDecoration(
                                color: mine ? NaukriColors.primaryBlue : NaukriColors.canvas,
                                borderRadius: BorderRadius.circular(14),
                                border: mine ? null : Border.all(color: NaukriColors.hairline),
                              ),
                              child: Text(
                                m.body,
                                style: TextStyle(fontSize: 13.5, color: mine ? Colors.white : NaukriColors.navyInk),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                const Divider(height: 1, color: NaukriColors.hairline),
                Container(
                  color: NaukriColors.card,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _quickReplies.map((tpl) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ActionChip(
                                label: Text(tpl, style: const TextStyle(fontSize: 11.5)),
                                onPressed: () => setState(() => _msgCtrl.text = tpl),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _msgCtrl,
                              decoration: const InputDecoration(hintText: 'Write message to candidate...', isDense: true),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _sending
                                ? null
                                : () async {
                                    final body = _msgCtrl.text.trim();
                                    if (body.isEmpty) return;
                                    setState(() => _sending = true);
                                    try {
                                      await ref.read(recruiterRepositoryProvider).sendConversationMessage(convId, body);
                                      if (mounted) _msgCtrl.clear();
                                    } catch (e) {
                                      showAppSnackBar('Could not send message: $e', isError: true);
                                    } finally {
                                      if (mounted) setState(() => _sending = false);
                                    }
                                  },
                            icon: const Icon(LucideIcons.send, size: 15),
                            label: const Text('Send'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        if (tier == ScreenTier.mobile) {
          return _activeConv == null ? threadList : chatPane();
        }
        return Row(
          children: [
            SizedBox(width: 320, child: threadList),
            const VerticalDivider(width: 1, color: NaukriColors.hairline),
            Expanded(child: chatPane()),
          ],
        );
      },
    );
  }
}

class _OffersTrackerTab extends ConsumerWidget {
  const _OffersTrackerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offersAsync = ref.watch(recruiterOffersProvider);
    final tier = Breakpoints.of(context);
    final pad = tier == ScreenTier.mobile ? 14.0 : 22.0;

    return offersAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('Offers load error: $e')),
      data: (offers) {
        if (offers.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.badgeCheck,
            title: 'No Digital Offers Released Yet',
            subtitle: 'Release structured CTC breakdowns & ESOP letters right from any candidate card in ATS.',
            action: FilledButton.icon(
              onPressed: () => context.go('/recruiter/ats'),
              icon: const Icon(LucideIcons.columns3, size: 15),
              label: const Text('Go to ATS Board'),
            ),
          );
        }

        return ListView.separated(
          padding: EdgeInsets.all(pad),
          itemCount: offers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final o = offers[i];
            final candProfile = o['candidate_profiles'] as Map?;
            final candName = (candProfile?['profiles'] as Map?)?['full_name']?.toString() ?? 'Candidate';
            final status = o['status']?.toString() ?? 'released';
            final fixed = (o['fixed_ctc'] as num?) ?? 0;
            final variable = (o['variable_ctc'] as num?) ?? 0;
            final bonus = (o['joining_bonus'] as num?) ?? 0;
            final esop = (o['esop_value'] as num?) ?? 0;
            final total = fixed + variable + bonus + esop;
            final isAccepted = status == 'accepted';
            final isDeclined = status == 'declined' || status == 'expired';

            return NaukriReveal(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: NaukriColors.card,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: NaukriColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${o['role_title'] ?? 'Role'} · $candName', style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                              const SizedBox(height: 3),
                              Text('Joining: ${o['joining_date'] ?? ''} · Expires: ${o['expiry_date'] ?? ''}', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                            ],
                          ),
                        ),
                        Chip(
                          label: Text(
                            status.replaceAll('_', ' ').toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isAccepted ? NaukriColors.emerald : (isDeclined ? NaukriColors.rose : NaukriColors.primaryBlue),
                            ),
                          ),
                          backgroundColor: isAccepted ? NaukriColors.emeraldTint : (isDeclined ? NaukriColors.roseTint : NaukriColors.primaryBlueTint),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        _MiniValueChip(label: 'Total Package', value: NaukriFormatters.formatSingleCtcInr(total)),
                        _MiniValueChip(label: 'Fixed', value: NaukriFormatters.formatSingleCtcInr(fixed)),
                        _MiniValueChip(label: 'Variable', value: NaukriFormatters.formatSingleCtcInr(variable)),
                        if (bonus > 0) _MiniValueChip(label: 'Bonus', value: NaukriFormatters.formatSingleCtcInr(bonus)),
                        if (esop > 0) _MiniValueChip(label: 'ESOPs', value: NaukriFormatters.formatSingleCtcInr(esop)),
                      ],
                    ),
                    if ((o['candidate_response_note']?.toString() ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: NaukriColors.canvas,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: NaukriColors.hairline),
                        ),
                        child: Text('Candidate Note: ${o['candidate_response_note']}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.navyInk)),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _TeamDirectoryTab extends ConsumerWidget {
  const _TeamDirectoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final teamAsync = ref.watch(recruiterTeamMembersProvider);
    final tier = Breakpoints.of(context);
    final pad = tier == ScreenTier.mobile ? 14.0 : 22.0;

    return teamAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('Team load error: $e')),
      data: (members) {
        if (members.isEmpty) {
          return const NaukriEmptyState(
            icon: LucideIcons.users,
            title: 'No Team Members Found',
            subtitle: 'Organization recruiters and interviewers appear here once onboarded.',
          );
        }

        return ListView.separated(
          padding: EdgeInsets.all(pad),
          itemCount: members.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final m = members[i];
            final prof = m['profiles'] as Map?;
            final name = prof?['full_name']?.toString() ?? 'Team Member';
            final email = prof?['email']?.toString() ?? '';
            final role = m['org_role']?.toString() ?? 'lead_recruiter';
            final domains = List<String>.from(m['hiring_domains'] as List? ?? const []);

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: NaukriColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: NaukriColors.hairline),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: NaukriColors.primaryBlueTint,
                    child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'R', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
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
                            Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: NaukriColors.navyInk)),
                            Chip(
                              label: Text(role.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (m['is_public_recruiter'] == true)
                              const Chip(
                                label: Text('Public vCard Live', style: TextStyle(fontSize: 10, color: NaukriColors.emerald)),
                                backgroundColor: NaukriColors.emeraldTint,
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text('${m['designation'] ?? 'Talent Acquisition'}${email.isNotEmpty ? ' · $email' : ''}', style: const TextStyle(fontSize: 12, color: NaukriColors.slateText)),
                        if (domains.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: domains.map((d) => Chip(label: Text(d, style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact)).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _MiniValueChip extends StatelessWidget {
  const _MiniValueChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: NaukriColors.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Text('$label: $value', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
    );
  }
}
