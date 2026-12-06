import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/social_feed_widgets.dart';
import '../providers/seeker_providers.dart';

class JobDetailPage extends ConsumerStatefulWidget {
  const JobDetailPage({super.key, required this.jobId, this.initialJob});

  final int jobId;
  final JobPosting? initialJob;

  @override
  ConsumerState<JobDetailPage> createState() => _JobDetailPageState();
}

class _JobDetailPageState extends ConsumerState<JobDetailPage> {
  JobPosting? _job;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _job = widget.initialJob ??
        ref.read(seekerDashboardJobsProvider).value?.where((j) => j.id == widget.jobId).firstOrNull ??
        ref.read(jobSearchCacheProvider).where((j) => j.id == widget.jobId).firstOrNull ??
        ref.read(seekerSavedJobsProvider).value?.where((j) => j.id == widget.jobId).firstOrNull;
    _loading = _job == null;
    if (_job == null) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final row = await ref
          .read(supabaseClientProvider)
          .from('jobs')
          .select('*, organizations(*)')
          .eq('id', widget.jobId)
          .maybeSingle();
      if (mounted) {
        setState(() {
          if (row != null) _job = JobPosting.fromMap(row);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading job: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _job == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_job == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Job Not Found')),
        body: const Center(child: Text('This job posting is unavailable or closed.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/seeker/search');
            }
          },
        ),
        title: Text(_job!.companyName),
        actions: [
          IconButton(
            tooltip: 'Share Job',
            onPressed: () => SharePlus.instance.share(ShareParams(text: '${_job!.title} at ${_job!.companyName} on Naukri Next')),
            icon: const Icon(LucideIcons.externalLink, size: 19),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: JobDetailPanel(
              job: _job!,
              onJobUpdated: (updated) => setState(() => _job = updated),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reusable Job Detail Inspector used on Mobile Detail Page AND Desktop Split Pane
class JobDetailPanel extends ConsumerStatefulWidget {
  const JobDetailPanel({
    super.key,
    required this.job,
    this.onJobUpdated,
  });

  final JobPosting job;
  final void Function(JobPosting updated)? onJobUpdated;

  @override
  ConsumerState<JobDetailPanel> createState() => _JobDetailPanelState();
}

class _JobDetailPanelState extends ConsumerState<JobDetailPanel> {
  Map<String, dynamic>? _atsResult;
  bool _analyzingAts = false;
  bool _isFollowingOrg = false;
  bool _isFollowingRecruiter = false;

  @override
  void didUpdateWidget(covariant JobDetailPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.job.id != widget.job.id) {
      _atsResult = null;
      _checkFollowStatus();
    }
  }

  @override
  void initState() {
    super.initState();
    _checkFollowStatus();
  }

  Future<void> _checkFollowStatus() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) return;
    try {
      final client = ref.read(supabaseClientProvider);
      final uid = auth.profile!.id;
      final results = await Future.wait<dynamic>([
        client.from('org_followers').select().eq('organization_id', widget.job.organizationId).eq('user_id', uid).maybeSingle(),
        if (widget.job.postedBy != null)
          client.from('recruiter_followers').select().eq('recruiter_user_id', widget.job.postedBy!).eq('candidate_id', uid).maybeSingle()
        else
          Future.value(null),
      ]);
      if (mounted) {
        setState(() {
          _isFollowingOrg = results[0] != null;
          _isFollowingRecruiter = results[1] != null;
        });
      }
    } catch (_) {}
  }

  Future<void> _runAtsMatch() async {
    if (!ref.read(authControllerProvider).isSignedIn) {
      context.go('/auth');
      return;
    }
    setState(() => _analyzingAts = true);
    try {
      final bundle = ref.read(seekerProfileBundleProvider).value;
      final defaultResId = bundle?.resumes.firstOrNull?.id;
      final res = await ref.read(seekerRepositoryProvider).analyzeAtsMatch(
            widget.job.id,
            resumeId: defaultResId,
          );
      if (mounted) setState(() => _atsResult = res);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('ATS Analyzer error: $e')));
      }
    } finally {
      if (mounted) setState(() => _analyzingAts = false);
    }
  }

  Future<void> _openApplyDialog() async {
    final auth = ref.read(authControllerProvider);
    if (!auth.isSignedIn) {
      context.go('/auth');
      return;
    }

    final repo = ref.read(seekerRepositoryProvider);
    final questions = await repo.fetchScreeningQuestions(widget.job.id);
    final bundle = ref.read(seekerProfileBundleProvider).value;
    final resumes = bundle?.resumes ?? const [];
    int? selectedResumeId = resumes.isNotEmpty ? resumes.first.id : null;
    bool usePriority = false;
    bool submitting = false;
    final coverCtrl = TextEditingController();
    final Map<int, String> answers = {for (final q in questions) q.id: q.options.isNotEmpty ? q.options.first : ''};

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            title: Text('Apply to ${widget.job.title}'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(widget.job.companyName, style: const TextStyle(color: NaukriColors.mutedText)),
                    const SizedBox(height: 14),
                    if (resumes.isNotEmpty) ...[
                      NaukriSelectField<int>(
                        label: 'Select Resume from Vault',
                        value: selectedResumeId,
                        options: resumes
                            .map((r) => NaukriSelectOption<int>(
                                  value: r.id,
                                  label: '${r.title} (${r.fileName})',
                                  icon: LucideIcons.fileText,
                                ))
                            .toList(),
                        onChanged: (v) => setModalState(() => selectedResumeId = v),
                      ),
                      const SizedBox(height: 12),
                    ] else
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(color: NaukriColors.amberTint, borderRadius: BorderRadius.circular(10)),
                        child: const Text('Tip: Upload a Resume in My Profile for higher recruiter shortlist rates.', style: TextStyle(fontSize: 12)),
                      ),
                    if ((bundle?.profile.priorityCredits ?? 0) > 0)
                      SwitchListTile(
                        value: usePriority,
                        onChanged: (v) => setModalState(() => usePriority = v),
                        title: const Text('Apply as Priority Applicant (FastForward)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        subtitle: Text('Pins your application at the top of ATS (${bundle?.profile.priorityCredits} credits left)', style: const TextStyle(fontSize: 11.5)),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ...questions.map((q) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                q.questionText + (q.isKnockout ? ' *' : ''),
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                              ),
                              const SizedBox(height: 6),
                              if (q.questionType == 'multi_choice' && q.options.isNotEmpty)
                                Wrap(
                                  spacing: 8,
                                  children: q.options.map((opt) {
                                    final selectedSet = (answers[q.id] ?? '').split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
                                    return FilterChip(
                                      label: Text(opt),
                                      selected: selectedSet.contains(opt),
                                      onSelected: (checked) => setModalState(() {
                                        if (checked) {
                                          selectedSet.add(opt);
                                        } else {
                                          selectedSet.remove(opt);
                                        }
                                        answers[q.id] = selectedSet.join(', ');
                                      }),
                                    );
                                  }).toList(),
                                )
                              else if (q.questionType == 'yes_no' || q.options.isNotEmpty)
                                Wrap(
                                  spacing: 8,
                                  children: (q.options.isNotEmpty ? q.options : ['Yes', 'No']).map((opt) {
                                    return ChoiceChip(
                                      label: Text(opt),
                                      selected: answers[q.id] == opt,
                                      onSelected: (_) => setModalState(() => answers[q.id] = opt),
                                    );
                                  }).toList(),
                                )
                              else
                                TextField(
                                  keyboardType: q.questionType == 'numeric' ? TextInputType.number : TextInputType.text,
                                  onChanged: (val) => answers[q.id] = val,
                                  decoration: InputDecoration(
                                    hintText: q.questionType == 'numeric' ? 'Enter numeric value' : 'Your answer',
                                  ),
                                ),
                            ],
                          ),
                        )),
                    TextField(
                      controller: coverCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Short Note to Hiring Team (Optional)',
                        hintText: 'Highlight notice buyout availability or top matching projects...',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        setModalState(() => submitting = true);
                        try {
                          final formattedAnswers = answers.entries
                              .map((e) => {'question_id': e.key, 'answer': e.value})
                              .toList();
                          await repo.submitJobApplication(
                            jobId: widget.job.id,
                            resumeId: selectedResumeId,
                            coverNote: coverCtrl.text.trim(),
                            screeningAnswers: formattedAnswers,
                            usePriority: usePriority,
                          );
                          ref.invalidate(seekerApplicationsProvider);
                          ref.invalidate(seekerDashboardJobsProvider);
                          ref.invalidate(seekerProfileBundleProvider);
                          widget.onJobUpdated?.call(
                            widget.job.copyWith(hasApplied: true, applicantsCount: widget.job.applicantsCount + 1),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Application submitted! Track live progress in Applications.')),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: NaukriColors.rose));
                          }
                        }
                      },
                child: const Text('Submit Application'),
              ),
            ],
          );
        },
      ),
    );
    coverCtrl.dispose();
  }

  Future<void> _openRecruiterConnectModal() async {
    if (!ref.read(authControllerProvider).isSignedIn) {
      context.go('/auth');
      return;
    }
    if (widget.job.postedBy == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Direct recruiter profile is private for this mandate.')));
      return;
    }
    final msgCtrl = TextEditingController(
      text: 'Hi, I applied for ${widget.job.title} and my experience aligns strongly with your must-have stack.',
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recruiter Connection (FastForward)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Send a direct message straight to the hiring recruiter’s inbox (uses 1 Recruiter Connect credit).', style: TextStyle(fontSize: 12.5)),
            const SizedBox(height: 12),
            TextField(controller: msgCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Introductory Pitch')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await ref.read(seekerRepositoryProvider).connectWithRecruiter(
                      orgId: widget.job.organizationId,
                      recruiterId: widget.job.postedBy!,
                      jobId: widget.job.id,
                      message: msgCtrl.text.trim(),
                    );
                ref.invalidate(seekerConversationsProvider);
                ref.invalidate(seekerProfileBundleProvider);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) context.go('/seeker/inbox');
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
              }
            },
            child: const Text('Send Direct Message'),
          ),
        ],
      ),
    );
    msgCtrl.dispose();
  }

  Future<void> _openFraudReportDialog() async {
    if (!ref.read(authControllerProvider).isSignedIn) {
      context.go('/auth');
      return;
    }
    String reason = 'Asking for registration/security fee';
    final detailCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Report Suspicious Job (Anti-Scam Shield)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Reason for Report',
                value: reason,
                options: const [
                  'Asking for registration/security fee',
                  'Fake consultancy pretending to be direct employer',
                  'Misleading salary or role description',
                  'Ghost job / Unresponsive employer',
                ].map((e) => NaukriSelectOption(value: e, label: e)).toList(),
                onChanged: (v) => setS(() => reason = v ?? reason),
              ),
              const SizedBox(height: 12),
              TextField(controller: detailCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Additional Details')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: NaukriColors.rose),
              onPressed: () async {
                await ref.read(seekerRepositoryProvider).reportFraud(
                      targetType: 'job',
                      targetId: widget.job.id.toString(),
                      reason: reason,
                      details: detailCtrl.text.trim(),
                    );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report logged for Trust & Safety review.')));
                }
              },
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
    detailCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title & Trust Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(j.title, style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          InkWell(
                            onTap: () => context.go('/seeker/companies?orgId=${j.organizationId}'),
                            child: Text(
                              j.companyName,
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                            ),
                          ),
                          if (j.isVerifiedOrg)
                            const Chip(
                              avatar: Icon(LucideIcons.shieldCheck, size: 14, color: NaukriColors.emerald),
                              label: Text('KYC Verified · Zero Fee', style: TextStyle(fontSize: 11, color: NaukriColors.emerald, fontWeight: FontWeight.w700)),
                              backgroundColor: NaukriColors.emeraldTint,
                              visualDensity: VisualDensity.compact,
                            ),
                          if (j.companyRating > 0)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF59E0B)),
                                Flexible(
                                  child: Text(' ${j.companyRating.toStringAsFixed(1)} (${j.companyReviewsCount} reviews)', style: const TextStyle(fontSize: 12.5)),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Report Fraud / Ghost Job',
                  onPressed: _openFraudReportDialog,
                  icon: const Icon(LucideIcons.flag, size: 18, color: NaukriColors.mutedText),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Highlights Box (Clean Soft Surface without inner border clutter)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: const Color(0xFFF7F9FC), borderRadius: BorderRadius.circular(14)),
              child: Wrap(
                spacing: 22,
                runSpacing: 14,
                children: [
                  _DetailHighlight(LucideIcons.briefcase, 'Experience', NaukriFormatters.formatExperienceMonths(j.expMinMonths, j.expMaxMonths)),
                  _DetailHighlight(LucideIcons.indianRupee, 'Compensation', NaukriFormatters.formatSalaryRange(minAmount: j.salaryMin, maxAmount: j.salaryMax, currency: j.salaryCurrency, hideSalary: j.hideSalary)),
                  _DetailHighlight(LucideIcons.mapPin, 'Location', '${j.cityNames.join(", ")} (${j.workMode.toUpperCase()})'),
                  _DetailHighlight(LucideIcons.users, 'Openings / Applies', '${j.openingsCount} Pos · ${j.applicantsCount} Applicants'),
                  _DetailHighlight(LucideIcons.clock, 'Notice / Employment', 'Max ${j.noticePeriodMaxDays}d Notice${j.buyoutSupported ? " · Buyout OK" : ""} · ${j.employmentType.replaceAll('_', ' ').toUpperCase()}'),
                  _DetailHighlight(LucideIcons.activity, 'Hiring Pulse', 'Avg reply ${j.avgResponseHours.round()}h (${j.responseRatePct.round()}% rate)'),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Primary Action Row
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                j.hasApplied
                    ? FilledButton.icon(
                        onPressed: () => context.go('/seeker/applications'),
                        style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
                        icon: const Icon(LucideIcons.circleCheck, size: 16),
                        label: const Text('Applied · Track Status'),
                      )
                    : FilledButton.icon(
                        onPressed: _openApplyDialog,
                        icon: const Icon(LucideIcons.send, size: 16),
                        label: const Text('Apply Now'),
                      ),
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final next = await ref.read(seekerRepositoryProvider).toggleSaveJob(j.id, j.isSaved);
                      widget.onJobUpdated?.call(j.copyWith(isSaved: next));
                      ref.invalidate(seekerSavedJobsProvider);
                    } catch (e) {
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                    }
                  },
                  icon: Icon(j.isSaved ? Icons.bookmark_rounded : LucideIcons.bookmark, size: 16),
                  label: Text(j.isSaved ? 'Saved' : 'Save Job'),
                ),
                OutlinedButton.icon(
                  onPressed: _analyzingAts ? null : _runAtsMatch,
                  icon: const Icon(LucideIcons.sparkles, size: 16),
                  label: Text(_analyzingAts ? 'Scoring...' : 'AI ATS Resume Diff'),
                ),
                if (j.postedBy != null)
                  OutlinedButton.icon(
                    onPressed: _openRecruiterConnectModal,
                    icon: const Icon(LucideIcons.messageSquare, size: 16),
                    label: const Text('Connect Recruiter'),
                  ),
                if (j.externalApplyUrl != null && j.externalApplyUrl!.trim().isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () {
                      final uri = Uri.tryParse(j.externalApplyUrl!.trim());
                      if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
                    },
                    icon: const Icon(LucideIcons.externalLink, size: 15),
                    label: const Text('Company Career Site'),
                  ),
              ],
            ),

            // AI ATS Match Diff Panel (when invoked)
            if (_atsResult != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: NaukriColors.primaryBlueTint.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NaukriColors.primaryBlue.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.sparkles, size: 18, color: NaukriColors.primaryBlue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'ATS Match Score: ${_atsResult!['ats_score']}%  (${_atsResult!['experience_fit']})',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: NaukriColors.navyInk),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Analyzed against: ${_atsResult!['resume_source'] ?? "Profile"} (${_atsResult!['resume_word_count'] ?? 0} words)',
                      style: const TextStyle(fontSize: 11.5, color: NaukriColors.slateText),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ...List<String>.from(_atsResult!['matched_must_have'] ?? const []).map((s) => Chip(
                              avatar: const Icon(LucideIcons.circleCheck, size: 13, color: NaukriColors.emerald),
                              label: Text(s, style: const TextStyle(fontSize: 11.5, color: NaukriColors.emerald)),
                              backgroundColor: NaukriColors.emeraldTint,
                              visualDensity: VisualDensity.compact,
                            )),
                        ...List<String>.from(_atsResult!['missing_must_have'] ?? const []).map((s) => Chip(
                              avatar: const Icon(LucideIcons.shieldAlert, size: 13, color: NaukriColors.rose),
                              label: Text('Missing: $s', style: const TextStyle(fontSize: 11.5, color: NaukriColors.rose)),
                              backgroundColor: NaukriColors.roseTint,
                              visualDensity: VisualDensity.compact,
                            )),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...List<String>.from(_atsResult!['suggestions'] ?? const []).map(
                      (tip) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('• $tip', style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),

            // Job Description & Responsibilities
            const Text('Job Description', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
            const SizedBox(height: 6),
            Text(j.descriptionMd, style: Theme.of(context).textTheme.bodyLarge),
            if (j.responsibilitiesMd.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Key Responsibilities', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
              const SizedBox(height: 6),
              Text(j.responsibilitiesMd, style: Theme.of(context).textTheme.bodyLarge),
            ],

            const SizedBox(height: 18),
            const Text('Key Skills Required', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...j.mustHaveSkills.map((s) => Chip(
                      label: Text('★ $s (Must-Have)', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: NaukriColors.primaryBlue)),
                      backgroundColor: NaukriColors.primaryBlueTint,
                    )),
                ...j.goodToHaveSkills.map((s) => Chip(label: Text(s, style: const TextStyle(fontSize: 12)))),
              ],
            ),

            if (j.educationReqs.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('Education Qualifications', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: j.educationReqs.map((ed) => Chip(label: Text(ed, style: const TextStyle(fontSize: 12)))).toList(),
              ),
            ],

            const SizedBox(height: 16),
            const Text('Role Logistics & Preferences', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(avatar: const Icon(LucideIcons.clock, size: 14), label: Text('Shift: ${j.workShift}', style: const TextStyle(fontSize: 12))),
                if (j.applicationDeadline != null)
                  Chip(
                    avatar: const Icon(LucideIcons.calendar, size: 14, color: NaukriColors.coralAccent),
                    label: Text('Apply by: ${j.applicationDeadline!.toIso8601String().split('T').first}', style: const TextStyle(fontSize: 12)),
                  ),
                if (j.relocationAssistance)
                  const Chip(avatar: Icon(LucideIcons.plane, size: 14, color: NaukriColors.emerald), label: Text('Relocation Assistance', style: TextStyle(fontSize: 12))),
                if (j.visaSponsored)
                  const Chip(avatar: Icon(LucideIcons.globe, size: 14, color: NaukriColors.primaryBlue), label: Text('Visa Sponsored', style: TextStyle(fontSize: 12))),
                if (j.premierInstitutesOnly)
                  const Chip(avatar: Icon(LucideIcons.graduationCap, size: 14, color: NaukriColors.purple), label: Text('Premier Institutes Preferred', style: TextStyle(fontSize: 12))),
                if (j.graduationYearMin != null || j.graduationYearMax != null)
                  Chip(label: Text('Batch: ${j.graduationYearMin ?? "Any"}–${j.graduationYearMax ?? "Present"}', style: const TextStyle(fontSize: 12))),
              ],
            ),

            if (j.walkinDetails.isNotEmpty) ...[
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: NaukriColors.amberTint.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: NaukriColors.amber.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Walk-In Drive Schedule & Venue', style: TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                    const SizedBox(height: 6),
                    if ((j.walkinDetails['venue']?.toString() ?? '').isNotEmpty)
                      Text('Venue: ${j.walkinDetails['venue']}'),
                    if ((j.walkinDetails['schedule']?.toString() ?? '').isNotEmpty)
                      Text('Date & Time: ${j.walkinDetails['schedule']}'),
                    if ((j.walkinDetails['contact']?.toString() ?? '').isNotEmpty)
                      Text('Contact: ${j.walkinDetails['contact']}'),
                    if ((j.walkinDetails['docs']?.toString() ?? '').isNotEmpty)
                      Text('Carry: ${j.walkinDetails['docs']}'),
                  ],
                ),
              ),
            ],

            if (j.perks.isNotEmpty) ...[
              const SizedBox(height: 18),
              const Text('Perks & Benefits', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: j.perks.map((p) => Chip(label: Text(p, style: const TextStyle(fontSize: 12)), backgroundColor: NaukriColors.emeraldTint)).toList(),
              ),
            ],

            if (j.diversityTags.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text('Diversity & Inclusion Commitment', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: j.diversityTags.map((d) => Chip(label: Text(d, style: const TextStyle(fontSize: 12, color: NaukriColors.purple)), backgroundColor: NaukriColors.purpleTint)).toList(),
              ),
            ],

            const SizedBox(height: 22),
            // Follow Company & Follow Recruiter bar
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFFF7F9FC), borderRadius: BorderRadius.circular(14)),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(j.companyName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${j.industryName} · ${j.departmentName}', style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final auth = ref.read(authControllerProvider);
                          if (!auth.isSignedIn) {
                            context.go('/auth');
                            return;
                          }
                          final client = ref.read(supabaseClientProvider);
                          if (_isFollowingOrg) {
                            await client.from('org_followers').delete().eq('organization_id', j.organizationId).eq('user_id', auth.profile!.id);
                          } else {
                            await client.from('org_followers').upsert({'organization_id': j.organizationId, 'user_id': auth.profile!.id});
                          }
                          ref.invalidate(seekerFollowingFeedProvider);
                          ref.invalidate(seekerCompanyDetailsProvider(j.organizationId));
                          ref.invalidate(seekerProfileBundleProvider);
                          setState(() => _isFollowingOrg = !_isFollowingOrg);
                        },
                        icon: Icon(_isFollowingOrg ? LucideIcons.circleCheck : LucideIcons.plus, size: 15),
                        label: Text(_isFollowingOrg ? 'Following Co.' : 'Follow Co.'),
                      ),
                      if (j.postedBy != null) ...[
                        TextButton.icon(
                          onPressed: () => showRecruiterVCardSheet(context, ref, j.postedBy!),
                          icon: const Icon(LucideIcons.externalLink, size: 15),
                          label: const Text('Recruiter Profile'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final auth = ref.read(authControllerProvider);
                            if (!auth.isSignedIn) {
                              context.go('/auth');
                              return;
                            }
                            await ref.read(seekerRepositoryProvider).toggleFollowRecruiter(j.postedBy!, _isFollowingRecruiter);
                            ref.invalidate(seekerFollowingFeedProvider);
                            ref.invalidate(seekerPublicRecruitersProvider);
                            ref.invalidate(seekerFollowedRecruitersProvider);
                            ref.invalidate(seekerProfileBundleProvider);
                            setState(() => _isFollowingRecruiter = !_isFollowingRecruiter);
                          },
                          icon: Icon(_isFollowingRecruiter ? LucideIcons.circleCheck : LucideIcons.user, size: 15),
                          label: Text(_isFollowingRecruiter ? 'Following HR' : 'Follow HR'),
                        ),
                      ],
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
}

class _DetailHighlight extends StatelessWidget {
  const _DetailHighlight(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: NaukriColors.primaryBlue),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
              const SizedBox(height: 2),
              Text(
                value,
                softWrap: true,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
