import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class RecruiterAtsPage extends ConsumerStatefulWidget {
  const RecruiterAtsPage({super.key, this.initialJobId});

  final int? initialJobId;

  @override
  ConsumerState<RecruiterAtsPage> createState() => _RecruiterAtsPageState();
}

class _RecruiterAtsPageState extends ConsumerState<RecruiterAtsPage> {
  static const List<String> _stages = [
    'applied',
    'downloaded',
    'shortlisted',
    'tech_round',
    'hr_round',
    'offered',
    'hired',
    'rejected',
  ];

  int? _selectedJobId;
  String _stageFilter = 'all';
  String _sortBy = 'match_desc';
  bool _kanbanMode = true;
  bool _loadingApps = false;
  List<JobApplicationItem> _applications = const [];
  final Set<int> _selectedIds = {};
  JobApplicationItem? _selectedApp;
  List<Map<String, dynamic>> _notes = const [];
  final TextEditingController _searchCtrl = TextEditingController();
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
      } else {
        Future.microtask(() => _loadApplications(chosen));
      }
    }
  }

  @override
  void didUpdateWidget(covariant RecruiterAtsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialJobId != null && widget.initialJobId != oldWidget.initialJobId && widget.initialJobId != _selectedJobId) {
      setState(() {
        _selectedJobId = widget.initialJobId;
        _selectedIds.clear();
      });
      Future.microtask(() => _loadApplications(widget.initialJobId!));
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  List<JobApplicationItem> get _filteredSortedApps {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = _applications.where((a) {
      if (_stageFilter != 'all' && a.stage != _stageFilter) return false;
      if (q.isEmpty) return true;
      return a.candidateName.toLowerCase().contains(q) ||
          a.candidateHeadline.toLowerCase().contains(q) ||
          a.candidateCity.toLowerCase().contains(q);
    }).toList();

    list.sort((a, b) {
      switch (_sortBy) {
        case 'notice_asc':
          return a.candidateNoticeDays.compareTo(b.candidateNoticeDays);
        case 'exp_desc':
          return b.candidateExpMonths.compareTo(a.candidateExpMonths);
        case 'latest':
          return b.createdAt.compareTo(a.createdAt);
        case 'match_desc':
        default:
          return b.matchScore.compareTo(a.matchScore);
      }
    });
    return list;
  }

  Future<void> _loadApplications(int jobId, {bool forceRefresh = false}) async {
    if (mounted) setState(() => _loadingApps = true);
    try {
      if (forceRefresh) {
        ref.invalidate(recruiterJobApplicationsProvider(jobId));
      }
      final list = await ref.read(recruiterJobApplicationsProvider(jobId).future);
      if (mounted) {
        setState(() {
          _applications = list;
          _selectedIds.removeWhere((id) => !list.any((a) => a.id == id));
          if (list.isNotEmpty) {
            final keep = list.where((a) => a.id == _selectedApp?.id).firstOrNull;
            _selectedApp = keep ?? list.first;
            _loadNotes(_selectedApp!.id);
          } else {
            _selectedApp = null;
            _notes = const [];
          }
          _loadingApps = false;
        });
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

  Future<void> _aiShortlistTopMatches() async {
    final topApplied = _applications.where((a) => (a.stage == 'applied' || a.stage == 'downloaded') && a.matchScore >= 80).toList();
    if (topApplied.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No unreviewed applicants with >=80% Match Score remaining.')),
      );
      return;
    }
    final ok = await showNaukriConfirmDialog(
      context,
      title: 'AI Auto-Shortlist ${topApplied.length} Top Matches?',
      message: 'Move ${topApplied.length} unreviewed applicant(s) with >= 80% skill & experience match straight to Shortlisted?',
      confirmLabel: 'Shortlist All (${topApplied.length})',
      icon: LucideIcons.sparkles,
    );
    if (!ok) return;

    setState(() => _loadingApps = true);
    try {
      final repo = ref.read(recruiterRepositoryProvider);
      for (final app in topApplied) {
        await repo.transitionStage(
          applicationId: app.id,
          toStage: 'shortlisted',
          note: 'AI Auto-Shortlisted (>=80% match)',
        );
      }
      if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Moved ${topApplied.length} top matches to Shortlisted!')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingApps = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Batch shortlist error: $e'), backgroundColor: NaukriColors.rose));
      }
    }
  }

  Future<void> _bulkTransition(String toStage) async {
    if (_selectedIds.isEmpty) return;
    final targets = _applications.where((a) => _selectedIds.contains(a.id)).toList();
    final ok = await showNaukriConfirmDialog(
      context,
      title: 'Move ${targets.length} Selected Applicants?',
      message: 'Update stage to ${toStage.replaceAll('_', ' ').toUpperCase()} for all ${targets.length} selected candidates?',
      confirmLabel: 'Confirm Move',
      icon: LucideIcons.layers,
    );
    if (!ok) return;

    setState(() => _loadingApps = true);
    try {
      final repo = ref.read(recruiterRepositoryProvider);
      for (final app in targets) {
        await repo.transitionStage(applicationId: app.id, toStage: toStage, note: 'Bulk ATS Action');
      }
      _selectedIds.clear();
      if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
    } catch (e) {
      if (mounted) {
        setState(() => _loadingApps = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bulk update error: $e'), backgroundColor: NaukriColors.rose));
      }
    }
  }

  Future<void> _copyShortlistCsv() async {
    final rows = _filteredSortedApps;
    if (rows.isEmpty) return;
    final buf = StringBuffer('Candidate,Headline,City,ExperienceMonths,NoticeDays,MatchScore,Stage\n');
    for (final a in rows) {
      buf.writeln('"${a.candidateName}","${a.candidateHeadline}","${a.candidateCity}",${a.candidateExpMonths},${a.candidateNoticeDays},${a.matchScore}%,${a.stage}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied ${rows.length} candidate pipeline rows (CSV) to clipboard!')),
      );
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
    disposeAfterDialogTransition([noteCtrl]);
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
                TextField(controller: linkCtrl, decoration: const InputDecoration(labelText: 'Meeting Link or Office Venue')),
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
    disposeAfterDialogTransition([roundCtrl, linkCtrl]);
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
      ref.invalidate(recruiterScorecardsProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Scorecard submitted!')));
    }
    disposeAfterDialogTransition([strengthsCtrl, concernsCtrl]);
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
        ref.invalidate(recruiterOffersProvider);
        if (_selectedJobId != null) await _loadApplications(_selectedJobId!, forceRefresh: true);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Digital Offer sent to candidate Offer Vault!')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
    disposeAfterDialogTransition([roleCtrl, fixedCtrl, varCtrl, bonusCtrl, esopCtrl]);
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
                options: pools.map((p) => NaukriSelectOption<int>(value: (p['id'] as num).toInt(), label: p['name']?.toString() ?? 'Pool')).toList(),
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
    disposeAfterDialogTransition([tagCtrl]);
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
      ref.invalidate(recruiterConversationsProvider);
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
                      if (snap.hasError) {
                        return Center(child: Text('Could not load chat messages: ${snap.error}'));
                      }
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
                              child: Text(m.body, style: TextStyle(color: mine ? Colors.white : NaukriColors.navyInk)),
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
                      Expanded(child: TextField(controller: chatCtrl, decoration: const InputDecoration(hintText: 'Write message to candidate...'))),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () async {
                          final txt = chatCtrl.text.trim();
                          if (txt.isEmpty) return;
                          try {
                            await ref.read(recruiterRepositoryProvider).sendConversationMessage(convId, txt);
                            chatCtrl.clear();
                          } catch (e) {
                            showAppSnackBar('Failed to send message: $e', isError: true);
                          }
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
      disposeAfterDialogTransition([chatCtrl]);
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
      if (mounted) {
        await SecurityValidators.launchSafeUrl(context, url);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Resume link error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final jobsAsync = ref.watch(recruiterOrgJobsProvider);
    final jobs = jobsAsync.value ?? const <JobPosting>[];

    if (jobs.isNotEmpty && _selectedJobId == null) {
      final chosen = jobs.first.id;
      Future.microtask(() {
        if (!mounted) return;
        setState(() => _selectedJobId = chosen);
        _loadApplications(chosen);
      });
    }

    final visibleApps = _filteredSortedApps;

    return Column(
      children: [
        // Clean ATS Control Bar (crisp, non-cluttered layout for mobile & desktop)
        Material(
          color: NaukriColors.card,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              tier == ScreenTier.mobile ? 12 : 16,
              10,
              tier == ScreenTier.mobile ? 12 : 16,
              10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (tier == ScreenTier.mobile) ...[
                  NaukriSelectField<int>(
                    label: 'Requisition Pipeline',
                    value: _selectedJobId,
                    searchable: true,
                    options: jobs.map((j) => NaukriSelectOption<int>(value: j.id, label: '${j.title} (${j.applicantsCount})')).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedJobId = v;
                          _selectedIds.clear();
                        });
                        _loadApplications(v);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Search applicants by name or skill...',
                      isDense: true,
                      filled: true,
                      fillColor: NaukriColors.surfaceSoft,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: NaukriColors.hairline),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: NaukriColors.hairline),
                      ),
                      prefixIcon: const Icon(LucideIcons.search, size: 15),
                      suffixIcon: _searchCtrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(LucideIcons.x, size: 14),
                              onPressed: () => setState(() => _searchCtrl.clear()),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        NaukriCompactDropdown<String>(
                          value: _sortBy,
                          hint: 'Sort By',
                          leadingIcon: LucideIcons.arrowUpDown,
                          options: const [
                            NaukriSelectOption(value: 'match_desc', label: 'Highest Match %'),
                            NaukriSelectOption(value: 'notice_asc', label: 'Shortest Notice'),
                            NaukriSelectOption(value: 'exp_desc', label: 'Most Experience'),
                            NaukriSelectOption(value: 'latest', label: 'Newest Applied'),
                          ],
                          onChanged: (v) => setState(() => _sortBy = v),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: _applications.isEmpty ? null : _aiShortlistTopMatches,
                          icon: const Icon(LucideIcons.sparkles, size: 14),
                          label: const Text('AI Shortlist >=80%'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          onPressed: visibleApps.isEmpty ? null : _copyShortlistCsv,
                          icon: const Icon(LucideIcons.clipboardCopy, size: 14),
                          label: const Text('Copy CSV'),
                        ),
                      ],
                    ),
                  ),
                ] else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        child: NaukriSelectField<int>(
                          label: 'Requisition Pipeline',
                          value: _selectedJobId,
                          searchable: true,
                          options: jobs.map((j) => NaukriSelectOption<int>(value: j.id, label: '${j.title} (${j.applicantsCount})')).toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _selectedJobId = v;
                                _selectedIds.clear();
                              });
                              _loadApplications(v);
                            }
                          },
                        ),
                      ),
                      SizedBox(
                        width: 230,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Search Applicants',
                            isDense: true,
                            prefixIcon: const Icon(LucideIcons.search, size: 15),
                            suffixIcon: _searchCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    icon: const Icon(LucideIcons.x, size: 14),
                                    onPressed: () => setState(() => _searchCtrl.clear()),
                                  ),
                          ),
                        ),
                      ),
                      NaukriCompactDropdown<String>(
                        value: _sortBy,
                        hint: 'Sort By',
                        leadingIcon: LucideIcons.arrowUpDown,
                        options: const [
                          NaukriSelectOption(value: 'match_desc', label: 'Highest Match %'),
                          NaukriSelectOption(value: 'notice_asc', label: 'Shortest Notice'),
                          NaukriSelectOption(value: 'exp_desc', label: 'Most Experience'),
                          NaukriSelectOption(value: 'latest', label: 'Newest Applied'),
                        ],
                        onChanged: (v) => setState(() => _sortBy = v),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _applications.isEmpty ? null : _aiShortlistTopMatches,
                        icon: const Icon(LucideIcons.sparkles, size: 15),
                        label: const Text('AI Shortlist >=80%'),
                      ),
                      OutlinedButton.icon(
                        onPressed: visibleApps.isEmpty ? null : _copyShortlistCsv,
                        icon: const Icon(LucideIcons.clipboardCopy, size: 15),
                        label: const Text('Copy CSV'),
                      ),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: true, icon: Icon(LucideIcons.columns3, size: 15), label: Text('Board')),
                          ButtonSegment(value: false, icon: Icon(LucideIcons.listFilter, size: 15), label: Text('List')),
                        ],
                        selected: {_kanbanMode},
                        onSelectionChanged: (s) => setState(() => _kanbanMode = s.first),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('All (${_applications.length})'),
                          visualDensity: VisualDensity.compact,
                          selected: _stageFilter == 'all',
                          onSelected: (_) => setState(() => _stageFilter = 'all'),
                        ),
                      ),
                      ..._stages.map((st) {
                        final count = _applications.where((a) => a.stage == st).length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('${st.replaceAll('_', ' ').toUpperCase()} ($count)'),
                            visualDensity: VisualDensity.compact,
                            selected: _stageFilter == st,
                            onSelected: (_) => setState(() {
                              _stageFilter = st;
                              if (st != 'all') _kanbanMode = false;
                            }),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_selectedIds.isNotEmpty)
          Container(
            width: double.infinity,
            color: NaukriColors.primaryBlueTint,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${_selectedIds.length} candidate(s) selected', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _bulkTransition('shortlisted'),
                      icon: const Icon(LucideIcons.checkCircle2, size: 14),
                      label: const Text('Bulk Shortlist'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _bulkTransition('hr_round'),
                      icon: const Icon(LucideIcons.users, size: 14),
                      label: const Text('Move to HR'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _selectedIds.clear()),
                      child: const Text('Clear'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const Divider(height: 1, color: NaukriColors.hairline),
        if (_loadingApps && _applications.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: (_loadingApps && _applications.isEmpty)
              ? const NaukriListSkeleton()
              : visibleApps.isEmpty
                  ? const NaukriEmptyState(
                      icon: LucideIcons.users,
                      title: 'No Applicants Match Filters',
                      subtitle: 'Try clearing the applicant search or switching pipeline stages.',
                    )
                  : _kanbanMode && tier != ScreenTier.mobile && _stageFilter == 'all'
                      ? _buildKanbanAndInspector(visibleApps)
                      : _buildListAndInspector(tier, visibleApps),
        ),
      ],
    );
  }

  Widget _buildKanbanAndInspector(List<JobApplicationItem> visibleApps) {
    return Row(
      children: [
        Expanded(
          flex: 7,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            children: _stages.map((st) {
              final items = visibleApps.where((a) => a.stage == st).toList();
              return Container(
                width: 280,
                margin: const EdgeInsets.only(right: 12),
                decoration: BoxDecoration(
                  color: NaukriColors.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: NaukriColors.hairline),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              st.replaceAll('_', ' ').toUpperCase(),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                            ),
                          ),
                          NaukriCountBadge(count: items.length, backgroundColor: NaukriColors.primaryBlue),
                        ],
                      ),
                    ),
                    Expanded(
                      child: items.isEmpty
                          ? const Center(child: Text('Empty', style: TextStyle(fontSize: 12, color: NaukriColors.mutedText)))
                          : ListView.builder(
                              padding: const EdgeInsets.all(8),
                              itemCount: items.length,
                              itemBuilder: (_, idx) => _CandidatePipelineTile(
                                app: items[idx],
                                selected: _selectedApp?.id == items[idx].id,
                                checked: _selectedIds.contains(items[idx].id),
                                onToggleCheck: (v) => setState(() => v ? _selectedIds.add(items[idx].id) : _selectedIds.remove(items[idx].id)),
                                onTap: () {
                                  setState(() => _selectedApp = items[idx]);
                                  _loadNotes(items[idx].id);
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
          const VerticalDivider(width: 1, color: NaukriColors.hairline),
          Expanded(flex: 5, child: _buildInspector(_selectedApp!)),
        ],
      ],
    );
  }

  Widget _buildListAndInspector(ScreenTier tier, List<JobApplicationItem> items) {
    if (tier == ScreenTier.mobile) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: items.length,
        itemBuilder: (_, i) {
          final a = items[i];
          return _CandidatePipelineTile(
            app: a,
            selected: _selectedApp?.id == a.id,
            checked: _selectedIds.contains(a.id),
            onToggleCheck: (v) => setState(() => v ? _selectedIds.add(a.id) : _selectedIds.remove(a.id)),
            onTap: () {
              setState(() => _selectedApp = a);
              _loadNotes(a.id);
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.85,
                  child: _buildInspector(a),
                ),
              );
            },
          );
        },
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
              checked: _selectedIds.contains(items[i].id),
              onToggleCheck: (v) => setState(() => v ? _selectedIds.add(items[i].id) : _selectedIds.remove(items[i].id)),
              onTap: () {
                setState(() => _selectedApp = items[i]);
                _loadNotes(items[i].id);
              },
            ),
          ),
        ),
        if (_selectedApp != null) ...[
          const VerticalDivider(width: 1, color: NaukriColors.hairline),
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
          const SizedBox(height: 10),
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
                  icon: Icon(Icons.star_rounded, size: 22, color: active ? NaukriColors.amber : NaukriColors.hairline),
                );
              }),
            ],
          ),
          const SizedBox(height: 10),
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
                onPressed: () async {
                  final ok = await showNaukriConfirmDialog(
                    context,
                    title: 'Mark ${app.candidateName} as Hired?',
                    message: 'Confirm moving this applicant to the final Hired stage for ${app.jobTitle}.',
                    confirmLabel: 'Confirm Hired',
                    icon: LucideIcons.badgeCheck,
                  );
                  if (!ok) return;
                  await _transitionStage(app, 'hired');
                },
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
              decoration: BoxDecoration(
                color: NaukriColors.canvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: NaukriColors.hairline),
              ),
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
          const Divider(color: NaukriColors.hairline),
          const SizedBox(height: 8),
          const Text('Internal Hiring Team Notes (@mentions supported)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _noteCtrl,
                  decoration: const InputDecoration(hintText: 'Add private team note... e.g., @Panel strong Dart & RLS', isDense: true),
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
  const _CandidatePipelineTile({
    required this.app,
    required this.selected,
    required this.checked,
    required this.onToggleCheck,
    required this.onTap,
  });

  final JobApplicationItem app;
  final bool selected;
  final bool checked;
  final ValueChanged<bool> onToggleCheck;
  final VoidCallback onTap;

  (Color, Color) _stageColors(String stage) {
    switch (stage) {
      case 'shortlisted':
      case 'offered':
      case 'hired':
        return (NaukriColors.emeraldTint, NaukriColors.emerald);
      case 'rejected':
        return (const Color(0xFFFDECEC), const Color(0xFFB91C1C));
      case 'tech_round':
      case 'hr_round':
        return (const Color(0xFFF3E8FF), NaukriColors.purple);
      default:
        return (NaukriColors.primaryBlueTint, NaukriColors.primaryBlue);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (stageBg, stageFg) = _stageColors(app.stage);
    final matchColor = app.matchScore >= 75 ? NaukriColors.emerald : NaukriColors.primaryBlue;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: selected ? NaukriColors.primaryBlueTint : NaukriColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: selected ? NaukriColors.primaryBlue : NaukriColors.hairline),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: checked,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => onToggleCheck(v == true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            app.candidateName,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: NaukriColors.navyInk),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: matchColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${app.matchScore}%',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, color: matchColor),
                          ),
                        ),
                      ],
                    ),
                    if (app.candidateHeadline.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(app.candidateHeadline, style: const TextStyle(fontSize: 12, color: NaukriColors.slateText), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: stageBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            app.stage.replaceAll('_', ' ').toUpperCase(),
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: stageFg),
                          ),
                        ),
                        Text(NaukriFormatters.formatExperienceMonths(app.candidateExpMonths), style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                        Text('· ${NaukriFormatters.formatNoticePeriod(app.candidateNoticeDays)}', style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
                        if (app.isPriorityApplicant) const Icon(LucideIcons.zap, size: 12, color: NaukriColors.coralAccent),
                      ],
                    ),
                  ],
                ),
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
