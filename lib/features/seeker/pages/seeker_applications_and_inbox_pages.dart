import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../../../shared/widgets/social_feed_widgets.dart';
import '../providers/seeker_providers.dart';

class SeekerApplicationsPage extends ConsumerStatefulWidget {
  const SeekerApplicationsPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  ConsumerState<SeekerApplicationsPage> createState() => _SeekerApplicationsPageState();
}

class _SeekerApplicationsPageState extends ConsumerState<SeekerApplicationsPage> with SingleTickerProviderStateMixin {
  static const _stages = [
    'applied',
    'viewed',
    'downloaded',
    'shortlisted',
    'tech_round',
    'offered',
    'hired',
  ];

  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 4),
    );
  }

  @override
  void didUpdateWidget(covariant SeekerApplicationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTabIndex != widget.initialTabIndex) {
      final target = widget.initialTabIndex.clamp(0, 4);
      if (_tabCtrl.index != target) _tabCtrl.animateTo(target);
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isSignedIn) {
      return Center(child: FilledButton(onPressed: () => context.go('/auth'), child: const Text('Login to Track Applications')));
    }

    final appsAsync = ref.watch(seekerApplicationsProvider);
    final savedCount = ref.watch(seekerSavedJobsProvider).value?.length ?? 0;
    final appsCount = appsAsync.value?.length ?? 0;
    final useScrollableTabs = Breakpoints.isMobile(context) || MediaQuery.textScalerOf(context).scale(1) > 1.25;

    return Column(
      children: [
        Material(
          color: NaukriColors.card,
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: useScrollableTabs,
            tabAlignment: useScrollableTabs ? TabAlignment.start : TabAlignment.fill,
            labelPadding: EdgeInsets.symmetric(horizontal: useScrollableTabs ? 14 : 6),
            labelColor: NaukriColors.primaryBlue,
            unselectedLabelColor: NaukriColors.slateText,
            tabs: [
              Tab(text: appsCount > 0 ? 'Applied ($appsCount)' : 'Applied Jobs'),
              Tab(text: savedCount > 0 ? 'Saved ($savedCount)' : 'Saved'),
              const Tab(text: 'Alerts'),
              const Tab(text: 'Interviews'),
              const Tab(text: 'Offers'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
                // Tab 1: Applications 6-stage Tracker
                appsAsync.when(
                  loading: () => const NaukriListSkeleton(),
                  error: (e, _) => Center(child: Text('$e')),
                  data: (apps) {
                    if (apps.isEmpty) {
                      return NaukriEmptyState(
                        icon: LucideIcons.briefcase,
                        title: 'No Applications Yet',
                        subtitle: 'Explore KYC-verified roles and track every stage of your hiring journey here.',
                        action: FilledButton.icon(
                          onPressed: () => context.go('/seeker/search'),
                          icon: const Icon(LucideIcons.search, size: 16),
                          label: const Text('Explore Jobs'),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: apps.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final a = apps[i];
                        final stageIdx = _stages.indexOf(a.stage).clamp(0, _stages.length - 1);
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(a.jobTitle, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                                        Text('${a.companyName} · Applied ${NaukriFormatters.formatRelativeTime(a.createdAt)}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.mutedText)),
                                      ],
                                    ),
                                    if (a.isPriorityApplicant)
                                      const Chip(
                                        label: Text('Priority', style: TextStyle(fontSize: 11, color: NaukriColors.amber, fontWeight: FontWeight.w700)),
                                        backgroundColor: NaukriColors.amberTint,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    Chip(
                                      label: Text('${a.matchScore}% Match', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                                      backgroundColor: NaukriColors.primaryBlueTint,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (a.stage == 'rejected' || a.stage == 'auto_filtered' || a.stage == 'withdrawn')
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(color: NaukriColors.roseTint, borderRadius: BorderRadius.circular(10)),
                                    child: Row(
                                      children: [
                                        const Icon(LucideIcons.shieldAlert, size: 16, color: NaukriColors.rose),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Status: ${a.stage.toUpperCase()}'
                                            '${a.rejectionFeedbackCode != null ? " · Reason: ${a.rejectionFeedbackCode}" : ""}'
                                            '${a.rejectionFeedbackNote != null ? " (${a.rejectionFeedbackNote})" : ""}',
                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NaukriColors.rose),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: List.generate(_stages.length, (idx) {
                                        final reached = idx <= stageIdx;
                                        return Padding(
                                          padding: const EdgeInsets.only(right: 10),
                                          child: Row(
                                            children: [
                                              Icon(
                                                reached ? LucideIcons.circleCheck : Icons.circle_outlined,
                                                size: 16,
                                                color: reached ? NaukriColors.emerald : NaukriColors.mutedText,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                _stages[idx].replaceAll('_', ' ').toUpperCase(),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: reached ? FontWeight.w700 : FontWeight.w500,
                                                  color: reached ? NaukriColors.navyInk : NaukriColors.mutedText,
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                const SizedBox(height: 10),
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (a.stage != 'withdrawn' && a.stage != 'hired')
                                      TextButton(
                                        onPressed: () async {
                                          final ok = await showNaukriConfirmDialog(
                                            context,
                                            title: 'Withdraw Application?',
                                            message: 'Withdraw your application for "${a.jobTitle}" at ${a.companyName}? This cannot be undone and the hiring team will see the withdrawal.',
                                            confirmLabel: 'Withdraw Application',
                                            destructive: true,
                                          );
                                          if (!ok) return;
                                          try {
                                            await ref.read(seekerRepositoryProvider).withdrawApplication(a.id);
                                            ref.invalidate(seekerApplicationsProvider);
                                            showAppSnackBar('Application withdrawn for ${a.jobTitle}.');
                                          } catch (e) {
                                            showAppSnackBar('Could not withdraw application: $e', isError: true);
                                          }
                                        },
                                        child: const Text('Withdraw', style: TextStyle(color: NaukriColors.rose)),
                                      ),
                                    TextButton(
                                      onPressed: () => context.push('/seeker/jobs/${a.jobId}'),
                                      child: const Text('View Job'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),

                // Tab 2: Saved Bookmarked Jobs
                const _SeekerSavedJobsTab(),

                // Tab 3: Saved Job Search Alerts
                const _SeekerSavedAlertsTab(),

                // Tab 4: 3-Slot Self-Serve Interview Picker (Lazy-loaded when tab active)
                const _SeekerInterviewsTab(),

                // Tab 5: Received Digital Offers (Lazy-loaded when tab active)
                const _SeekerOffersTab(),
              ],
            ),
          ),
        ],
      );
  }
}

class _SeekerSavedJobsTab extends ConsumerWidget {
  const _SeekerSavedJobsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedAsync = ref.watch(seekerSavedJobsProvider);
    return savedAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (jobs) {
        if (jobs.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.bookmark,
            title: 'No Saved Jobs Yet',
            subtitle: 'Bookmark roles while searching so you can compare compensation and apply when ready.',
            action: FilledButton.icon(
              onPressed: () => context.go('/seeker/search'),
              icon: const Icon(LucideIcons.search, size: 16),
              label: const Text('Browse Open Roles'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: jobs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final job = jobs[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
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
                              Text(job.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text(
                                '${job.companyName} · ${job.cityNames.isEmpty ? "Remote" : job.cityNames.join(", ")} · ${NaukriFormatters.formatExperienceMonths(job.expMinMonths, job.expMaxMonths)}',
                                style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove from Saved',
                          onPressed: () async {
                            final ok = await showNaukriConfirmDialog(
                              context,
                              title: 'Remove Saved Job?',
                              message: 'Remove "${job.title}" at ${job.companyName} from your Saved Jobs list?',
                              confirmLabel: 'Remove',
                              destructive: true,
                              icon: LucideIcons.bookmarkMinus,
                            );
                            if (!ok) return;
                            await ref.read(seekerRepositoryProvider).toggleSaveJob(job.id, true);
                            ref.invalidate(seekerSavedJobsProvider);
                          },
                          icon: const Icon(LucideIcons.bookmarkMinus, color: NaukriColors.coralAccent),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Chip(
                          label: Text(
                            NaukriFormatters.formatSalaryRange(
                              minAmount: job.salaryMin,
                              maxAmount: job.salaryMax,
                              currency: job.salaryCurrency,
                              hideSalary: job.hideSalary,
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        FilledButton.icon(
                          onPressed: () => context.push('/seeker/jobs/${job.id}', extra: job),
                          icon: const Icon(LucideIcons.eye, size: 15),
                          label: const Text('View & Apply'),
                        ),
                      ],
                    ),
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

class _SeekerSavedAlertsTab extends ConsumerWidget {
  const _SeekerSavedAlertsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertsAsync = ref.watch(seekerSavedAlertsProvider);
    return alertsAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (alerts) {
        if (alerts.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.bellRing,
            title: 'No Job Alerts Configured',
            subtitle: 'Tap Save Alert on Job Search to track matching roles daily or weekly automatically.',
            action: FilledButton.icon(
              onPressed: () => context.go('/seeker/search'),
              icon: const Icon(LucideIcons.bellPlus, size: 16),
              label: const Text('Create Search Alert'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: alerts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final alert = alerts[i];
            final id = (alert['id'] as num?)?.toInt();
            final name = alert['name']?.toString() ?? 'Custom Job Alert';
            final q = alert['query_text']?.toString() ?? '';
            final freq = alert['frequency']?.toString() ?? 'daily';
            final filters = Map<String, dynamic>.from(alert['filter_payload'] as Map? ?? const {});
            final city = filters['city']?.toString() ?? '';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: NaukriColors.primaryBlueTint,
                          child: Icon(LucideIcons.bellRing, size: 18, color: NaukriColors.primaryBlue),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              Text(
                                [
                                  if (q.isNotEmpty) 'Keywords: $q',
                                  if (city.isNotEmpty) 'City: $city',
                                  if (q.isEmpty && city.isEmpty) 'All Active Verified Roles',
                                ].join(' · '),
                                style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText),
                              ),
                            ],
                          ),
                        ),
                        Chip(
                          label: Text(freq.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                          backgroundColor: NaukriColors.primaryBlueTint,
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () {
                            final qp = <String, String>{};
                            if (q.isNotEmpty) qp['q'] = q;
                            if (city.isNotEmpty) qp['city'] = city;
                            final uri = Uri(path: '/seeker/search', queryParameters: qp.isEmpty ? null : qp);
                            context.go(uri.toString());
                          },
                          icon: const Icon(LucideIcons.play, size: 14),
                          label: const Text('Run Alert Search'),
                        ),
                        if (id != null)
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await showNaukriConfirmDialog(
                                context,
                                title: 'Delete Job Alert?',
                                message: 'Delete saved job alert "${alert['name'] ?? 'Alert'}"? You will no longer see saved search shortcuts for it.',
                                confirmLabel: 'Delete Alert',
                                destructive: true,
                                icon: LucideIcons.trash2,
                              );
                              if (!ok) return;
                              await ref.read(seekerRepositoryProvider).deleteSavedAlert(id);
                              ref.invalidate(seekerSavedAlertsProvider);
                            },
                            icon: const Icon(LucideIcons.trash2, size: 14, color: NaukriColors.coralAccent),
                            label: const Text('Delete', style: TextStyle(color: NaukriColors.coralAccent)),
                          ),
                      ],
                    ),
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

class _SeekerInterviewsTab extends ConsumerWidget {
  const _SeekerInterviewsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interviewsAsync = ref.watch(seekerInterviewsProvider);
    return interviewsAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (list) {
        if (list.isEmpty) {
          return const NaukriEmptyState(
            icon: LucideIcons.calendar,
            title: 'No Interviews Scheduled Yet',
            subtitle: 'When employers invite you to pick an interview slot, the booking cards will appear here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final iv = list[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.calendar, size: 18, color: NaukriColors.primaryBlue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('${iv.roundTitle} — ${iv.jobTitle}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                        ),
                        Chip(label: Text(iv.status.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 11))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${iv.companyName} · Mode: ${iv.mode.toUpperCase()} · ${iv.meetingLinkOrVenue}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.mutedText)),
                    if (iv.confirmedStartAt != null) ...[
                      const SizedBox(height: 10),
                      Chip(
                        avatar: const Icon(LucideIcons.circleCheck, size: 15, color: NaukriColors.emerald),
                        label: Text('Confirmed: ${DateFormat.yMMMd().add_jm().format(iv.confirmedStartAt!.toLocal())}'),
                        backgroundColor: NaukriColors.emeraldTint,
                      ),
                    ] else if (iv.proposedSlots.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text('Select your preferred interview slot:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(iv.proposedSlots.length, (slotIdx) {
                          final slot = iv.proposedSlots[slotIdx];
                          final start = DateTime.tryParse(slot['start_at']?.toString() ?? '');
                          return OutlinedButton.icon(
                            onPressed: () async {
                              await ref.read(seekerRepositoryProvider).pickInterviewSlot(iv.id, slotIdx);
                              ref.invalidate(seekerInterviewsProvider);
                            },
                            icon: const Icon(LucideIcons.clock, size: 14),
                            label: Text(start != null ? DateFormat.MMMd().add_jm().format(start.toLocal()) : 'Slot ${slotIdx + 1}'),
                          );
                        }),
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

class _SeekerOffersTab extends ConsumerWidget {
  const _SeekerOffersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offersAsync = ref.watch(seekerJobOffersProvider);
    return offersAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (offers) {
        if (offers.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.award,
            title: 'No Official Offers Released Yet',
            subtitle: 'Compare external offers and calculate post-tax take-home pay using the Offer Vault.',
            action: FilledButton.icon(
              onPressed: () => context.go('/seeker/offer-vault'),
              icon: const Icon(LucideIcons.calculator, size: 16),
              label: const Text('Open Offer Vault'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: offers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final o = offers[i];
            final orgName = (o['organizations'] as Map?)?['name']?.toString() ?? 'Employer';
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${o['role_title']} at $orgName', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 6),
                    Text(
                      'Fixed: ${NaukriFormatters.formatSingleCtcInr((o['fixed_ctc'] as num?) ?? 0)} · '
                      'Variable: ${NaukriFormatters.formatSingleCtcInr((o['variable_ctc'] as num?) ?? 0)} · '
                      'Joining Date: ${o['joining_date']}',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Chip(label: Text(o['status'].toString().toUpperCase())),
                        if (o['status'] == 'released') ...[
                          OutlinedButton(
                            onPressed: () async {
                              final ok = await showNaukriConfirmDialog(
                                context,
                                title: 'Decline Official Offer?',
                                message: 'Decline the official offer for "${o['role_title']}" from $orgName? This updates the employer directly.',
                                confirmLabel: 'Decline Offer',
                                destructive: true,
                              );
                              if (!ok) return;
                              await ref.read(seekerRepositoryProvider).respondToJobOffer((o['id'] as num).toInt(), 'declined', 'Declined by candidate');
                              ref.invalidate(seekerJobOffersProvider);
                              ref.invalidate(seekerApplicationsProvider);
                            },
                            child: const Text('Decline'),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                            onPressed: () async {
                              final ok = await showNaukriConfirmDialog(
                                context,
                                title: 'Accept Official Offer?',
                                message: 'Confirm accepting the offer for "${o['role_title']}" from $orgName?',
                                confirmLabel: 'Accept Offer',
                              );
                              if (!ok) return;
                              await ref.read(seekerRepositoryProvider).respondToJobOffer((o['id'] as num).toInt(), 'accepted', 'Offer accepted!');
                              ref.invalidate(seekerJobOffersProvider);
                              ref.invalidate(seekerApplicationsProvider);
                            },
                            child: const Text('Accept Offer'),
                          ),
                        ],
                      ],
                    ),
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

class SeekerInboxPage extends ConsumerWidget {
  const SeekerInboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isSignedIn) {
      return Center(child: FilledButton(onPressed: () => context.go('/auth'), child: const Text('Login to Access NVites & Chat')));
    }

    final nvitesAsync = ref.watch(seekerNvitesProvider);
    final isUltraNarrow = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(1) > 1.3;

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          Material(
            color: NaukriColors.card,
            child: TabBar(
              isScrollable: isUltraNarrow,
              tabAlignment: isUltraNarrow ? TabAlignment.start : TabAlignment.fill,
              labelPadding: EdgeInsets.symmetric(horizontal: isUltraNarrow ? 12 : 4),
              labelColor: NaukriColors.primaryBlue,
              unselectedLabelColor: NaukriColors.slateText,
              tabs: const [
                Tab(text: 'NVites'),
                Tab(text: 'Following'),
                Tab(text: 'Recruiters'),
                Tab(text: 'Messages'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Tab 1: NVites
                nvitesAsync.when(
                  loading: () => const NaukriListSkeleton(),
                  error: (e, _) => Center(child: Text('$e')),
                  data: (nvites) {
                    if (nvites.isEmpty) {
                      return NaukriEmptyState(
                        icon: LucideIcons.mailCheck,
                        title: 'No NVites Yet',
                        subtitle: 'Keep your profile and verified skills updated to attract direct job invitations from recruiters.',
                        action: FilledButton.icon(
                          onPressed: () => context.go('/seeker/search'),
                          icon: const Icon(LucideIcons.search, size: 16),
                          label: const Text('Browse Active Jobs'),
                        ),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: nvites.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final nv = nvites[i];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text('${nv.jobTitle} · ${nv.companyName}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                                    ),
                                    Chip(label: Text(nv.status.toUpperCase(), style: const TextStyle(fontSize: 10.5)), visualDensity: VisualDensity.compact),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(nv.message, style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                                if (nv.status == 'sent' || nv.status == 'opened') ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      FilledButton(
                                        onPressed: () => context.push('/seeker/jobs/${nv.jobId}'),
                                        child: const Text('View & Apply'),
                                      ),
                                      OutlinedButton(
                                        onPressed: () async {
                                          await ref.read(seekerRepositoryProvider).declineNvite(nv.id, 'Not interested');
                                          ref.invalidate(seekerNvitesProvider);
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

                // Tab 2: Following Posts & Jobs Network Feed (Lazy)
                const _FollowingFeedTab(),

                // Tab 3: Discover & Follow Recruiters (Lazy)
                const _DiscoverRecruitersTab(),

                // Tab 4: Real-Time Chat (Lazy)
                const _SeekerChatTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DiscoverRecruitersTab extends ConsumerWidget {
  const _DiscoverRecruitersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(seekerPublicRecruitersProvider).when(
          loading: () => const NaukriListSkeleton(),
          error: (e, _) => Center(child: Text('$e')),
          data: (recs) {
            if (recs.isEmpty) {
              return const NaukriEmptyState(
                icon: LucideIcons.users,
                title: 'No Public Recruiters Yet',
                subtitle: 'Verified talent acquisition leaders and hiring managers will appear here once their public vCards are live.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: recs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final r = recs[i];
                final isF = r.isFollowing;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 22,
                              backgroundColor: NaukriColors.primaryBlueTint,
                              child: Text(r.displayName.isEmpty ? 'R' : r.displayName[0].toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(child: Text(r.displayName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                                      if (r.orgKycStatus == 'verified') ...[
                                        const SizedBox(width: 6),
                                        const Icon(LucideIcons.badgeCheck, size: 15, color: NaukriColors.primaryBlue),
                                      ],
                                    ],
                                  ),
                                  Text('${r.designation} · ${r.orgName}', style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                                  Text('${r.followersCount} Followers · ${r.activeJobsCount} Active Jobs · ${r.postsCount} Posts', style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (r.bio.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(r.bio, style: const TextStyle(fontSize: 12.5)),
                        ],
                        if (r.hiringDomains.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: r.hiringDomains.map((d) => Chip(label: Text(d, style: const TextStyle(fontSize: 11)), visualDensity: VisualDensity.compact)).toList(),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            FilledButton.icon(
                              onPressed: () async {
                                await ref.read(seekerRepositoryProvider).toggleFollowRecruiter(r.userId, isF);
                                ref.invalidate(seekerPublicRecruitersProvider);
                                ref.invalidate(seekerFollowingFeedProvider);
                                ref.invalidate(seekerProfileBundleProvider);
                              },
                              icon: Icon(isF ? LucideIcons.circleCheck : LucideIcons.userPlus, size: 15),
                              label: Text(isF ? 'Following' : 'Follow'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => showRecruiterVCardSheet(context, ref, r.userId),
                              icon: const Icon(LucideIcons.rss, size: 15),
                              label: const Text('View Posts & Jobs'),
                            ),
                          ],
                        ),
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

class _SeekerChatTab extends ConsumerStatefulWidget {
  const _SeekerChatTab();

  @override
  ConsumerState<_SeekerChatTab> createState() => _SeekerChatTabState();
}

class _SeekerChatTabState extends ConsumerState<_SeekerChatTab> {
  ConversationItem? _selectedConv;
  bool _mobileShowThread = false;
  bool _sendingMsg = false;
  final _msgCtrl = TextEditingController();

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(int convId) async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty || _sendingMsg) return;
    setState(() => _sendingMsg = true);
    try {
      await ref.read(seekerRepositoryProvider).sendChatMessage(convId, text);
      if (mounted) _msgCtrl.clear();
    } catch (e) {
      showAppSnackBar('Failed to send message: $e', isError: true);
    } finally {
      if (mounted) setState(() => _sendingMsg = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(authControllerProvider.select((a) => a.profile?.id));
    final convsAsync = ref.watch(seekerConversationsProvider);
    return convsAsync.when(
      loading: () => const NaukriListSkeleton(),
      error: (e, _) => Center(child: Text('$e')),
      data: (convs) {
        if (convs.isEmpty) {
          return NaukriEmptyState(
            icon: LucideIcons.messageSquare,
            title: 'No Active Recruiter Chats',
            subtitle: 'Use Connect Recruiter on any active job mandate to open an anti-scam protected thread.',
            action: OutlinedButton.icon(
              onPressed: () => context.go('/seeker/search'),
              icon: const Icon(LucideIcons.search, size: 16),
              label: const Text('Find Jobs'),
            ),
          );
        }
        _selectedConv ??= convs.first;
        final isMobile = Breakpoints.isMobile(context);
        final threadPane = _selectedConv == null
            ? const SizedBox.shrink()
            : Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    color: NaukriColors.card,
                    child: Row(
                      children: [
                        if (isMobile)
                          IconButton(
                            onPressed: () => setState(() => _mobileShowThread = false),
                            icon: const Icon(Icons.arrow_back),
                          ),
                        const Icon(LucideIcons.shieldCheck, size: 16, color: NaukriColors.emerald),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_selectedConv!.orgName} · ${_selectedConv!.jobTitle}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Text('Anti-Scam', style: TextStyle(fontSize: 11, color: NaukriColors.emerald)),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: StreamBuilder<List<ChatMessageItem>>(
                      stream: ref.read(seekerRepositoryProvider).streamMessages(_selectedConv!.id),
                      builder: (_, snap) {
                        if (snap.hasError) {
                          return Center(child: Text('Could not load chat messages: ${snap.error}'));
                        }
                        final msgs = snap.data ?? const [];
                        return ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: msgs.length,
                          itemBuilder: (_, idx) {
                            final m = msgs[idx];
                            final mine = m.senderId == uid;
                            return Align(
                              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                constraints: const BoxConstraints(maxWidth: 420),
                                decoration: BoxDecoration(
                                  color: m.hasScamWarning
                                      ? NaukriColors.roseTint
                                      : (mine ? NaukriColors.primaryBlue : NaukriColors.card),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: m.hasScamWarning ? NaukriColors.rose : NaukriColors.hairline),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (m.hasScamWarning)
                                      const Padding(
                                        padding: EdgeInsets.only(bottom: 4),
                                        child: Text('⚠ SCAM ALERT: Never pay registration or UPI fees!', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: NaukriColors.rose)),
                                      ),
                                    Text(
                                      m.body,
                                      style: TextStyle(color: mine && !m.hasScamWarning ? Colors.white : NaukriColors.navyInk),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            decoration: const InputDecoration(hintText: 'Write a message...'),
                            onSubmitted: (_) => _sendMessage(_selectedConv!.id),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: _sendingMsg ? null : () => _sendMessage(_selectedConv!.id),
                          icon: const Icon(LucideIcons.send, size: 15),
                          label: Text(_sendingMsg ? '...' : 'Send'),
                        ),
                      ],
                    ),
                  ),
                ],
              );

        final listPane = ListView.separated(
          itemCount: convs.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final c = convs[i];
            return ListTile(
              selected: !isMobile && _selectedConv?.id == c.id,
              selectedTileColor: NaukriColors.primaryBlueTint,
              title: Text(c.orgName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              subtitle: Text(c.lastMessagePreview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              trailing: isMobile ? const Icon(LucideIcons.chevronRight, size: 16) : null,
              onTap: () => setState(() {
                _selectedConv = c;
                _mobileShowThread = true;
              }),
            );
          },
        );

        if (isMobile) {
          return _mobileShowThread ? threadPane : listPane;
        }

        return Row(
          children: [
            SizedBox(width: Breakpoints.isTablet(context) ? 240 : 290, child: listPane),
            const VerticalDivider(width: 1),
            Expanded(child: threadPane),
          ],
        );
      },
    );
  }
}

class _FollowingFeedTab extends ConsumerStatefulWidget {
  const _FollowingFeedTab();

  @override
  ConsumerState<_FollowingFeedTab> createState() => _FollowingFeedTabState();
}

class _FollowingFeedTabState extends ConsumerState<_FollowingFeedTab> {
  String _view = 'posts'; // posts | jobs | discover

  @override
  Widget build(BuildContext context) {
    final asyncFeed = ref.watch(seekerFollowingFeedProvider);

    return asyncFeed.when(
      loading: () => const NaukriJobListSkeleton(),
      error: (e, _) => Center(child: Text('Error loading feed: $e')),
      data: (data) {
        final followedOrgs = List<OrganizationSummary>.from(data['followed_orgs'] as List? ?? const []);
        final followedRecruiters = List<OrgMemberItem>.from(data['followed_recruiters'] as List? ?? const []);
        final followingPosts = List<FeedPostItem>.from(data['following_posts'] as List? ?? const []);
        final followingJobs = List<JobPosting>.from(data['following_jobs'] as List? ?? const []);
        final discoverPosts = List<FeedPostItem>.from(data['discover_posts'] as List? ?? const []);

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(seekerFollowingFeedProvider),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Followed Entities Bar
              Text(
                'Following Network (${followedOrgs.length} Companies · ${followedRecruiters.length} Recruiters)',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(height: 8),
              if (followedOrgs.isEmpty && followedRecruiters.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('You are not following any companies or recruiters yet. Browse Discover Posts below or open Companies Directory to follow teams!'),
                  ),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...followedOrgs.map((o) => InputChip(
                          avatar: const Icon(LucideIcons.building2, size: 14, color: NaukriColors.primaryBlue),
                          label: Text(o.name),
                          onPressed: () => context.go('/seeker/companies?orgId=${o.id}'),
                          onDeleted: () async {
                            final ok = await showNaukriConfirmDialog(
                              context,
                              title: 'Unfollow Company?',
                              message: 'Unfollow ${o.name}? You will stop seeing their updates in Following Feed.',
                              confirmLabel: 'Unfollow',
                              destructive: true,
                            );
                            if (!ok) return;
                            await ref.read(seekerRepositoryProvider).toggleFollowOrg(o.id, true);
                            ref.invalidate(seekerFollowingFeedProvider);
                            ref.invalidate(seekerProfileBundleProvider);
                          },
                        )),
                    ...followedRecruiters.map((r) => InputChip(
                          avatar: const Icon(LucideIcons.userCheck, size: 14, color: NaukriColors.emerald),
                          label: Text('${r.displayName} · ${r.orgName}'),
                          onPressed: () => showRecruiterVCardSheet(context, ref, r.userId),
                          onDeleted: () async {
                            final ok = await showNaukriConfirmDialog(
                              context,
                              title: 'Unfollow Recruiter?',
                              message: 'Unfollow ${r.displayName} (${r.orgName})?',
                              confirmLabel: 'Unfollow',
                              destructive: true,
                            );
                            if (!ok) return;
                            await ref.read(seekerRepositoryProvider).toggleFollowRecruiter(r.userId, true);
                            ref.invalidate(seekerFollowingFeedProvider);
                            ref.invalidate(seekerPublicRecruitersProvider);
                            ref.invalidate(seekerProfileBundleProvider);
                          },
                        )),
                  ],
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(label: Text('Following Posts (${followingPosts.length})'), selected: _view == 'posts', onSelected: (_) => setState(() => _view = 'posts')),
                  ChoiceChip(label: Text('Following Jobs (${followingJobs.length})'), selected: _view == 'jobs', onSelected: (_) => setState(() => _view = 'jobs')),
                  ChoiceChip(label: Text('Discover Feed (${discoverPosts.length})'), selected: _view == 'discover', onSelected: (_) => setState(() => _view = 'discover')),
                ],
              ),
              const SizedBox(height: 14),
              if (_view == 'jobs')
                if (followingJobs.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(18), child: Text('No active jobs from your followed companies or recruiters yet.')))
                else
                  ...followingJobs.map((j) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: NaukriJobCard(job: j, onTap: () => context.go('/seeker/jobs/${j.id}', extra: j)),
                      ))
              else
                Builder(
                  builder: (_) {
                    final list = _view == 'posts' ? followingPosts : discoverPosts;
                    if (list.isEmpty) {
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              Text(_view == 'posts' ? 'No posts from your followed companies/recruiters yet.' : 'No public hiring posts published yet.'),
                              if (_view == 'posts' && discoverPosts.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                OutlinedButton(onPressed: () => setState(() => _view = 'discover'), child: const Text('Browse Discover Feed')),
                              ],
                            ],
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: list
                          .map(
                            (p) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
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
                                  ref.invalidate(seekerPublicRecruitersProvider);
                                },
                                onFollowOrgToggle: () async {
                                  await ref.read(seekerRepositoryProvider).toggleFollowOrg(p.organizationId, p.isFollowingOrg);
                                  ref.invalidate(seekerFollowingFeedProvider);
                                },
                                onOpenAuthor: () => showRecruiterVCardSheet(context, ref, p.authorId),
                                onOpenOrg: () => context.go('/seeker/companies?orgId=${p.organizationId}'),
                                onOpenJob: p.jobId == null ? null : () => context.go('/seeker/jobs/${p.jobId}'),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
