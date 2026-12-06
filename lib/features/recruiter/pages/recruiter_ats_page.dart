import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class RecruiterAtsPage extends ConsumerStatefulWidget {
  const RecruiterAtsPage({super.key, this.initialJobId});

  final int? initialJobId;

  @override
  ConsumerState<RecruiterAtsPage> createState() => _RecruiterAtsPageState();
}

class _RecruiterAtsPageState extends ConsumerState<RecruiterAtsPage> {
  static const List<String> _stages = [
    'applied',
    'shortlisted',
    'tech_round',
    'hr_round',
    'offered',
    'hired',
    'rejected',
  ];

  int? _selectedJobId;
  String _stageFilter = 'all';
  bool _kanbanMode = true;
  bool _loadingApps = false;
  List<JobApplicationItem> _applications = const [];
  JobApplicationItem? _selectedApp;
  List<Map<String, dynamic>> _notes = const [];
  final TextEditingController _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedJobId = widget.initialJobId;
    final cachedJobs = ref.read(recruiterOrgJobsProvider).value;
    if (cachedJobs != null && cachedJobs.isNotEmpty) {
      final chosen = _selectedJobId != null && cachedJobs.any((j) => j.id == _selectedJobId)
          ? _selectedJobId!
          : cachedJobs.first.id;
      _selectedJobId = chosen;
      final cachedApps = ref.read(recruiterJobApplicationsProvider(chosen)).value;
      if (cachedApps != null) {
        _applications = cachedApps;
        _selectedApp = cachedApps.firstOrNull;
      }
    }
    Future.microtask(_bootstrapJobSelection);
  }

  @override
  void didUpdateWidget(covariant RecruiterAtsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialJobId != null && widget.initialJobId != oldWidget.initialJobId && widget.initialJobId != _selectedJobId) {
      setState(() => _selectedJobId = widget.initialJobId);
      Future.microtask(() => _loadApplications(widget.initialJobId!));
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrapJobSelection() async {
    final jobs = await ref.read(recruiterOrgJobsProvider.future);
    if (!mounted || jobs.isEmpty) return;
    final chosen = _selectedJobId != null && jobs.any((j) => j.id == _selectedJobId)
        ? _selectedJobId!
        : jobs.first.id;
    if (_selectedJobId != chosen) {
      final cachedApps = ref.read(recruiterJobApplicationsProvider(chosen)).value;
      setState(() {
        _selectedJobId = chosen;
        if (cachedApps != null) {
          _applications = cachedApps;
          _selectedApp = cachedApps.firstOrNull;
        }
      });
    }
    await _loadApplications(chosen);
  }

  Future<void> _loadApplications(int jobId, {bool forceRefresh = false}) async {
    if (_applications.isEmpty) {
      setState(() => _loadingApps = true);
    }
    try {
      if (forceRefresh) {
        ref.invalidate(recruiterJobApplicationsProvider(jobId));
      }
      final rows = await ref.read(recruiterJobApplicationsProvider(jobId).future);
      if (!mounted) return;
      JobApplicationItem? nextSel = _selectedApp != null
          ? rows.where((a) => a.id == _selectedApp!.id).firstOrNull
          : rows.firstOrNull;
      nextSel ??= rows.firstOrNull;
      setState(() {
        _applications = rows;
        _selectedApp = nextSel;
        _loadingApps = false;
      });
      if (nextSel != null) {
        _loadNotes(nextSel.id);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingApps = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to load pipeline: $e')));
      }
    }
  }

  Future<void> _loadNotes(int applicationId) async {
    try {
      final rows = await ref.read(recruiterRepositoryProvider).fetchInternalNotes(applicationId);
      if (mounted) setState(() => _notes = rows);
    } catch (_) {}
  }

  Future<void> _transitionStage(JobApplicationItem app, String toStage, {String? rejectionCode, String? rejectionNote}) async {
    try {
      await ref.read(recruiterRepositoryProvider).transitionStage(
            applicationId: app.id,
            toStage: toStage,
            note: 'Updated via RMS ATS Board',
            rejectionCode: rejectionCode,
            rejectionNote: rejectionNote,
          );
      if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${app.candidateName} moved to ${toStage.replaceAll('_', ' ').toUpperCase()}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Stage change failed: $e')));
      }
    }
  }

  Future<void> _openRejectDialog(JobApplicationItem app) async {
    String code = 'skills_mismatch';
    final noteCtrl = TextEditingController();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Constructive Candidate Rejection'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Naukri Next sends respectful structured feedback to protect employer brand & candidate NPS.',
                style: TextStyle(fontSize: 12.5, color: NaukriColors.slateText),
              ),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Primary Reason',
                value: code,
                options: const [
                  NaukriSelectOption(value: 'skills_mismatch', label: 'Core Skill Stack Mismatch'),
                  NaukriSelectOption(value: 'notice_period', label: 'Notice Period Exceeds Urgency'),
                  NaukriSelectOption(value: 'budget_band', label: 'Expected CTC Outside Band'),
                  NaukriSelectOption(value: 'interview_feedback', label: 'Technical Round Assessment'),
                  NaukriSelectOption(value: 'role_filled', label: 'Position Closed / Filled'),
                ],
                onChanged: (v) => setLocal(() => code = v ?? 'skills_mismatch'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Helpful Feedback Note (visible to candidate)',
                  hintText: 'e.g., Strong Flutter UI skills; need deeper Riverpod & Postgres RLS experience.',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: NaukriColors.rose),
              child: const Text('Confirm & Send Feedback'),
            ),
          ],
        ),
      ),
    );
    if (confirm == true) {
      await _transitionStage(app, 'rejected', rejectionCode: code, rejectionNote: noteCtrl.text.trim());
    }
    noteCtrl.dispose();
  }

  Future<void> _openInterviewScheduler(JobApplicationItem app) async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    final roundCtrl = TextEditingController(text: 'Technical Discussion R1');
    final linkCtrl = TextEditingController(text: 'https://meet.google.com/new');
    String mode = 'video';
    final baseDay = DateTime.now().add(const Duration(days: 2));
    final slotTimes = <DateTime>[
      DateTime(baseDay.year, baseDay.month, baseDay.day, 11, 0),
      DateTime(baseDay.year, baseDay.month, baseDay.day, 15, 30),
      DateTime(baseDay.year, baseDay.month, baseDay.day + 1, 11, 0),
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Schedule Interview · ${app.candidateName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: roundCtrl, decoration: const InputDecoration(labelText: 'Round Title')),
                const SizedBox(height: 10),
                NaukriSelectField<String>(
                  label: 'Interview Mode',
                  value: mode,
                  options: const [
                    NaukriSelectOption(value: 'video', label: 'Video Call'),
                    NaukriSelectOption(value: 'in_person', label: 'In-Person / Walk-In'),
                    NaukriSelectOption(value: 'phone', label: 'Phone Screening'),
                  ],
                  onChanged: (v) => setLocal(() => mode = v ?? 'video'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: linkCtrl,
                  decoration: const InputDecoration(labelText: 'Meeting Link or Office Venue'),
                ),
                const SizedBox(height: 14),
                const Text('3 Self-Service Slots Offered to Candidate:', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                const SizedBox(height: 6),
                ...List.generate(slotTimes.length, (i) {
                  final dt = slotTimes[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 12, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                    title: Text('${dt.day}/${dt.month}/${dt.year} at ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 60)),
                          initialDate: dt,
                        );
                        if (picked != null && ctx.mounted) {
                          final time = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(dt));
                          setLocal(() {
                            slotTimes[i] = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              time?.hour ?? dt.hour,
                              time?.minute ?? dt.minute,
                            );
                          });
                        }
                      },
                      child: const Text('Change'),
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send 3 Slots')),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(recruiterRepositoryProvider).proposeInterviewSlots(
              applicationId: app.id,
              jobId: app.jobId,
              orgId: org.id,
              candidateId: app.candidateId,
              roundTitle: roundCtrl.text.trim(),
              mode: mode,
              meetingLinkOrVenue: linkCtrl.text.trim(),
              slots: slotTimes
                  .map((dt) => {
                        'start_at': dt.toIso8601String(),
                        'end_at': dt.add(const Duration(minutes: 45)).toIso8601String(),
                      })
                  .toList(),
            );
        ref.invalidate(recruiterInterviewsProvider);
        if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Interview slots sent & stage moved to Tech Round!')));
        }
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
    roundCtrl.dispose();
    linkCtrl.dispose();
  }

  Future<void> _openScorecardDialog(JobApplicationItem app) async {
    final interviews = await ref.read(recruiterInterviewsProvider.future);
    final matchInterview = interviews.where((i) => i.applicationId == app.id).firstOrNull;
    if (matchInterview == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Schedule an interview first before submitting a scorecard.')),
        );
      }
      return;
    }

    int tech = 4;
    int arch = 4;
    int comm = 4;
    String rec = 'hire';
    final strengthsCtrl = TextEditingController();
    final concernsCtrl = TextEditingController();

    if (!mounted) return;
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Interview Scorecard · ${matchInterview.roundTitle}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _RatingSliderRow(label: 'Technical Execution', value: tech, onChanged: (v) => setLocal(() => tech = v)),
                _RatingSliderRow(label: 'Architecture & Problem Solving', value: arch, onChanged: (v) => setLocal(() => arch = v)),
                _RatingSliderRow(label: 'Communication & Ownership', value: comm, onChanged: (v) => setLocal(() => comm = v)),
                const SizedBox(height: 10),
                NaukriSelectField<String>(
                  label: 'Overall Hiring Recommendation',
                  value: rec,
                  options: const [
                    NaukriSelectOption(value: 'strong_hire', label: 'Strong Hire'),
                    NaukriSelectOption(value: 'hire', label: 'Hire'),
                    NaukriSelectOption(value: 'no_hire', label: 'No Hire'),
                    NaukriSelectOption(value: 'strong_no_hire', label: 'Strong No Hire'),
                  ],
                  onChanged: (v) => setLocal(() => rec = v ?? 'hire'),
                ),
                const SizedBox(height: 10),
                TextField(controller: strengthsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Key Strengths')),
                const SizedBox(height: 10),
                TextField(controller: concernsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Concerns / Risks')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Scorecard')),
          ],
        ),
      ),
    );

    if (save == true) {
      await ref.read(recruiterRepositoryProvider).submitScorecard(
            interviewId: matchInterview.id,
            criteriaScores: {'technical': tech, 'architecture': arch, 'communication': comm},
            recommendation: rec,
            strengths: strengthsCtrl.text.trim(),
            concerns: concernsCtrl.text.trim(),
          );
      ref.invalidate(recruiterInterviewsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Scorecard submitted!')));
    }
    strengthsCtrl.dispose();
    concernsCtrl.dispose();
  }

  Future<void> _openOfferDialog(JobApplicationItem app) async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    final roleCtrl = TextEditingController(text: app.jobTitle);
    final fixedCtrl = TextEditingController(text: '2400000');
    final varCtrl = TextEditingController(text: '300000');
    final bonusCtrl = TextEditingController(text: '200000');
    final esopCtrl = TextEditingController(text: '500000');
    DateTime joiningDate = DateTime.now().add(const Duration(days: 30));

    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Release Digital Offer · ${app.candidateName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Offered Designation')),
                const SizedBox(height: 10),
                TextField(controller: fixedCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Fixed Annual CTC (INR)')),
                const SizedBox(height: 10),
                TextField(controller: varCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Variable Bonus (INR)')),
                const SizedBox(height: 10),
                TextField(controller: bonusCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Joining Bonus (INR)')),
                const SizedBox(height: 10),
                TextField(controller: esopCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ESOP Grant Value (INR)')),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Target Joining Date', style: TextStyle(fontSize: 13)),
                  subtitle: Text(joiningDate.toIso8601String().split('T').first, style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: TextButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 180)),
                        initialDate: joiningDate,
                      );
                      if (d != null) setLocal(() => joiningDate = d);
                    },
                    child: const Text('Pick Date'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: NaukriColors.emerald),
              child: const Text('Approve & Release Offer'),
            ),
          ],
        ),
      ),
    );

    if (send == true) {
      try {
        await ref.read(recruiterRepositoryProvider).releaseDigitalOffer(
              applicationId: app.id,
              orgId: org.id,
              candidateId: app.candidateId,
              roleTitle: roleCtrl.text.trim(),
              fixedCtc: num.tryParse(fixedCtrl.text.trim()) ?? 0,
              variableCtc: num.tryParse(varCtrl.text.trim()) ?? 0,
              joiningBonus: num.tryParse(bonusCtrl.text.trim()) ?? 0,
              esopValue: num.tryParse(esopCtrl.text.trim()) ?? 0,
              joiningDate: joiningDate,
            );
        if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Digital Offer sent to candidate Offer Vault!')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
    roleCtrl.dispose();
    fixedCtrl.dispose();
    varCtrl.dispose();
    bonusCtrl.dispose();
    esopCtrl.dispose();
  }

  Future<void> _addToPoolDialog(JobApplicationItem app) async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    final pools = await ref.read(recruiterRepositoryProvider).fetchTalentPools(org.id);
    if (!mounted) return;
    if (pools.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a Talent Pool first in Talent Pools & QR Drives.')));
      return;
    }
    int selectedPoolId = (pools.first['id'] as num).toInt();
    final tagCtrl = TextEditingController(text: 'Silver Medalist');
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Save to Silver-Medalist Pool'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<int>(
                label: 'Talent Pool',
                value: selectedPoolId,
                searchable: true,
                options: pools
                    .map((p) => NaukriSelectOption<int>(
                          value: (p['id'] as num).toInt(),
                          label: p['name']?.toString() ?? 'Pool',
                        ))
                    .toList(),
                onChanged: (v) => setLocal(() => selectedPoolId = v ?? selectedPoolId),
              ),
              const SizedBox(height: 10),
              TextField(controller: tagCtrl, decoration: const InputDecoration(labelText: 'Tag')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (save == true) {
      await ref.read(recruiterRepositoryProvider).addToTalentPool(
            poolId: selectedPoolId,
            candidateId: app.candidateId,
            tag: tagCtrl.text.trim(),
          );
      ref.invalidate(recruiterTalentPoolsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to Talent Pool!')));
    }
    tagCtrl.dispose();
  }

  Future<void> _openDirectChatSheet(JobApplicationItem app) async {
    final org = ref.read(authControllerProvider).activeOrg;
    final myUid = ref.read(authControllerProvider).profile?.id;
    if (org == null || myUid == null) return;
    try {
      final convId = await ref.read(recruiterRepositoryProvider).openChatWithCandidate(
            orgId: org.id,
            candidateId: app.candidateId,
            jobId: app.jobId,
            initialMessage: '',
          );
      if (!mounted) return;
      final chatCtrl = TextEditingController();
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SizedBox(
            height: 460,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(LucideIcons.messageSquare, color: NaukriColors.primaryBlue),
                  title: Text('Chat with ${app.candidateName}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${app.jobTitle} · Real-Time Anti-Scam Guarded'),
                ),
                const Divider(height: 1),
                Expanded(
                  child: StreamBuilder<List<ChatMessageItem>>(
                    stream: ref.read(recruiterRepositoryProvider).streamConversationMessages(convId),
                    builder: (_, snap) {
                      final msgs = snap.data ?? const [];
                      if (msgs.isEmpty) {
                        return const NaukriEmptyState(
                          icon: LucideIcons.messageSquare,
                          title: 'Start the Conversation',
                          subtitle: 'Send your first message to coordinate interviews or clarify mandate details.',
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: msgs.length,
                        itemBuilder: (_, idx) {
                          final m = msgs[idx];
                          final mine = m.senderId == myUid;
                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              constraints: const BoxConstraints(maxWidth: 320),
                              decoration: BoxDecoration(
                                color: mine ? NaukriColors.primaryBlue : NaukriColors.canvas,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                m.body,
                                style: TextStyle(color: mine ? Colors.white : NaukriColors.navyInk),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: chatCtrl,
                          decoration: const InputDecoration(hintText: 'Write message to candidate...'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () async {
                          final txt = chatCtrl.text.trim();
                          if (txt.isEmpty) return;
                          chatCtrl.clear();
                          await ref.read(recruiterRepositoryProvider).sendConversationMessage(convId, txt);
                        },
                        icon: const Icon(LucideIcons.send, size: 15),
                        label: const Text('Send'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      chatCtrl.dispose();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Chat error: $e')));
    }
  }

  Future<void> _viewResume(JobApplicationItem app) async {
    final storagePath = app.resumeStoragePath;
    if (storagePath == null || storagePath.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No resume file attached to this application.')));
      return;
    }
    try {
      final url = await ref.read(supabaseClientProvider).storage.from('resumes').createSignedUrl(storagePath, 180);
      if (app.stage == 'applied') {
        await ref.read(recruiterRepositoryProvider).transitionStage(
              applicationId: app.id,
              toStage: 'downloaded',
              note: 'Recruiter downloaded resume',
            );
        if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
      }
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Resume link error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final jobsAsync = ref.watch(recruiterOrgJobsProvider);
    final jobs = jobsAsync.value ?? const <JobPosting>[];

    final filtered = _stageFilter == 'all'
        ? _applications
        : _applications.where((a) => a.stage == _stageFilter).toList();

    return Column(
      children: [
        // Top ATS Toolbar
        Container(
          padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 12 : 24, vertical: 12),
          decoration: const BoxDecoration(
            color: NaukriColors.card,
            border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Icon(LucideIcons.columns3, size: 20, color: NaukriColors.primaryBlue),
              const Text('RMS Applicant Pipeline', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              SizedBox(
                width: tier == ScreenTier.mobile ? double.infinity : 310,
                child: NaukriSelectField<int>(
                  label: 'Select Requisition',
                  value: _selectedJobId,
                  searchable: true,
                  options: jobs
                      .map((j) => NaukriSelectOption<int>(
                            value: j.id,
                            label: '${j.title} (${j.applicantsCount})',
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _selectedJobId = v);
                      _loadApplications(v);
                    }
                  },
                ),
              ),
              if (tier != ScreenTier.mobile)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, icon: Icon(LucideIcons.columns3, size: 15), label: Text('Kanban')),
                    ButtonSegment(value: false, icon: Icon(LucideIcons.layers, size: 15), label: Text('Split List')),
                  ],
                  selected: {_kanbanMode},
                  onSelectionChanged: (s) => setState(() => _kanbanMode = s.first),
                ),
              IconButton(
                tooltip: 'Refresh Pipeline',
                onPressed: _selectedJobId == null ? null : () => _loadApplications(_selectedJobId!, forceRefresh: true),
                icon: const Icon(LucideIcons.activity, size: 18),
              ),
            ],
          ),
        ),
        // Stage Filter Bar
        Container(
          color: NaukriColors.card,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: Text('All (${_applications.length})'),
                  selected: _stageFilter == 'all',
                  onSelected: (_) => setState(() => _stageFilter = 'all'),
                ),
                const SizedBox(width: 6),
                ..._stages.map((st) {
                  final count = _applications.where((a) => a.stage == st).length;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text('${st.replaceAll('_', ' ').toUpperCase()} ($count)'),
                      selected: _stageFilter == st,
                      onSelected: (_) => setState(() => _stageFilter = st),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        if (_loadingApps && _applications.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: (_loadingApps && _applications.isEmpty)
              ? const NaukriListSkeleton()
              : jobs.isEmpty
                  ? const NaukriEmptyState(
                      icon: LucideIcons.briefcase,
                      title: 'No Jobs Posted Yet',
                      subtitle: 'Post a job requisition first to manage applicants in RMS ATS.',
                    )
                  : _applications.isEmpty
                      ? const NaukriEmptyState(
                          icon: LucideIcons.users,
                          title: 'No Applicants Yet for This Job',
                          subtitle: 'Candidates applying to this role will appear here immediately with AI match scores.',
                        )
                      : (_kanbanMode && tier != ScreenTier.mobile)
                          ? _buildKanbanAndInspector(tier)
                          : _buildListAndInspector(tier, filtered),
        ),
      ],
    );
  }

  Widget _buildKanbanAndInspector(ScreenTier tier) {
    return Row(
      children: [
        Expanded(
          flex: 7,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            children: _stages.map((st) {
              final items = _applications.where((a) => a.stage == st).toList();
              return Container(
                width: 270,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: NaukriColors.canvas,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NaukriColors.hairline),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Text(st.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                          const Spacer(),
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: NaukriColors.primaryBlueTint,
                            child: Text('${items.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: items.length,
                        itemBuilder: (_, i) => _CandidatePipelineTile(
                          app: items[i],
                          selected: _selectedApp?.id == items[i].id,
                          onTap: () {
                            setState(() => _selectedApp = items[i]);
                            _loadNotes(items[i].id);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        if (_selectedApp != null) ...[
          const VerticalDivider(width: 1),
          SizedBox(width: tier == ScreenTier.desktop ? 440 : 340, child: _buildInspector(_selectedApp!)),
        ],
      ],
    );
  }

  Widget _buildListAndInspector(ScreenTier tier, List<JobApplicationItem> items) {
    if (tier == ScreenTier.mobile) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: items.length,
        itemBuilder: (_, i) => _CandidatePipelineTile(
          app: items[i],
          selected: false,
          onTap: () async {
            setState(() => _selectedApp = items[i]);
            await _loadNotes(items[i].id);
            if (!mounted) return;
            showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => FractionallySizedBox(heightFactor: 0.92, child: _buildInspector(items[i])),
            );
          },
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          flex: 5,
          child: ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: items.length,
            itemBuilder: (_, i) => _CandidatePipelineTile(
              app: items[i],
              selected: _selectedApp?.id == items[i].id,
              onTap: () {
                setState(() => _selectedApp = items[i]);
                _loadNotes(items[i].id);
              },
            ),
          ),
        ),
        if (_selectedApp != null) ...[
          const VerticalDivider(width: 1),
          Expanded(flex: 6, child: _buildInspector(_selectedApp!)),
        ],
      ],
    );
  }

  Widget _buildInspector(JobApplicationItem app) {
    final org = ref.read(authControllerProvider).activeOrg;
    return Container(
      color: NaukriColors.card,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: NaukriColors.primaryBlueTint,
                child: Text(
                  app.candidateName.isEmpty ? 'C' : app.candidateName[0].toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(child: Text(app.candidateName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                        if (app.blindHiring) ...[
                          const SizedBox(width: 6),
                          const Tooltip(
                            message: 'Blind Hiring Mode Active',
                            child: Icon(LucideIcons.eyeOff, size: 15, color: NaukriColors.purple),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      app.candidateHeadline.isEmpty ? 'Candidate Profile' : app.candidateHeadline,
                      style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: app.matchScore >= 75 ? NaukriColors.emeraldTint : NaukriColors.primaryBlueTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${app.matchScore}% Match',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: app.matchScore >= 75 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Chip(avatar: const Icon(LucideIcons.briefcase, size: 14), label: Text(NaukriFormatters.formatExperienceMonths(app.candidateExpMonths))),
              Chip(avatar: const Icon(LucideIcons.clock, size: 14), label: Text(NaukriFormatters.formatNoticePeriod(app.candidateNoticeDays))),
              Chip(avatar: const Icon(LucideIcons.indianRupee, size: 14), label: Text(NaukriFormatters.formatSingleCtcInr(app.candidateCtc))),
              if (app.candidateCity.isNotEmpty) Chip(avatar: const Icon(LucideIcons.mapPin, size: 14), label: Text(app.candidateCity)),
              if (app.isPriorityApplicant)
                const Chip(
                  avatar: Icon(LucideIcons.zap, size: 14, color: NaukriColors.coralAccent),
                  label: Text('Priority Applicant'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Star Rating Bar
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              const Text('Recruiter Rating:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ...List.generate(5, (i) {
                final starVal = i + 1;
                final active = (app.recruiterRating ?? 0) >= starVal;
                return IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  onPressed: () async {
                    await ref.read(recruiterRepositoryProvider).updateApplicationRating(app.id, starVal);
                    if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
                  },
                  icon: Icon(
                    Icons.star_rounded,
                    size: 22,
                    color: active ? NaukriColors.amber : NaukriColors.hairline,
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: 12),
          // Primary Pipeline Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _transitionStage(app, 'shortlisted'),
                icon: const Icon(LucideIcons.checkCircle2, size: 15),
                label: const Text('Shortlist'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openInterviewScheduler(app),
                icon: const Icon(LucideIcons.calendar, size: 15),
                label: const Text('Schedule 3 Slots'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openScorecardDialog(app),
                icon: const Icon(LucideIcons.fileText, size: 15),
                label: const Text('Scorecard'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openOfferDialog(app),
                icon: const Icon(LucideIcons.indianRupee, size: 15),
                label: const Text('Release Offer'),
              ),
              OutlinedButton.icon(
                onPressed: () => _transitionStage(app, 'hired'),
                icon: const Icon(LucideIcons.badgeCheck, size: 15),
                label: const Text('Mark Hired'),
              ),
              OutlinedButton.icon(
                onPressed: () => _viewResume(app),
                icon: const Icon(LucideIcons.download, size: 15),
                label: const Text('Resume PDF'),
              ),
              OutlinedButton.icon(
                onPressed: () => _addToPoolDialog(app),
                icon: const Icon(LucideIcons.users, size: 15),
                label: const Text('Silver Pool'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openDirectChatSheet(app),
                icon: const Icon(LucideIcons.messageSquare, size: 15),
                label: const Text('Message'),
              ),
              TextButton.icon(
                onPressed: () => _openRejectDialog(app),
                style: TextButton.styleFrom(foregroundColor: NaukriColors.rose),
                icon: const Icon(LucideIcons.flag, size: 15),
                label: const Text('Reject w/ Feedback'),
              ),
            ],
          ),
          if (app.coverNote.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('Cover Note', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: NaukriColors.canvas, borderRadius: BorderRadius.circular(10)),
              child: Text(app.coverNote, style: const TextStyle(fontSize: 13, color: NaukriColors.slateText)),
            ),
          ],
          if (app.screeningAnswers.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Text('Screening Answers', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(width: 8),
                Chip(
                  label: Text(app.knockoutPassed ? 'Knockouts Passed' : 'Knockout Flag'),
                  backgroundColor: app.knockoutPassed ? NaukriColors.emeraldTint : NaukriColors.roseTint,
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...app.screeningAnswers.map((ans) {
              final m = ans is Map ? ans : {'question': '', 'answer': ans.toString()};
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• ${m['question'] ?? 'Q'}: ${m['answer'] ?? ''}', style: const TextStyle(fontSize: 12.5)),
              );
            }),
          ],
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 8),
          const Text('Internal Hiring Team Notes (@mentions supported)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(hintText: 'Add private team note... e.g., @Panel strong Dart & RLS'),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () async {
                  if (_noteCtrl.text.trim().isEmpty || org == null) return;
                  await ref.read(recruiterRepositoryProvider).addInternalNote(
                        applicationId: app.id,
                        orgId: org.id,
                        body: _noteCtrl.text.trim(),
                      );
                  _noteCtrl.clear();
                  await _loadNotes(app.id);
                },
                child: const Text('Post'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_notes.isEmpty)
            const Text('No internal notes yet.', style: TextStyle(fontSize: 12, color: NaukriColors.mutedText))
          else
            ..._notes.map((n) {
              final author = (n['profiles'] as Map?)?['full_name']?.toString() ?? 'Team Member';
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(author, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                subtitle: Text(n['body']?.toString() ?? ''),
              );
            }),
        ],
      ),
    );
  }
}

class _CandidatePipelineTile extends StatelessWidget {
  const _CandidatePipelineTile({required this.app, required this.selected, required this.onTap});

  final JobApplicationItem app;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: selected ? NaukriColors.primaryBlueTint : NaukriColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? NaukriColors.primaryBlue : NaukriColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(app.candidateName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  Text('${app.matchScore}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: NaukriColors.emerald)),
                ],
              ),
              if (app.candidateHeadline.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(app.candidateHeadline, style: const TextStyle(fontSize: 11.5, color: NaukriColors.slateText), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  Text(NaukriFormatters.formatExperienceMonths(app.candidateExpMonths), style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                  Text('· ${NaukriFormatters.formatNoticePeriod(app.candidateNoticeDays)}', style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                  if (app.isPriorityApplicant) const Icon(LucideIcons.zap, size: 12, color: NaukriColors.coralAccent),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RatingSliderRow extends StatelessWidget {
  const _RatingSliderRow({required this.label, required this.value, required this.onChanged});

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5))),
        NaukriCompactDropdown<int>(
          value: value,
          options: [1, 2, 3, 4, 5].map((v) => NaukriSelectOption(value: v, label: '$v / 5')).toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }
}
