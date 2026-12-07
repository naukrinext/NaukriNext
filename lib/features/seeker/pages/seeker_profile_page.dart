import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/config/app_contact_config.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/user_models.dart';
import '../../../shared/services/resume_pdf_service.dart';
import '../../../shared/services/resume_smart_parser.dart';
import '../../../shared/widgets/naukri_motion.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../data/seeker_repository.dart';
import '../providers/seeker_providers.dart';

class SeekerProfilePage extends ConsumerStatefulWidget {
  const SeekerProfilePage({super.key, this.initialFocusSection});

  final String? initialFocusSection;

  @override
  ConsumerState<SeekerProfilePage> createState() => _SeekerProfilePageState();
}

class _SeekerProfilePageState extends ConsumerState<SeekerProfilePage> {
  final _scrollCtrl = ScrollController();
  bool _didInitialScroll = false;

  final Map<String, GlobalKey> _sectionKeys = {
    'header': GlobalKey(),
    'analytics': GlobalKey(),
    'resumes': GlobalKey(),
    'skills': GlobalKey(),
    'it_skills': GlobalKey(),
    'employment': GlobalKey(),
    'career_breaks': GlobalKey(),
    'education': GlobalKey(),
    'projects': GlobalKey(),
    'certifications': GlobalKey(),
    'campus': GlobalKey(),
    'career_prefs': GlobalKey(),
    'personal': GlobalKey(),
    'privacy': GlobalKey(),
  };

  @override
  void didUpdateWidget(covariant SeekerProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialFocusSection != null &&
        widget.initialFocusSection != oldWidget.initialFocusSection) {
      _didInitialScroll = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToSection(widget.initialFocusSection!);
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToSection(String key) {
    final ctx = _sectionKeys[key]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
    }
  }

  void _toast(String msg, {bool isError = false}) {
    showAppSnackBar(
      msg,
      isError: isError,
      fallbackContext: mounted ? context : null,
    );
  }

  Future<bool> _runSafeAction(Future<void> Function() task, String successMsg) async {
    try {
      await task();
      if (mounted) ref.invalidate(seekerProfileBundleProvider);
      _toast(successMsg);
      return true;
    } catch (e) {
      _toast('Action failed: $e', isError: true);
      return false;
    }
  }

  /// Executes a modal save task, cleanly unfocuses and pops the dialog route
  /// BEFORE invalidating profile providers or showing SnackBars so the
  /// underlying page tree never tears down underneath a closing DialogRoute.
  Future<void> _runModalSave({
    required BuildContext dialogContext,
    required Future<void> Function() task,
    required String successMsg,
    required VoidCallback onErrorRestore,
  }) async {
    try {
      await task();
      if (dialogContext.mounted) {
        FocusScope.of(dialogContext).unfocus();
        Navigator.of(dialogContext).pop();
      }
      if (mounted) {
        ref.invalidate(seekerProfileBundleProvider);
      }
      _toast(successMsg);
    } catch (e) {
      if (dialogContext.mounted) {
        onErrorRestore();
      }
      _toast('Action failed: $e', isError: true);
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showNaukriConfirmDialog(
      context,
      title: 'Permanently Delete Account?',
      message:
          'This will permanently erase your profile, resumes, work history, skills, and saved applications in accordance with DPDP & Play Store policies. This action cannot be undone.',
      confirmLabel: 'Delete Permanently',
      destructive: true,
      icon: LucideIcons.userX,
    );
    if (!confirmed) return;
    try {
      await ref.read(seekerRepositoryProvider).deleteMyAccount();
      await ref.read(authControllerProvider.notifier).signOut();
      _toast('Your account and personal data have been permanently deleted.');
      if (mounted) context.go('/auth');
    } catch (e) {
      _toast('Account deletion failed: $e', isError: true);
    }
  }

  Future<void> _confirmAndDelete({
    required String title,
    required String message,
    required Future<void> Function() task,
    required String successMsg,
    String confirmLabel = 'Delete',
  }) async {
    final ok = await showNaukriConfirmDialog(
      context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      destructive: true,
      icon: LucideIcons.trash2,
    );
    if (!ok) return;
    await _runSafeAction(task, successMsg);
  }

  Future<void> _pickAndUploadAvatar() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;

      await _runSafeAction(() async {
        await ref.read(seekerRepositoryProvider).uploadAvatar(fileName: file.name, bytes: bytes);
        await ref.read(authControllerProvider.notifier).reloadSession(force: true);
      }, 'Profile photo updated!');
    } catch (e) {
      _toast('Could not select photo: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (!auth.isSignedIn) {
      return Center(
        child: FilledButton(onPressed: () => context.go('/auth'), child: const Text('Sign In to Manage Your Naukri Profile')),
      );
    }

    final bundleAsync = ref.watch(seekerProfileBundleProvider);
    final tier = Breakpoints.of(context);

    return bundleAsync.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const NaukriProfileSkeleton(),
      error: (e, _) => Center(child: Text('Error loading profile: $e')),
      data: (bundle) {
        if (bundle == null) return const SizedBox.shrink();
        final account = auth.profile;
        if (account == null) return const SizedBox.shrink();
        if (!_didInitialScroll && widget.initialFocusSection != null) {
          _didInitialScroll = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToSection(widget.initialFocusSection!);
          });
        }
        final cp = bundle.profile;
        final isMobile = tier == ScreenTier.mobile;
        final initials = account.fullName.trim().isEmpty
            ? 'U'
            : account.fullName.trim().split(' ').take(2).map((e) => e.isEmpty ? '' : e[0].toUpperCase()).join();

        final missingBoosts = <(String, VoidCallback)>[
          if ((account.avatarUrl ?? '').isEmpty) ('Upload Photo (+6%)', _pickAndUploadAvatar),
          if (bundle.resumes.isEmpty) ('Upload Resume (+15%)', _uploadResumeDialog),
          if (cp.headline.trim().length < 8) ('Add Headline (+8%)', () => _editHeaderModal(account, cp)),
          if (cp.summary.trim().length < 20) ('Add Summary (+7%)', () => _editHeaderModal(account, cp)),
          if (bundle.skills.length < 5) ('Add ${5 - bundle.skills.length} Key Skills (+${bundle.skills.isEmpty ? 12 : 6}%)', _addSkillDialog),
          if (bundle.itSkills.isEmpty) ('Add IT Skills (+5%)', () => _itSkillDialog()),
          if (bundle.experiences.isEmpty && cp.workStatus == 'experienced') ('Add Employment (+14%)', () => _experienceDialog()),
          if (bundle.educations.isEmpty) ('Add Education (+10%)', () => _educationDialog()),
          if (bundle.projects.isEmpty && bundle.certifications.isEmpty) ('Add Project / Cert (+8%)', () => _certificationDialog()),
          if (cp.preferredCityNames.isEmpty) ('Set Preferred Cities (+5%)', () => _editCareerPrefsModal(cp)),
        ];

        final careerPrefs = cp.careerPrefs;
        final personal = cp.personalDetails;
        final campus = cp.campusDetails;
        final languages = List<String>.from(personal['languages'] as List? ?? const []);

        final mainContent = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Header Profile Summary Card
            KeyedSubtree(
              key: _sectionKeys['header'],
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(isMobile ? 14 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: _pickAndUploadAvatar,
                            borderRadius: BorderRadius.circular(50),
                            child: Column(
                              children: [
                                ProfileCompletenessRing(
                                  percentage: cp.completenessScore,
                                  initials: initials,
                                  avatarUrl: account.avatarUrl,
                                  size: isMobile ? 66 : 82,
                                ),
                                const SizedBox(height: 4),
                                SizedBox(
                                  width: isMobile ? 68 : 82,
                                  child: const Text(
                                    'Change Photo',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: NaukriColors.primaryBlue),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: isMobile ? 12 : 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  alignment: WrapAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      account.fullName,
                                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: isMobile ? 18 : 21),
                                    ),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: OutlinedButton.icon(
                                        onPressed: () => _editHeaderModal(account, cp),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        icon: const Icon(LucideIcons.pencil, size: 13),
                                        label: Text(
                                          (isMobile || MediaQuery.textScalerOf(context).scale(1) > 1.35)
                                              ? 'Edit'
                                              : 'Edit Header',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  cp.headline.isEmpty ? 'Add your Resume Headline...' : cp.headline,
                                  maxLines: isMobile ? 2 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: NaukriColors.slateText),
                                ),
                                if (cp.currentDesignation.isNotEmpty || cp.currentCompany.isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    '${cp.currentDesignation}${cp.currentCompany.isNotEmpty ? " at ${cp.currentCompany}" : ""}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NaukriColors.primaryBlue),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          _MiniInfo(LucideIcons.mapPin, cp.currentCityName.isEmpty ? 'Add City' : cp.currentCityName),
                          _MiniInfo(
                            LucideIcons.briefcase,
                            cp.workStatus == 'fresher'
                                ? 'Fresher / Graduate'
                                : NaukriFormatters.formatExperienceMonths(cp.totalExperienceMonths),
                          ),
                          _MiniInfo(
                            LucideIcons.indianRupee,
                            '${NaukriFormatters.formatSingleCtcInr(cp.currentCtcAmount, currency: cp.ctcCurrency)} -> Exp ${NaukriFormatters.formatSingleCtcInr(cp.expectedCtcAmount, currency: cp.ctcCurrency)}',
                          ),
                          _MiniInfo(LucideIcons.clock, NaukriFormatters.formatNoticePeriod(cp.noticePeriodDays, serving: cp.isServingNotice)),
                          if (cp.isServingNotice && cp.lastWorkingDay != null)
                            _MiniInfo(LucideIcons.calendar, 'LWD: ${DateFormat('dd MMM yyyy').format(cp.lastWorkingDay!)}'),
                          if ((account.phone ?? '').isNotEmpty)
                            _MiniInfo(LucideIcons.phone, account.phone!),
                          _MiniInfo(LucideIcons.mail, account.email),
                          _MiniInfo(LucideIcons.activity, 'Search: ${cp.jobSearchStatus.replaceAll('_', ' ').toUpperCase()}'),
                        ],
                      ),
                      if (cp.summary.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _ExpandableDescription(
                          text: cp.summary.trim(),
                          collapsedLines: isMobile ? 2 : 3,
                        ),
                      ],
                      if (missingBoosts.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: NaukriColors.amberTint.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: NaukriColors.amber.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Boost Profile Strength (${cp.completenessScore}%) — Complete missing details:',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                              const SizedBox(height: 6),
                              NaukriAnimatedProgressBar(
                                progress: cp.completenessScore / 100.0,
                                color: cp.completenessScore >= 80 ? NaukriColors.emerald : NaukriColors.amber,
                                height: 6,
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: missingBoosts
                                    .map((item) => ActionChip(
                                          avatar: const Icon(LucideIcons.plus, size: 13, color: NaukriColors.primaryBlue),
                                          label: Text(item.$1, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: item.$2,
                                        ))
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: () async {
                              final bytes = await ResumePdfService.buildAtsResumePdf(
                                account: account,
                                profile: cp,
                                skills: bundle.skills,
                                experiences: bundle.experiences,
                                educations: bundle.educations,
                                projects: bundle.projects,
                                template: 'modern',
                              );
                              await ResumePdfService.previewOrPrintPdf(bytes, '${account.fullName}_ATS_Resume.pdf');
                            },
                            icon: const Icon(LucideIcons.fileText, size: 15),
                            label: const Text('Built-In ATS PDF Resume Maker'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _editHeaderModal(account, cp),
                            icon: const Icon(LucideIcons.settings, size: 15),
                            label: Text('Visibility: ${cp.visibilityMode.toUpperCase()}'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await _runSafeAction(
                                () => ref.read(seekerRepositoryProvider).updateCandidateProfile({}),
                                'Profile freshness boosted for Resdex recruiter ranking!',
                              );
                            },
                            icon: const Icon(LucideIcons.sparkles, size: 15),
                            label: const Text('Refresh Rank'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openHeadlineOptimizerModal(cp, bundle),
                            icon: const Icon(LucideIcons.wandSparkles, size: 15),
                            label: const Text('AI Headline Optimizer'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 2. Real Recruiter Activity & Network Analytics
            KeyedSubtree(
              key: _sectionKeys['analytics'],
              child: _SectionCard(
                title: 'Profile Performance, Views & Network',
                icon: LucideIcons.trendingUp,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final tileW = isMobile
                            ? (constraints.maxWidth - 10) / 2
                            : 148.0;
                        return Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _StatMiniTile('Recruiter Views', '${bundle.profileViewsCount}', LucideIcons.eye, NaukriColors.primaryBlue, width: tileW),
                            _StatMiniTile('Following Network', '${bundle.followedOrgsCount + bundle.followedRecruitersCount}', LucideIcons.users, NaukriColors.emerald, width: tileW),
                            _StatMiniTile('Verified Badges', '${bundle.skills.where((s) => s.isVerifiedBadge).length}', LucideIcons.award, NaukriColors.amber, width: tileW),
                            _StatMiniTile('Profile Strength', '${cp.completenessScore}%', LucideIcons.shieldCheck, NaukriColors.purple, width: tileW),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    if (bundle.recentViewers.isEmpty)
                      const Text(
                        'No recruiter profile views recorded yet. Upload your resume, set preferred cities, and follow companies to increase discovery.',
                        style: TextStyle(fontSize: 12.5, color: NaukriColors.mutedText),
                      )
                    else ...[
                      const Text('Recent Recruiting Teams Viewing Your Profile:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      ...bundle.recentViewers.take(5).map((v) {
                        final orgName = (v['organizations'] as Map?)?['name']?.toString() ?? 'Verified Employer';
                        final viewedAt = DateTime.tryParse(v['viewed_at']?.toString() ?? '');
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(LucideIcons.building2, size: 16, color: NaukriColors.primaryBlue),
                          title: Text(orgName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                          trailing: Text(viewedAt != null ? NaukriFormatters.formatRelativeTime(viewedAt) : '', style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText)),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 3. Resume Vault
            KeyedSubtree(
              key: _sectionKeys['resumes'],
              child: _SectionCard(
                title: 'Resume Vault (Up to 3 Role-Tailored Resumes)',
                icon: LucideIcons.upload,
                trailing: TextButton.icon(
                  onPressed: bundle.resumes.length >= 3 ? null : _uploadResumeDialog,
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Upload Resume'),
                ),
                child: bundle.resumes.isEmpty
                    ? const Text('No resumes uploaded yet. Upload a PDF/DOCX to auto-extract skills & boost shortlist rate.')
                    : Column(
                        children: bundle.resumes.map((r) {
                          final detected = List<String>.from(r.parsedJson['detected_skills'] ?? const []);
                          final expCnt = (r.parsedJson['experiences'] as List? ?? const []).length;
                          final projCnt = (r.parsedJson['projects'] as List? ?? const []).length;
                          final eduCnt = (r.parsedJson['educations'] as List? ?? const []).length;
                          final linkCnt = (r.parsedJson['links'] as List? ?? const []).length;
                          final wc = (r.parsedJson['word_count'] as num?)?.toInt() ?? 0;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: NaukriColors.canvas,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: r.isDefault ? NaukriColors.primaryBlue.withValues(alpha: 0.4) : NaukriColors.hairline),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(LucideIcons.fileText, color: r.isDefault ? NaukriColors.primaryBlue : NaukriColors.mutedText),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${r.title} (${r.fileName})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                          Text(
                                            '${r.isDefault ? "Default Resume for 1-Click Apply" : "Secondary Resume"} · $wc extracted words',
                                            style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText),
                                          ),
                                          if (expCnt > 0 || projCnt > 0 || eduCnt > 0 || linkCnt > 0 || detected.isNotEmpty)
                                            Text(
                                              '${detected.length} Skills · $expCnt Exp · $projCnt Projects · $eduCnt Studies · $linkCnt Links',
                                              style: const TextStyle(fontSize: 11.5, color: NaukriColors.primaryBlue, fontWeight: FontWeight.w600),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (detected.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: detected
                                        .take(8)
                                        .map((s) => Chip(
                                              label: Text(s, style: const TextStyle(fontSize: 11)),
                                              visualDensity: VisualDensity.compact,
                                              backgroundColor: NaukriColors.primaryBlueTint,
                                            ))
                                        .toList(),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          final url = await ref.read(seekerRepositoryProvider).getResumeSignedUrl(r.storagePath);
                                          if (context.mounted) await SecurityValidators.launchSafeUrl(context, url);
                                        } catch (e) {
                                          _toast('Could not open file: $e', isError: true);
                                        }
                                      },
                                      icon: const Icon(LucideIcons.externalLink, size: 14),
                                      label: const Text('View File'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          final tax = ref.read(taxonomyProvider).value;
                                          final res = await ref.read(seekerRepositoryProvider).reparseResume(
                                                resumeId: r.id,
                                                storagePath: r.storagePath,
                                                applyToProfile: false,
                                                skillCatalog: tax?.skills ?? const [],
                                                cityCatalog: tax?.cities ?? const [],
                                              );
                                          ref.invalidate(seekerProfileBundleProvider);
                                          final parsedData = res['parsed_data'];
                                          if (parsedData is ParsedResumeData && mounted) {
                                            await _showResumeExtractionReviewDialog(parsedData);
                                          } else {
                                            final detectedList = List<String>.from(res['detected_skills'] ?? const []);
                                            _toast('Extracted ${res['word_count'] ?? 0} words · Found ${detectedList.length} skills');
                                          }
                                        } catch (e) {
                                          _toast('Parse error: $e', isError: true);
                                        }
                                      },
                                      icon: const Icon(LucideIcons.sparkles, size: 14),
                                      label: const Text('Extract & Auto-Fill Profile'),
                                    ),
                                    if (!r.isDefault)
                                      TextButton(
                                        onPressed: () => _runSafeAction(
                                          () => ref.read(seekerRepositoryProvider).setDefaultResume(r.id),
                                          'Default resume updated!',
                                        ),
                                        child: const Text('Set Default'),
                                      ),
                                    IconButton(
                                      tooltip: 'Delete Resume',
                                      onPressed: () => _confirmAndDelete(
                                        title: 'Delete Resume?',
                                        message: 'Permanently delete "${r.title}" from your profile?',
                                        task: () => ref.read(seekerRepositoryProvider).deleteResume(r.id, storagePath: r.storagePath),
                                        successMsg: 'Resume removed.',
                                      ),
                                      icon: const Icon(LucideIcons.trash2, size: 16, color: NaukriColors.rose),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 4. Key Skills & Verified Badges
            KeyedSubtree(
              key: _sectionKeys['skills'],
              child: _SectionCard(
                title: 'Key Skills & Verified Skill Badges',
                icon: LucideIcons.award,
                trailing: TextButton.icon(
                  onPressed: _addSkillDialog,
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Skill'),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bundle.skills.isEmpty)
                      const Text('Add your top core skills so recruiters discover you in Resdex.')
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: bundle.skills.map((s) {
                          return InputChip(
                            avatar: s.isVerifiedBadge ? const Icon(LucideIcons.badgeCheck, size: 16, color: NaukriColors.emerald) : null,
                            label: Text('${s.skillName} · ${s.proficiency}'),
                            backgroundColor: s.isVerifiedBadge ? NaukriColors.emeraldTint : null,
                            onDeleted: () => _confirmAndDelete(
                              title: 'Remove Key Skill?',
                              message: 'Remove "${s.skillName}" from your core skills?',
                              confirmLabel: 'Remove',
                              task: () => ref.read(seekerRepositoryProvider).deleteSkill(s.id),
                              successMsg: 'Skill removed.',
                            ),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: () => context.go('/seeker/assessments'),
                      icon: const Icon(LucideIcons.sparkles, size: 15),
                      label: const Text('Earn Verified Skill Badges in Assessment Center ->'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 5. IT Skills Matrix
            KeyedSubtree(
              key: _sectionKeys['it_skills'],
              child: _SectionCard(
                title: 'IT Skills Matrix (Version, Last Used & Experience)',
                icon: LucideIcons.code,
                trailing: TextButton.icon(
                  onPressed: () => _itSkillDialog(),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add IT Skill'),
                ),
                child: bundle.itSkills.isEmpty
                    ? const Text('Add software versions and years used (e.g. Flutter 3.27 · 3 yrs 0 mos) to unlock +5% completeness.')
                    : Column(
                        children: bundle.itSkills.map((it) {
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(LucideIcons.cpu, size: 17, color: NaukriColors.primaryBlue),
                            title: Text('${it.skillName}${it.version.isNotEmpty ? " (v${it.version})" : ""}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                            subtitle: Text('Experience: ${NaukriFormatters.formatExperienceMonths(it.experienceMonths)}${it.lastUsedYear != null ? " · Last used ${it.lastUsedYear}" : ""}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Edit IT Skill',
                                  onPressed: () => _itSkillDialog(existing: it),
                                  icon: const Icon(LucideIcons.pencil, size: 15, color: NaukriColors.slateText),
                                ),
                                IconButton(
                                  tooltip: 'Delete',
                                  onPressed: () => _confirmAndDelete(
                                    title: 'Delete IT Skill?',
                                    message: 'Remove "${it.skillName}" from your IT Skills Matrix?',
                                    task: () => ref.read(seekerRepositoryProvider).deleteItSkill(it.id),
                                    successMsg: 'IT skill deleted.',
                                  ),
                                  icon: const Icon(LucideIcons.trash2, size: 15, color: NaukriColors.rose),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 6. Employment History (Add + Edit)
            KeyedSubtree(
              key: _sectionKeys['employment'],
              child: _SectionCard(
                title: 'Employment & Experience Timeline',
                icon: LucideIcons.briefcase,
                trailing: TextButton.icon(
                  onPressed: () => _experienceDialog(),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Role'),
                ),
                child: bundle.experiences.isEmpty
                    ? const Text('Add internships or full-time work history with skills, salary & achievements.')
                    : Column(
                        children: bundle.experiences.map((e) {
                          final range = '${DateFormat('MMM yyyy').format(e.startDate)} – '
                              '${e.isCurrent ? "Present" : (e.endDate != null ? DateFormat('MMM yyyy').format(e.endDate!) : "Completed")}';
                          return _ProfileEntryTile(
                            title: '${e.designation} at ${e.companyName}',
                            subtitle:
                                '${e.employmentType.replaceAll('_', ' ').toUpperCase()} · $range'
                                '${e.departmentName.isNotEmpty ? " · ${e.departmentName}" : ""}'
                                '${e.annualCtcAmount > 0 ? " · ${NaukriFormatters.formatSingleCtcInr(e.annualCtcAmount)}" : ""}',
                            description: e.description,
                            footnote: e.skillsUsed.isNotEmpty ? 'Skills: ${e.skillsUsed.join(", ")}' : null,
                            onEdit: () => _experienceDialog(existing: e),
                            onDelete: () => _confirmAndDelete(
                              title: 'Delete Employment Entry?',
                              message: 'Delete your role "${e.designation}" at ${e.companyName}?',
                              task: () => ref.read(seekerRepositoryProvider).deleteExperience(e.id),
                              successMsg: 'Employment entry removed.',
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 7. Career Break Support
            KeyedSubtree(
              key: _sectionKeys['career_breaks'],
              child: _SectionCard(
                title: 'Career Break Support (Optional)',
                icon: LucideIcons.clock,
                trailing: TextButton.icon(
                  onPressed: _addCareerBreakDialog,
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Break'),
                ),
                child: bundle.careerBreaks.isEmpty
                    ? const Text('Transparently explain career gaps (Parenting, Upskilling, Medical, Sabbatical) to unlock Career Returner programs.')
                    : Column(
                        children: bundle.careerBreaks.map((b) {
                          final range = '${DateFormat('MMM yyyy').format(b.startDate)} – '
                              '${b.isOngoing ? "Present" : (b.endDate != null ? DateFormat('MMM yyyy').format(b.endDate!) : "Completed")}';
                          return _ProfileEntryTile(
                            title: b.reason.replaceAll('_', ' ').toUpperCase(),
                            subtitle: range,
                            description: b.description,
                            onDelete: () => _confirmAndDelete(
                              title: 'Delete Career Break?',
                              message: 'Remove this career break entry from your timeline?',
                              task: () => ref.read(seekerRepositoryProvider).deleteCareerBreak(b.id),
                              successMsg: 'Career break removed.',
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 8. Education (Add + Edit)
            KeyedSubtree(
              key: _sectionKeys['education'],
              child: _SectionCard(
                title: 'Education & Institutes',
                icon: LucideIcons.graduationCap,
                trailing: TextButton.icon(
                  onPressed: () => _educationDialog(),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Education'),
                ),
                child: bundle.educations.isEmpty
                    ? const Text('Add your Doctorate / PG / Graduation / Diploma / Class 12th / Class 10th qualifications.')
                    : Column(
                        children: bundle.educations.map((ed) {
                          final years = ed.startYear != null && ed.passingYear != null
                              ? '${ed.startYear}–${ed.passingYear}'
                              : '${ed.passingYear ?? ""}';
                          return _ProfileEntryTile(
                            title: '${ed.level.replaceAll('_', ' ').toUpperCase()} · ${ed.degreeName}${ed.specialization.isNotEmpty ? " (${ed.specialization})" : ""}',
                            subtitle:
                                '${ed.instituteName}${ed.isTier1Institute ? " (Tier-1)" : ""}'
                                '${ed.boardName.isNotEmpty ? " · ${ed.boardName}" : ""}'
                                ' · ${ed.courseType.replaceAll('_', ' ')}'
                                '${years.isNotEmpty ? " · $years" : ""}'
                                '${ed.gradeValue.isNotEmpty ? " · ${ed.gradeValue}" : ""}',
                            onEdit: () => _educationDialog(existing: ed),
                            onDelete: () => _confirmAndDelete(
                              title: 'Delete Education Entry?',
                              message: 'Remove "${ed.degreeName}" from your education details?',
                              task: () => ref.read(seekerRepositoryProvider).deleteEducation(ed.id),
                              successMsg: 'Education removed.',
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 9. Projects (Add + Edit)
            KeyedSubtree(
              key: _sectionKeys['projects'],
              child: _SectionCard(
                title: 'Projects & Live Portfolio',
                icon: LucideIcons.folderGit2,
                trailing: TextButton.icon(
                  onPressed: () => _projectDialog(),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Project'),
                ),
                child: bundle.projects.isEmpty
                    ? const Text('Showcase production apps, GitHub repos, or capstone projects.')
                    : Column(
                        children: bundle.projects.map((p) {
                          return _ProfileEntryTile(
                            title: '${p.title}${p.status == 'in_progress' ? ' (Ongoing)' : ''}',
                            subtitle:
                                '${p.roleName}${p.clientName.isNotEmpty ? " · ${p.clientName}" : ""}'
                                '${p.teamSize.isNotEmpty ? " · Team: ${p.teamSize}" : ""}'
                                '${p.startDate != null ? " · ${DateFormat('MMM yyyy').format(p.startDate!)}" : ""}',
                            description: p.description,
                            footnote: p.techStack.isNotEmpty ? 'Stack: ${p.techStack.join(", ")}' : null,
                            linkUrl: p.projectUrl,
                            onEdit: () => _projectDialog(existing: p),
                            onDelete: () => _confirmAndDelete(
                              title: 'Delete Project?',
                              message: 'Remove project "${p.title}" from your portfolio?',
                              task: () => ref.read(seekerRepositoryProvider).deleteProject(p.id),
                              successMsg: 'Project removed.',
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 10. Accomplishments, Certifications & Online Profiles (Add + Edit)
            KeyedSubtree(
              key: _sectionKeys['certifications'],
              child: _SectionCard(
                title: 'Certifications, Awards & Online Profiles (GitHub/LinkedIn)',
                icon: LucideIcons.badgeCheck,
                trailing: TextButton.icon(
                  onPressed: () => _certificationDialog(),
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Add Accomplishment'),
                ),
                child: bundle.certifications.isEmpty
                    ? const Text('Add certifications, GitHub/LinkedIn links, patents, or hackathon awards (+8%).')
                    : Column(
                        children: bundle.certifications.map((c) {
                          return _ProfileEntryTile(
                            badgeLabel: c.kind.replaceAll('_', ' ').toUpperCase(),
                            title: c.title,
                            subtitle: (c.issuer.isNotEmpty || (c.credentialId ?? '').isNotEmpty || c.issuedAt != null)
                                ? '${c.issuer}${c.credentialId != null ? " · ID: ${c.credentialId}" : ""}'
                                  '${c.issuedAt != null ? " · Issued ${DateFormat('MMM yyyy').format(c.issuedAt!)}" : ""}'
                                : '',
                            linkUrl: c.url,
                            onEdit: () => _certificationDialog(existing: c),
                            onDelete: () => _confirmAndDelete(
                              title: 'Delete Accomplishment?',
                              message: 'Remove "${c.title}" from certifications & accomplishments?',
                              task: () => ref.read(seekerRepositoryProvider).deleteCertification(c.id),
                              successMsg: 'Accomplishment removed.',
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),

            // 11. Campus, Coding Profiles & Academic Achievements
            KeyedSubtree(
              key: _sectionKeys['campus'],
              child: _SectionCard(
                title: 'Competitive Exams, Societies & Coding Profiles',
                icon: LucideIcons.trophy,
                trailing: TextButton.icon(
                  onPressed: () => _editCampusModal(cp),
                  icon: const Icon(LucideIcons.pencil, size: 15),
                  label: const Text('Edit Highlights'),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    _MiniInfo(LucideIcons.award, 'Exams: ${campus['competitive_exam'] ?? "Add GATE / CAT / JEE / GRE"}'),
                    _MiniInfo(LucideIcons.code, 'Coding Handles: ${campus['coding_profiles'] ?? "LeetCode / Codeforces / GitHub"}'),
                    _MiniInfo(LucideIcons.users, 'Clubs/Societies: ${campus['clubs_societies'] ?? "Add clubs / positions of responsibility"}'),
                    if ((campus['internship_available_from']?.toString() ?? '').isNotEmpty)
                      _MiniInfo(LucideIcons.calendar, 'Internship From: ${campus['internship_available_from']}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 12. Desired Career Profile & Preferences
            KeyedSubtree(
              key: _sectionKeys['career_prefs'],
              child: _SectionCard(
                title: 'Desired Career Profile & Job Preferences',
                icon: LucideIcons.compass,
                trailing: TextButton.icon(
                  onPressed: () => _editCareerPrefsModal(cp),
                  icon: const Icon(LucideIcons.pencil, size: 15),
                  label: const Text('Edit Preferences'),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    _MiniInfo(LucideIcons.building2, 'Industry: ${careerPrefs['desired_industry'] ?? "Any"}'),
                    _MiniInfo(LucideIcons.layers, 'Department: ${careerPrefs['desired_department'] ?? "Any"}'),
                    _MiniInfo(LucideIcons.target, 'Target Role: ${careerPrefs['desired_role'] ?? "Any"}'),
                    _MiniInfo(LucideIcons.briefcase, 'Job Type: ${careerPrefs['desired_job_type'] ?? "Permanent"} · ${careerPrefs['desired_employment'] ?? "Full Time"}'),
                    _MiniInfo(LucideIcons.clock, 'Shift: ${careerPrefs['preferred_shift'] ?? "Day / Flexible"}'),
                    _MiniInfo(LucideIcons.laptop, 'Modes: ${cp.preferredWorkModes.map((e) => e.toUpperCase()).join(", ")}'),
                    _MiniInfo(LucideIcons.mapPin, 'Cities: ${cp.preferredCityNames.isEmpty ? "Not set yet" : cp.preferredCityNames.join(", ")}'),
                    _MiniInfo(LucideIcons.plane, 'Relocate: ${cp.openToRelocate ? "Open" : "No"}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 13. Personal Details, Languages & Diversity
            KeyedSubtree(
              key: _sectionKeys['personal'],
              child: _SectionCard(
                title: 'Personal Details, Languages & Diversity',
                icon: LucideIcons.userCheck,
                trailing: TextButton.icon(
                  onPressed: () => _editPersonalDetailsModal(cp),
                  icon: const Icon(LucideIcons.pencil, size: 15),
                  label: const Text('Edit Details'),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    _MiniInfo(LucideIcons.user, 'Gender: ${personal['gender'] ?? "Not specified"} · ${personal['marital_status'] ?? "Single/Unmarried"}'),
                    if ((personal['dob']?.toString() ?? '').isNotEmpty)
                      _MiniInfo(LucideIcons.cake, 'DOB: ${personal['dob']}'),
                    if ((personal['hometown']?.toString() ?? '').isNotEmpty)
                      _MiniInfo(LucideIcons.home, 'Hometown: ${personal['hometown']}${(personal['pincode']?.toString() ?? '').isNotEmpty ? " - ${personal['pincode']}" : ""}'),
                    _MiniInfo(LucideIcons.globe, 'Work Permit: ${personal['work_permit'] ?? "India Authorized"}'),
                    _MiniInfo(LucideIcons.languages, 'Languages: ${languages.isEmpty ? "English" : languages.join(", ")}'),
                    if (personal['differently_abled'] == true)
                      const _MiniInfo(LucideIcons.accessibility, 'Differently Abled / PwD Accommodation Requested'),
                    if (personal['diversity_note']?.toString().isNotEmpty == true)
                      _MiniInfo(LucideIcons.sparkles, 'Diversity: ${personal['diversity_note']}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 14. Privacy Blocklist
            KeyedSubtree(
              key: _sectionKeys['privacy'],
              child: _SectionCard(
                title: 'Privacy Shield — Block Current & Specific Companies',
                icon: LucideIcons.eyeOff,
                trailing: TextButton.icon(
                  onPressed: _addBlockedCompanyDialog,
                  icon: const Icon(LucideIcons.plus, size: 15),
                  label: const Text('Block Company'),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Blocked companies & domains are excluded at database level from seeing your profile in Resdex searches.',
                      style: TextStyle(fontSize: 12, color: NaukriColors.mutedText),
                    ),
                    if (bundle.recentViewers.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Recent Recruiting Teams Who Unlocked / Viewed Your Profile:',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: bundle.recentViewers.take(6).map((v) {
                          final orgName = (v['organizations'] as Map?)?['name']?.toString() ?? 'Verified Employer';
                          final viewedAt = DateTime.tryParse(v['viewed_at']?.toString() ?? '');
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: NaukriColors.primaryBlueTint,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(LucideIcons.eye, size: 13, color: NaukriColors.primaryBlue),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    viewedAt != null ? '$orgName · ${NaukriFormatters.formatRelativeTime(viewedAt)}' : orgName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: NaukriColors.navyInk),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: bundle.blockedCompanies.map((bc) {
                        return InputChip(
                          avatar: const Icon(LucideIcons.shieldAlert, size: 14, color: NaukriColors.rose),
                          label: Text(bc['blocked_term']?.toString() ?? ''),
                          onDeleted: () => _confirmAndDelete(
                            title: 'Unblock Company?',
                            message: 'Allow "${bc['blocked_term'] ?? 'this company'}" recruiters to discover your profile again in Resdex?',
                            confirmLabel: 'Unblock',
                            task: () => ref.read(seekerRepositoryProvider).deleteBlockedCompany((bc['id'] as num).toInt()),
                            successMsg: 'Unblocked company.',
                          ),
                        );
                      }).toList(),
                    ),
                    const Divider(height: 24),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        const infoColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Account & Data Deletion (DPDP / Play Store)',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: NaukriColors.navyInk),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Permanently delete your account, resumes, and personal profile data.',
                              style: TextStyle(fontSize: 12, color: NaukriColors.mutedText),
                            ),
                          ],
                        );
                        final deleteBtn = OutlinedButton.icon(
                          onPressed: _confirmDeleteAccount,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: NaukriColors.rose,
                            side: const BorderSide(color: NaukriColors.rose),
                          ),
                          icon: const Icon(LucideIcons.trash2, size: 14),
                          label: const Text('Delete Account'),
                        );
                        if (constraints.maxWidth < 430) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              infoColumn,
                              const SizedBox(height: 10),
                              deleteBtn,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            const Expanded(child: infoColumn),
                            const SizedBox(width: 10),
                            deleteBtn,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Support & Grievance (${AppContactConfig.developerName}): ${AppContactConfig.supportEmail} · ${AppContactConfig.supportPhone}',
                      style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

        return SingleChildScrollView(
          controller: _scrollCtrl,
          padding: EdgeInsets.symmetric(horizontal: tier == ScreenTier.mobile ? 14 : 24, vertical: 18),
          child: tier == ScreenTier.desktop
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 245,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Quick Links', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                              const Divider(),
                              for (final pair in const [
                                ('header', 'Profile Header & Identity'),
                                ('analytics', 'Performance & Views'),
                                ('resumes', 'Resume Vault & Maker'),
                                ('skills', 'Key Skills & Badges'),
                                ('it_skills', 'IT Skills Matrix'),
                                ('employment', 'Employment Timeline'),
                                ('career_breaks', 'Career Break Support'),
                                ('education', 'Education & Institutes'),
                                ('projects', 'Projects & Portfolio'),
                                ('certifications', 'Certs & Online Profiles'),
                                ('campus', 'Exams & Coding Handles'),
                                ('career_prefs', 'Desired Career Profile'),
                                ('personal', 'Personal & Languages'),
                                ('privacy', 'Blocked Companies'),
                              ])
                                ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(pair.$2, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                  trailing: const Icon(LucideIcons.chevronRight, size: 13, color: NaukriColors.mutedText),
                                  onTap: () => _scrollToSection(pair.$1),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(child: mainContent),
                  ],
                )
              : mainContent,
        );
      },
    );
  }

  // =========================================================================
  // MODALS & SMOOTH NAUKRI PICKER DIALOGS
  // =========================================================================

  Future<void> _openHeadlineOptimizerModal(CandidateProfile cp, SeekerProfileBundle bundle) async {
    final role = cp.currentDesignation.trim().isNotEmpty ? cp.currentDesignation.trim() : 'Software Engineer';
    final expLabel = cp.totalExperienceMonths <= 0
        ? 'Fresher / Campus Graduate'
        : '${(cp.totalExperienceMonths / 12).toStringAsFixed(1)} Yrs Exp';
    final topSkills = bundle.skills.isNotEmpty
        ? bundle.skills.take(4).map((s) => s.skillName).join(', ')
        : 'System Design, SQL, Cloud Architecture';
    final noticeLabel = cp.noticePeriodDays <= 0
        ? 'Immediate Joiner'
        : cp.isServingNotice
            ? 'Serving Notice (${cp.noticePeriodDays}d)'
            : '${cp.noticePeriodDays}d Notice';
    final cityLabel = cp.currentCityName.trim().isNotEmpty ? cp.currentCityName.trim() : 'Pan-India / Remote';

    final presets = <({String label, String headline, String summary})>[
      (
        label: 'Recruiter Search Match',
        headline: '$role | $expLabel | $topSkills | $noticeLabel ($cityLabel)',
        summary:
            'Results-driven $role with $expLabel specializing in $topSkills. Track record of shipping scalable, reliable production systems and collaborating closely with product & engineering teams. Currently $noticeLabel and open to high-impact roles in $cityLabel.',
      ),
      (
        label: 'Impact & Scale Focus',
        headline: 'Senior $role · Scaling $topSkills · Proven Delivery & Reliability',
        summary:
            '$expLabel building end-to-end systems across $topSkills. Passionate about clean architecture, query performance, observability, and mentoring peers while delivering measurable business KPIs.',
      ),
      (
        label: 'Fast-Track Notice Highlight',
        headline: '$noticeLabel · $role ($expLabel) · $topSkills',
        summary:
            'Available as $noticeLabel for $role opportunities in $cityLabel. Core toolkit includes $topSkills with strong ownership from technical design through release.',
      ),
    ];

    final headlineCtrl = TextEditingController(
      text: cp.headline.trim().isNotEmpty ? cp.headline : presets.first.headline,
    );
    final summaryCtrl = TextEditingController(
      text: cp.summary.trim().isNotEmpty ? cp.summary : presets.first.summary,
    );
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'AI Resume Headline & Pitch Optimizer',
          subtitle: 'Pick a keyword-dense recruiter preset or fine-tune your summary for Resdex ranking.',
          primaryLabel: 'Apply Headline & Pitch',
          saving: saving,
          maxWidth: 560,
          managedDisposables: [headlineCtrl, summaryCtrl],
          onSave: () async {
            if (headlineCtrl.text.trim().isEmpty) {
              _toast('Resume headline cannot be empty.', isError: true);
              return;
            }
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).updateCandidateProfile({
                'headline': headlineCtrl.text.trim(),
                'summary': summaryCtrl.text.trim(),
              }),
              successMsg: 'Resume Headline & Summary updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Quick Tailored Presets', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: presets
                    .map(
                      (p) => OutlinedButton.icon(
                        onPressed: () {
                          headlineCtrl.text = p.headline;
                          summaryCtrl.text = p.summary;
                        },
                        icon: const Icon(LucideIcons.sparkles, size: 14),
                        label: Text(p.label, style: const TextStyle(fontSize: 12)),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: headlineCtrl,
                maxLines: 2,
                maxLength: 250,
                decoration: const InputDecoration(
                  labelText: 'Resume Headline (High-Weight Resdex Keywords)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: summaryCtrl,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Executive Profile Summary',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editHeaderModal(AppProfile account, CandidateProfile cp) async {
    final fullNameCtrl = TextEditingController(text: account.fullName);
    final phoneCtrl = TextEditingController(text: account.phone ?? '');
    final headlineCtrl = TextEditingController(text: cp.headline);
    final summaryCtrl = TextEditingController(text: cp.summary);
    final desigCtrl = TextEditingController(text: cp.currentDesignation);
    final compCtrl = TextEditingController(text: cp.currentCompany);
    final ctcCtrl = TextEditingController(text: cp.currentCtcAmount.toStringAsFixed(0));
    final expCtcCtrl = TextEditingController(text: cp.expectedCtcAmount.toStringAsFixed(0));

    final cities = ref.read(taxonomyProvider).value?.cities ?? const ['Bengaluru', 'Hyderabad', 'Pune', 'Mumbai', 'Gurugram', 'Chennai', 'Remote'];
    String currentCity = cp.currentCityName.isNotEmpty ? cp.currentCityName : 'Bengaluru';
    String workStatus = cp.workStatus;
    String searchStatus = cp.jobSearchStatus;
    String currency = cp.ctcCurrency;
    int expYears = (cp.totalExperienceMonths ~/ 12).clamp(0, 30);
    int expMonths = (cp.totalExperienceMonths % 12).clamp(0, 11);
    int noticeDays = cp.noticePeriodDays;
    bool serving = cp.isServingNotice;
    DateTime? lwd = cp.lastWorkingDay;
    bool buyout = cp.noticeBuyoutNegotiable;
    String vis = cp.visibilityMode;
    bool maskContact = cp.maskContactDetails;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Edit Basic Details, Experience & Privacy',
          subtitle: 'Keep contact, CTC, notice period and recruiter visibility up to date.',
          primaryLabel: 'Save Profile',
          saving: saving,
          maxWidth: 580,
          managedDisposables: [
            fullNameCtrl,
            phoneCtrl,
            headlineCtrl,
            summaryCtrl,
            desigCtrl,
            compCtrl,
            ctcCtrl,
            expCtcCtrl,
          ],
          onSave: () async {
            if (fullNameCtrl.text.trim().isEmpty) {
              _toast('Full Name is required.', isError: true);
              return;
            }
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () async {
                await ref.read(seekerRepositoryProvider).updateBasicAccountProfile(
                      fullName: fullNameCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                    );
                await ref.read(seekerRepositoryProvider).updateCandidateProfile({
                  'work_status': workStatus,
                  'job_search_status': searchStatus,
                  'headline': headlineCtrl.text.trim(),
                  'summary': summaryCtrl.text.trim(),
                  'current_designation': desigCtrl.text.trim(),
                  'current_company': compCtrl.text.trim(),
                  'total_experience_months': workStatus == 'fresher' ? 0 : ((expYears * 12) + expMonths).clamp(0, 480),
                  'current_city_name': currentCity,
                  'ctc_currency': currency,
                  'current_ctc_amount': num.tryParse(ctcCtrl.text.trim()) ?? 0,
                  'expected_ctc_amount': num.tryParse(expCtcCtrl.text.trim()) ?? 0,
                  'notice_period_days': noticeDays,
                  'is_serving_notice': serving,
                  'last_working_day': (serving && lwd != null) ? lwd!.toIso8601String().split('T').first : null,
                  'notice_buyout_negotiable': buyout,
                  'visibility_mode': vis,
                  'mask_contact_details': maskContact,
                });
                await ref.read(authControllerProvider.notifier).reloadSession(force: true);
              },
              successMsg: 'Profile details updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: TextField(controller: fullNameCtrl, decoration: const InputDecoration(labelText: 'Full Name *'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number'))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Work Status',
                      value: workStatus,
                      options: const [
                        NaukriSelectOption(value: 'experienced', label: 'Experienced'),
                        NaukriSelectOption(value: 'fresher', label: 'Fresher / Graduate'),
                      ],
                      onChanged: (v) => setS(() => workStatus = v ?? 'experienced'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Job Search Status',
                      value: searchStatus,
                      options: const [
                        NaukriSelectOption(value: 'active', label: 'Actively Looking'),
                        NaukriSelectOption(value: 'passive', label: 'Open to Offers'),
                        NaukriSelectOption(value: 'not_looking', label: 'Not Looking'),
                      ],
                      onChanged: (v) => setS(() => searchStatus = v ?? 'active'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: headlineCtrl, decoration: const InputDecoration(labelText: 'Resume Headline')),
              const SizedBox(height: 12),
              TextField(controller: summaryCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Profile Summary')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: desigCtrl, decoration: const InputDecoration(labelText: 'Current Designation'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: compCtrl, decoration: const InputDecoration(labelText: 'Current Company'))),
                ],
              ),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Current City / Location',
                value: currentCity,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                prefixIcon: LucideIcons.mapPin,
                options: cities.map((c) => NaukriSelectOption(value: c, label: c)).toList(),
                onChanged: (v) => setS(() => currentCity = v ?? currentCity),
              ),
              if (workStatus == 'experienced') ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: NaukriSelectField<int>(
                        label: 'Experience (Years)',
                        value: expYears,
                        options: List.generate(31, (i) => NaukriSelectOption(value: i, label: '$i Years')),
                        onChanged: (v) => setS(() => expYears = v ?? 0),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NaukriSelectField<int>(
                        label: 'Months',
                        value: expMonths,
                        options: List.generate(12, (i) => NaukriSelectOption(value: i, label: '$i Months')),
                        onChanged: (v) => setS(() => expMonths = v ?? 0),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: NaukriSelectField<String>(
                      label: 'Currency',
                      value: currency,
                      options: const ['INR', 'USD', 'AED', 'EUR', 'GBP']
                          .map((c) => NaukriSelectOption(value: c, label: c))
                          .toList(),
                      onChanged: (v) => setS(() => currency = v ?? 'INR'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: ctcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Current Annual CTC'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: expCtcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Expected Annual CTC'))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Notice Period / Availability',
                      value: noticeDays,
                      options: const [
                        NaukriSelectOption(value: 0, label: 'Immediate / 0 Days'),
                        NaukriSelectOption(value: 15, label: '15 Days or Less'),
                        NaukriSelectOption(value: 30, label: '1 Month (30 Days)'),
                        NaukriSelectOption(value: 45, label: '45 Days'),
                        NaukriSelectOption(value: 60, label: '2 Months (60 Days)'),
                        NaukriSelectOption(value: 90, label: '3 Months (90 Days)'),
                      ],
                      onChanged: (v) => setS(() => noticeDays = v ?? 30),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Visibility Mode',
                      value: vis,
                      options: const [
                        NaukriSelectOption(value: 'public', label: 'Public (Visible in Resdex)'),
                        NaukriSelectOption(value: 'hide_blocked', label: 'Hide from Blocked Orgs'),
                        NaukriSelectOption(value: 'stealth', label: 'Stealth (Applied Only)'),
                      ],
                      onChanged: (v) => setS(() => vis = v ?? 'public'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                value: serving,
                onChanged: (v) => setS(() => serving = v),
                title: const Text('Currently Serving Notice Period', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                contentPadding: EdgeInsets.zero,
              ),
              if (serving) ...[
                NaukriDatePickerField(
                  label: 'Last Working Day',
                  value: lwd,
                  firstDate: DateTime.now().subtract(const Duration(days: 30)),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                  onChanged: (d) => setS(() => lwd = d),
                ),
                const SizedBox(height: 8),
              ],
              SwitchListTile(
                value: buyout,
                onChanged: (v) => setS(() => buyout = v),
                title: const Text('Notice Buyout Negotiable', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: maskContact,
                onChanged: (v) => setS(() => maskContact = v),
                title: const Text('Mask Phone & Email in Resdex until unlocked', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _uploadResumeDialog() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'txt'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      final titleCtrl = TextEditingController(text: 'Primary Resume');
      final textCtrl = TextEditingController();
      bool applyToProfile = true;
      bool uploading = false;
      if (!mounted) {
        titleCtrl.dispose();
        textCtrl.dispose();
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setS) => NaukriFormDialog(
            title: 'Upload & Auto-Extract Resume',
            subtitle: '${file.name} — extracts Name, Summary, Experience, Projects, Education, Awards, Links & Skills',
            primaryLabel: uploading ? 'Extracting...' : 'Upload & Extract All Sections',
            saving: uploading,
            maxWidth: 500,
            managedDisposables: [titleCtrl, textCtrl],
            onSave: () async {
              setS(() => uploading = true);
              try {
                final tax = ref.read(taxonomyProvider).value;
                final parsed = await ref.read(seekerRepositoryProvider).uploadResume(
                      title: titleCtrl.text.trim(),
                      fileName: file.name,
                      bytes: bytes,
                      parsedText: textCtrl.text.trim(),
                      applyToProfile: true,
                      skillCatalog: tax?.skills ?? const [],
                      cityCatalog: tax?.cities ?? const [],
                    );
                if (ctx.mounted) {
                  FocusScope.of(ctx).unfocus();
                  Navigator.pop(ctx);
                }
                await ref.read(authControllerProvider.notifier).reloadSession(force: true);
                if (mounted) ref.invalidate(seekerProfileBundleProvider);
                final parsedData = parsed['parsed_data'];
                final compLabel = parsed['compression_label']?.toString() ?? '';
                if (applyToProfile && parsedData is ParsedResumeData && mounted) {
                  await _showResumeExtractionReviewDialog(
                    parsedData,
                    alreadySynced: true,
                    compressionLabel: compLabel,
                  );
                } else {
                  final skills = List<String>.from(parsed['detected_skills'] ?? const []);
                  _toast('Uploaded ($compLabel) & saved ${parsed['word_count'] ?? 0} words · ${skills.length} skills to profile');
                }
              } catch (e) {
                if (ctx.mounted) setS(() => uploading = false);
                _toast('Upload failed: $e', isError: true);
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Resume Label *')),
                const SizedBox(height: 12),
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Extra Notes / Text Override (Optional)',
                    hintText: 'Leave blank to auto-extract directly from your PDF/DOCX!',
                  ),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Review & auto-fill ALL sections to Profile', style: TextStyle(fontSize: 13)),
                  subtitle: const Text('Name, Summary, Skills, Work Exp, Projects, Studies, Awards & Links', style: TextStyle(fontSize: 11.5)),
                  value: applyToProfile,
                  onChanged: (v) => setS(() => applyToProfile = v),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      _toast('Could not pick resume file: $e', isError: true);
    }
  }

  Future<void> _showResumeExtractionReviewDialog(
    ParsedResumeData data, {
    bool alreadySynced = false,
    String compressionLabel = '',
  }) async {
    bool syncIdentity = (data.fullName ?? '').isNotEmpty || (data.phone ?? '').isNotEmpty || (data.headline ?? '').isNotEmpty;
    bool syncSummary = (data.summary ?? '').isNotEmpty;
    bool syncSkills = data.skills.isNotEmpty;
    bool syncExp = data.experiences.isNotEmpty;
    bool syncProjects = data.projects.isNotEmpty;
    bool syncEdu = data.educations.isNotEmpty;
    bool syncCerts = (data.certsOnlyCount + data.achievementsCount) > 0;
    bool syncLinks = data.links.isNotEmpty;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Resume Extracted (${data.wordCount} Words)',
          subtitle: alreadySynced
              ? 'All sections were auto-extracted & saved to your profile! Review or re-sync below.'
              : 'Select the sections you want to auto-populate into your Naukri Next profile (duplicates skipped cleanly).',
          primaryLabel: saving ? 'Importing...' : (alreadySynced ? 'Update Selected Sections' : 'Import Selected to Profile'),
          saving: saving,
          maxWidth: 620,
          onSave: () async {
            setS(() => saving = true);
            try {
              final counts = await ref.read(seekerRepositoryProvider).applyParsedResumeToProfile(
                    data,
                    applyIdentity: syncIdentity,
                    applySummary: syncSummary,
                    applySkills: syncSkills,
                    applyExperiences: syncExp,
                    applyProjects: syncProjects,
                    applyEducations: syncEdu,
                    applyCertifications: syncCerts,
                    applyLinks: syncLinks,
                  );
              if (ctx.mounted) {
                FocusScope.of(ctx).unfocus();
                Navigator.pop(ctx);
              }
              await ref.read(authControllerProvider.notifier).reloadSession(force: true);
              if (mounted) ref.invalidate(seekerProfileBundleProvider);
              _toast(
                'Imported: ${counts['skills'] ?? 0} skills, '
                '${counts['experiences'] ?? 0} exp, '
                '${counts['projects'] ?? 0} projects, '
                '${counts['educations'] ?? 0} studies, '
                '${counts['certifications'] ?? 0} awards/certs, '
                '${counts['links'] ?? 0} links!',
              );
            } catch (e) {
              if (ctx.mounted) setS(() => saving = false);
              _toast('Import failed: $e', isError: true);
            }
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (alreadySynced)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(color: NaukriColors.emeraldTint, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    'All extracted sections gathered & saved to profile cleanly'
                    '${compressionLabel.isNotEmpty ? " · Compressed $compressionLabel" : ""}.',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NaukriColors.navyInk),
                  ),
                ),
              if (data.wordCount < 10)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(color: NaukriColors.amberTint, borderRadius: BorderRadius.circular(10)),
                  child: const Text(
                    'Limited text detected (scanned image PDF or password-protected file). Paste highlights in notes for best extraction.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncIdentity,
                onChanged: (v) => setS(() => syncIdentity = v == true),
                title: const Text('Name, Phone, City, Role & Headline', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  [
                    if ((data.fullName ?? '').isNotEmpty) 'Name: ${data.fullName}',
                    if ((data.phone ?? '').isNotEmpty) 'Phone: ${data.phone}',
                    if ((data.city ?? '').isNotEmpty) 'City: ${data.city}',
                    if ((data.currentDesignation ?? '').isNotEmpty) 'Role: ${data.currentDesignation}',
                    if (data.detectedYears != null) '${data.detectedYears} Yrs Exp',
                    if ((data.headline ?? '').isNotEmpty) 'Headline: ${data.headline}',
                  ].join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncSummary,
                onChanged: (data.summary ?? '').isEmpty ? null : (v) => setS(() => syncSummary = v == true),
                title: const Text('Profile Summary / About', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  (data.summary ?? '').isEmpty ? 'No summary paragraph detected' : data.summary!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncSkills,
                onChanged: data.skills.isEmpty ? null : (v) => setS(() => syncSkills = v == true),
                title: Text('Technical & Key Skills (${data.skills.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  data.skills.isEmpty ? 'None found' : data.skills.take(12).join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncExp,
                onChanged: data.experiences.isEmpty ? null : (v) => setS(() => syncExp = v == true),
                title: Text('Work Experience & Internships (${data.experiences.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  data.experiences.isEmpty
                      ? 'None found'
                      : data.experiences.map((e) => '${e.designation} @ ${e.companyName}').join(' | '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncProjects,
                onChanged: data.projects.isEmpty ? null : (v) => setS(() => syncProjects = v == true),
                title: Text('Projects & Builds (${data.projects.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  data.projects.isEmpty
                      ? 'None found'
                      : data.projects.map((p) => p.title).join(' | '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncEdu,
                onChanged: data.educations.isEmpty ? null : (v) => setS(() => syncEdu = v == true),
                title: Text('Education & Studies (${data.educations.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  data.educations.isEmpty
                      ? 'None found'
                      : data.educations.map((ed) => '${ed.degreeName} · ${ed.instituteName}${ed.passingYear != null ? " (${ed.passingYear})" : ""}').join(' | '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncCerts,
                onChanged: (data.certsOnlyCount + data.achievementsCount) == 0 ? null : (v) => setS(() => syncCerts = v == true),
                title: Text('Certifications & Achievements (${data.certsOnlyCount + data.achievementsCount})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  (data.certsOnlyCount + data.achievementsCount) == 0
                      ? 'None found'
                      : data.certifications.where((c) => c.kind != 'online_profile').map((c) => c.title).take(4).join(' | '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: syncLinks,
                onChanged: data.links.isEmpty ? null : (v) => setS(() => syncLinks = v == true),
                title: Text('Links & Online Profiles (${data.links.length})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: Text(
                  data.links.isEmpty
                      ? 'None found'
                      : data.links.map((l) => '${l.platform}: ${l.url}').join('\n'),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addSkillDialog() async {
    final skillsCatalog = ref.read(taxonomyProvider).value?.skills ?? const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Python', 'Java', 'AWS', 'SQL'];
    String selectedSkill = skillsCatalog.isNotEmpty ? skillsCatalog.first : 'Flutter';
    String prof = 'intermediate';
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Add Key Skill',
          primaryLabel: 'Add Skill',
          saving: saving,
          maxWidth: 440,
          onSave: () async {
            if (selectedSkill.trim().isEmpty) return;
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).addSkill(selectedSkill, prof),
              successMsg: 'Skill "$selectedSkill" added!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Select or Type Skill *',
                value: selectedSkill,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                prefixIcon: LucideIcons.award,
                options: skillsCatalog.map((s) => NaukriSelectOption(value: s, label: s)).toList(),
                onChanged: (v) => setS(() => selectedSkill = v ?? selectedSkill),
              ),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Proficiency Level',
                value: prof,
                options: const [
                  NaukriSelectOption(value: 'beginner', label: 'Beginner'),
                  NaukriSelectOption(value: 'intermediate', label: 'Intermediate'),
                  NaukriSelectOption(value: 'expert', label: 'Expert'),
                ],
                onChanged: (v) => setS(() => prof = v ?? 'intermediate'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _itSkillDialog({CandidateItSkill? existing}) async {
    final skillsCatalog = ref.read(taxonomyProvider).value?.skills ?? const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Python', 'Java', 'Docker', 'Kubernetes'];
    String skillName = existing?.skillName ?? (skillsCatalog.isNotEmpty ? skillsCatalog.first : 'Flutter');
    final versionCtrl = TextEditingController(text: existing?.version ?? '');
    int lastUsed = existing?.lastUsedYear ?? DateTime.now().year;
    final totalMos = existing?.experienceMonths ?? 24;
    int expYrs = totalMos ~/ 12;
    int expMos = totalMos % 12;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: existing == null ? 'Add IT Skill & Version' : 'Edit IT Skill',
          primaryLabel: existing == null ? 'Save IT Skill' : 'Update IT Skill',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [versionCtrl],
          onSave: () async {
            if (skillName.trim().isEmpty) return;
            setS(() => saving = true);
            final payload = {
              'skill_name': skillName.trim(),
              'version': versionCtrl.text.trim(),
              'last_used_year': lastUsed,
              'experience_months': (expYrs * 12) + expMos,
            };
            await _runModalSave(
              dialogContext: ctx,
              task: () => existing == null
                  ? ref.read(seekerRepositoryProvider).addItSkill(payload)
                  : ref.read(seekerRepositoryProvider).updateItSkill(existing.id, payload),
              successMsg: existing == null ? 'IT Skill saved!' : 'IT Skill updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'IT Skill / Software *',
                value: skillName,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                prefixIcon: LucideIcons.cpu,
                options: skillsCatalog.map((s) => NaukriSelectOption(value: s, label: s)).toList(),
                onChanged: (v) => setS(() => skillName = v ?? skillName),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: versionCtrl, decoration: const InputDecoration(labelText: 'Version (e.g. 3.27)'))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Last Used Year',
                      value: lastUsed,
                      options: List.generate(25, (i) => DateTime.now().year - i)
                          .map((y) => NaukriSelectOption(value: y, label: '$y'))
                          .toList(),
                      onChanged: (v) => setS(() => lastUsed = v ?? lastUsed),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Exp (Years)',
                      value: expYrs,
                      options: List.generate(26, (i) => NaukriSelectOption(value: i, label: '$i Years')),
                      onChanged: (v) => setS(() => expYrs = v ?? 0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Months',
                      value: expMos,
                      options: List.generate(12, (i) => NaukriSelectOption(value: i, label: '$i Months')),
                      onChanged: (v) => setS(() => expMos = v ?? 0),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _experienceDialog({CandidateExperience? existing}) async {
    final compCtrl = TextEditingController(text: existing?.companyName ?? '');
    final desigCtrl = TextEditingController(text: existing?.designation ?? '');
    final ctcCtrl = TextEditingController(text: existing != null && existing.annualCtcAmount > 0 ? existing.annualCtcAmount.toStringAsFixed(0) : '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    final tax = ref.read(taxonomyProvider).value;
    final depts = tax?.departments ?? const ['Engineering - Software & QA', 'Product Management', 'Data Science & Analytics'];
    final inds = tax?.industries ?? const ['Software Product & SaaS', 'FinTech & Banking', 'IT Services & Consulting'];
    final allSkills = tax?.skills ?? const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Python'];

    String empType = existing?.employmentType ?? 'full_time';
    String dept = existing?.departmentName.isNotEmpty == true ? existing!.departmentName : depts.first;
    String ind = existing?.industryName.isNotEmpty == true ? existing!.industryName : inds.first;
    bool current = existing?.isCurrent ?? true;
    DateTime startDate = existing?.startDate ?? DateTime(DateTime.now().year - 2, 1, 1);
    DateTime? endDate = existing?.endDate;
    int noticeDays = existing?.noticePeriodDays ?? 30;
    List<String> skillsUsed = List<String>.from(existing?.skillsUsed ?? const []);
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: existing == null ? 'Add Employment / Experience' : 'Edit Employment',
          primaryLabel: existing == null ? 'Save Role' : 'Update Role',
          saving: saving,
          maxWidth: 560,
          managedDisposables: [compCtrl, desigCtrl, ctcCtrl, descCtrl],
          onSave: () async {
            if (compCtrl.text.trim().isEmpty || desigCtrl.text.trim().isEmpty) {
              _toast('Designation and Company Name are required.', isError: true);
              return;
            }
            setS(() => saving = true);
            final payload = {
              'company_name': compCtrl.text.trim(),
              'designation': desigCtrl.text.trim(),
              'employment_type': empType,
              'department_name': dept,
              'industry_name': ind,
              'annual_ctc_amount': num.tryParse(ctcCtrl.text.trim()) ?? 0,
              'is_current': current,
              'start_date': startDate.toIso8601String().split('T').first,
              'end_date': !current && endDate != null ? endDate!.toIso8601String().split('T').first : null,
              'notice_period_days': current ? noticeDays : null,
              'skills_used': skillsUsed,
              'description': descCtrl.text.trim(),
            };
            await _runModalSave(
              dialogContext: ctx,
              task: () => existing == null
                  ? ref.read(seekerRepositoryProvider).addExperience(payload)
                  : ref.read(seekerRepositoryProvider).updateExperience(existing.id, payload),
              successMsg: existing == null ? 'Employment saved!' : 'Employment updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Employment Type',
                      value: empType,
                      options: const [
                        NaukriSelectOption(value: 'full_time', label: 'Full Time'),
                        NaukriSelectOption(value: 'internship', label: 'Internship'),
                        NaukriSelectOption(value: 'contract', label: 'Contract'),
                        NaukriSelectOption(value: 'part_time', label: 'Part Time'),
                        NaukriSelectOption(value: 'freelance', label: 'Freelance'),
                      ],
                      onChanged: (v) => setS(() => empType = v ?? 'full_time'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: ctcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Annual Salary (INR)'))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: desigCtrl, decoration: const InputDecoration(labelText: 'Designation *'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: compCtrl, decoration: const InputDecoration(labelText: 'Company Name *'))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Department',
                      value: dept,
                      searchable: true,
                      allowCustom: true,
                      customBuilder: (s) => s,
                      options: depts.map((d) => NaukriSelectOption(value: d, label: d)).toList(),
                      onChanged: (v) => setS(() => dept = v ?? dept),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Industry',
                      value: ind,
                      searchable: true,
                      allowCustom: true,
                      customBuilder: (s) => s,
                      options: inds.map((i) => NaukriSelectOption(value: i, label: i)).toList(),
                      onChanged: (v) => setS(() => ind = v ?? ind),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: current,
                onChanged: (v) => setS(() => current = v == true),
                title: const Text('This is my current company', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                contentPadding: EdgeInsets.zero,
              ),
              Row(
                children: [
                  Expanded(
                    child: NaukriMonthYearField(
                      label: 'Joining Month & Year',
                      value: startDate,
                      allowClear: false,
                      onChanged: (d) {
                        if (d != null) setS(() => startDate = d);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: current
                        ? NaukriSelectField<int>(
                            label: 'Notice Period',
                            value: noticeDays,
                            options: const [
                              NaukriSelectOption(value: 0, label: 'Immediate'),
                              NaukriSelectOption(value: 15, label: '15 Days'),
                              NaukriSelectOption(value: 30, label: '30 Days'),
                              NaukriSelectOption(value: 60, label: '60 Days'),
                              NaukriSelectOption(value: 90, label: '90 Days'),
                            ],
                            onChanged: (v) => setS(() => noticeDays = v ?? 30),
                          )
                        : NaukriMonthYearField(
                            label: 'Worked Till',
                            value: endDate,
                            onChanged: (d) => setS(() => endDate = d),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              NaukriMultiSelectField(
                label: 'Key Skills Used',
                selectedValues: skillsUsed,
                options: allSkills,
                prefixIcon: LucideIcons.code,
                onChanged: (vals) => setS(() => skillsUsed = vals),
              ),
              const SizedBox(height: 12),
              TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Key Responsibilities & Quantified Impact')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addCareerBreakDialog() async {
    String reason = 'education_upskilling';
    DateTime start = DateTime(DateTime.now().year - 1, 1, 1);
    DateTime? end;
    bool ongoing = false;
    final descCtrl = TextEditingController();
    bool returner = true;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Add Career Break',
          primaryLabel: 'Save Break',
          saving: saving,
          maxWidth: 460,
          managedDisposables: [descCtrl],
          onSave: () async {
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).addCareerBreak({
                'reason': reason,
                'start_date': start.toIso8601String().split('T').first,
                'end_date': !ongoing && end != null ? end!.toIso8601String().split('T').first : null,
                'is_ongoing': ongoing,
                'is_current': ongoing,
                'description': descCtrl.text.trim(),
                'is_returner_eligible': returner,
              }),
              successMsg: 'Career break saved.',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Reason for Career Break',
                value: reason,
                options: const [
                  NaukriSelectOption(value: 'parenting_family', label: 'Parenting / Family Care'),
                  NaukriSelectOption(value: 'education_upskilling', label: 'Upskilling / Higher Education'),
                  NaukriSelectOption(value: 'medical_health', label: 'Health / Medical'),
                  NaukriSelectOption(value: 'layoff_restructuring', label: 'Layoff / Restructuring'),
                  NaukriSelectOption(value: 'entrepreneurship', label: 'Entrepreneurship / Venture'),
                ],
                onChanged: (v) => setS(() => reason = v ?? 'education_upskilling'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriMonthYearField(
                      label: 'Break Start',
                      value: start,
                      allowClear: false,
                      onChanged: (d) {
                        if (d != null) setS(() => start = d);
                      },
                    ),
                  ),
                  if (!ongoing) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: NaukriMonthYearField(
                        label: 'Break End',
                        value: end,
                        onChanged: (d) => setS(() => end = d),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: ongoing,
                onChanged: (v) => setS(() => ongoing = v == true),
                title: const Text('Currently on this break', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
              ),
              TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Context / Courses Completed (Optional)')),
              CheckboxListTile(
                value: returner,
                onChanged: (v) => setS(() => returner = v == true),
                title: const Text('Open to Career Returner Programs', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _educationDialog({CandidateEducation? existing}) async {
    final institutesCatalog = ref.read(taxonomyProvider).value?.institutes ?? const ['IIT Bombay', 'IIT Delhi', 'NIT Trichy', 'BITS Pilani', 'VIT Vellore', 'SRM Institute'];
    String level = existing?.level ?? 'graduation';
    String courseType = existing?.courseType ?? 'full_time';
    String gradeType = existing?.gradeType ?? 'cgpa';
    String degree = existing?.degreeName ?? 'B.Tech / B.E.';
    String spec = existing?.specialization ?? 'Computer Science & Engineering';
    String institute = existing?.instituteName ?? '';
    String boardName = existing?.boardName ?? 'CBSE';
    String medium = existing?.medium ?? 'English';
    int startYear = existing?.startYear ?? 2020;
    int passYear = existing?.passingYear ?? 2024;
    final gradeCtrl = TextEditingController(text: existing?.gradeValue ?? '8.5 CGPA');
    bool tier1 = existing?.isTier1Institute ?? false;
    bool saving = false;

    const degreeOptions = [
      'B.Tech / B.E.',
      'BCA',
      'B.Sc IT / Computer Science',
      'B.Com',
      'BBA',
      'M.Tech / M.E.',
      'MCA',
      'MBA / PGDM',
      'M.Sc',
      'Ph.D. / Doctorate',
      'Diploma',
      'Class XII / Senior Secondary',
      'Class X / Secondary',
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: existing == null ? 'Add Education' : 'Edit Education',
          primaryLabel: existing == null ? 'Save Education' : 'Update Education',
          saving: saving,
          maxWidth: 540,
          managedDisposables: [gradeCtrl],
          onSave: () async {
            if (institute.trim().isEmpty && level != '10th' && level != '12th') {
              _toast('University / Institute is required.', isError: true);
              return;
            }
            setS(() => saving = true);
            final payload = {
              'level': level,
              'degree_name': degree.trim(),
              'specialization': spec.trim(),
              'institute_name': institute.trim().isEmpty ? boardName : institute.trim(),
              'is_tier1_institute': tier1,
              'course_type': courseType,
              'start_year': startYear,
              'passing_year': passYear,
              'board_name': (level == '10th' || level == '12th') ? boardName : '',
              'medium': (level == '10th' || level == '12th') ? medium : '',
              'grade_type': gradeType,
              'grade_value': gradeCtrl.text.trim(),
            };
            await _runModalSave(
              dialogContext: ctx,
              task: () => existing == null
                  ? ref.read(seekerRepositoryProvider).addEducation(payload)
                  : ref.read(seekerRepositoryProvider).updateEducation(existing.id, payload),
              successMsg: existing == null ? 'Education saved!' : 'Education updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Education Level',
                      value: level,
                      options: const [
                        NaukriSelectOption(value: 'doctorate', label: 'Doctorate / PhD'),
                        NaukriSelectOption(value: 'post_graduation', label: 'Post Graduation / Masters'),
                        NaukriSelectOption(value: 'graduation', label: 'Graduation / Bachelors'),
                        NaukriSelectOption(value: 'diploma', label: 'Diploma'),
                        NaukriSelectOption(value: '12th', label: 'Class 12th'),
                        NaukriSelectOption(value: '10th', label: 'Class 10th'),
                      ],
                      onChanged: (v) => setS(() => level = v ?? 'graduation'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Course Type',
                      value: courseType,
                      options: const [
                        NaukriSelectOption(value: 'full_time', label: 'Full Time'),
                        NaukriSelectOption(value: 'part_time', label: 'Part Time'),
                        NaukriSelectOption(value: 'distance', label: 'Correspondence / Distance'),
                      ],
                      onChanged: (v) => setS(() => courseType = v ?? 'full_time'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (level == '10th' || level == '12th') ...[
                Row(
                  children: [
                    Expanded(
                      child: NaukriSelectField<String>(
                        label: 'Education Board',
                        value: boardName,
                        allowCustom: true,
                        customBuilder: (s) => s,
                        options: ['CBSE', 'ICSE', 'State Board', 'IB', 'NIOS']
                            .map((b) => NaukriSelectOption(value: b, label: b))
                            .toList(),
                        onChanged: (v) => setS(() => boardName = v ?? 'CBSE'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NaukriSelectField<String>(
                        label: 'School Medium',
                        value: medium,
                        allowCustom: true,
                        customBuilder: (s) => s,
                        options: ['English', 'Hindi', 'Regional']
                            .map((m) => NaukriSelectOption(value: m, label: m))
                            .toList(),
                        onChanged: (v) => setS(() => medium = v ?? 'English'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ] else ...[
                NaukriSelectField<String>(
                  label: 'Course / Degree *',
                  value: degree,
                  searchable: true,
                  allowCustom: true,
                  customBuilder: (s) => s,
                  options: degreeOptions.map((d) => NaukriSelectOption(value: d, label: d)).toList(),
                  onChanged: (v) => setS(() => degree = v ?? degree),
                ),
                const SizedBox(height: 12),
                NaukriSelectField<String>(
                  label: 'Specialization / Stream',
                  value: spec,
                  searchable: true,
                  allowCustom: true,
                  customBuilder: (s) => s,
                  options: [
                    'Computer Science & Engineering',
                    'Information Technology',
                    'Electronics & Communication',
                    'Data Science & AI',
                    'Finance & Accounting',
                    'Marketing',
                    'Human Resources',
                    'Mechanical Engineering',
                  ].map((s) => NaukriSelectOption(value: s, label: s)).toList(),
                  onChanged: (v) => setS(() => spec = v ?? spec),
                ),
                const SizedBox(height: 12),
                NaukriSelectField<String>(
                  label: 'University / Institute *',
                  value: institute.isEmpty ? null : institute,
                  hint: 'Search IIT, NIT, BITS or enter your college',
                  searchable: true,
                  allowCustom: true,
                  customBuilder: (s) => s,
                  prefixIcon: LucideIcons.graduationCap,
                  options: institutesCatalog.map((i) => NaukriSelectOption(value: i, label: i)).toList(),
                  onChanged: (v) => setS(() {
                    institute = v ?? '';
                    if (institute.contains('IIT') || institute.contains('IIM') || institute.contains('NIT') || institute.contains('BITS')) {
                      tier1 = true;
                    }
                  }),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Starting Year',
                      value: startYear,
                      options: List.generate(40, (i) => DateTime.now().year - i)
                          .map((y) => NaukriSelectOption(value: y, label: '$y'))
                          .toList(),
                      onChanged: (v) => setS(() => startYear = v ?? startYear),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<int>(
                      label: 'Passing Year',
                      value: passYear,
                      options: List.generate(45, (i) => DateTime.now().year + 5 - i)
                          .map((y) => NaukriSelectOption(value: y, label: '$y'))
                          .toList(),
                      onChanged: (v) => setS(() => passYear = v ?? passYear),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Grading System',
                      value: gradeType,
                      options: const [
                        NaukriSelectOption(value: 'cgpa', label: 'CGPA (Scale of 10)'),
                        NaukriSelectOption(value: 'percentage', label: 'Percentage (%)'),
                        NaukriSelectOption(value: 'pass', label: 'Course Requires Pass'),
                      ],
                      onChanged: (v) => setS(() => gradeType = v ?? 'cgpa'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: gradeCtrl, decoration: const InputDecoration(labelText: 'Marks / CGPA'))),
                ],
              ),
              if (level != '10th' && level != '12th') ...[
                const SizedBox(height: 6),
                CheckboxListTile(
                  value: tier1,
                  onChanged: (v) => setS(() => tier1 = v == true),
                  title: const Text('Premier / Tier-1 Institute (IIT/NIT/IIM/BITS/IIIT)', style: TextStyle(fontSize: 13)),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _projectDialog({CandidateProject? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final roleCtrl = TextEditingController(text: existing?.roleName ?? 'Lead Developer');
    final clientCtrl = TextEditingController(text: existing?.clientName ?? '');
    final urlCtrl = TextEditingController(text: existing?.projectUrl ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    final allSkills = ref.read(taxonomyProvider).value?.skills ?? const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Python'];
    String status = existing?.status ?? 'finished';
    String associatedWith = existing?.associatedWith.isNotEmpty == true ? existing!.associatedWith : 'Employment';
    String teamSize = existing?.teamSize.isNotEmpty == true ? existing!.teamSize : '2-5';
    DateTime? start = existing?.startDate;
    DateTime? end = existing?.endDate;
    List<String> techStack = List<String>.from(existing?.techStack ?? const []);
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: existing == null ? 'Add Project & Portfolio Link' : 'Edit Project',
          primaryLabel: existing == null ? 'Save Project' : 'Update Project',
          saving: saving,
          maxWidth: 540,
          managedDisposables: [titleCtrl, roleCtrl, clientCtrl, urlCtrl, descCtrl],
          onSave: () async {
            if (titleCtrl.text.trim().isEmpty) {
              _toast('Project Title is required.', isError: true);
              return;
            }
            setS(() => saving = true);
            final payload = {
              'title': titleCtrl.text.trim(),
              'role_name': roleCtrl.text.trim(),
              'client_name': clientCtrl.text.trim(),
              'associated_with': associatedWith,
              'team_size': teamSize,
              'start_date': start?.toIso8601String().split('T').first,
              'end_date': status == 'finished' && end != null ? end!.toIso8601String().split('T').first : null,
              'status': status,
              'tech_stack': techStack,
              'project_url': urlCtrl.text.trim().isEmpty ? null : urlCtrl.text.trim(),
              'description': descCtrl.text.trim(),
            };
            await _runModalSave(
              dialogContext: ctx,
              task: () => existing == null
                  ? ref.read(seekerRepositoryProvider).addProject(payload)
                  : ref.read(seekerRepositoryProvider).updateProject(existing.id, payload),
              successMsg: existing == null ? 'Project saved!' : 'Project updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Project Title *')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Tag with',
                      value: associatedWith,
                      options: const [
                        NaukriSelectOption(value: 'Employment', label: 'Employment'),
                        NaukriSelectOption(value: 'Education', label: 'College / Academic'),
                        NaukriSelectOption(value: 'Independent', label: 'Independent / Open Source'),
                      ],
                      onChanged: (v) => setS(() => associatedWith = v ?? 'Employment'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Status',
                      value: status,
                      options: const [
                        NaukriSelectOption(value: 'finished', label: 'Finished'),
                        NaukriSelectOption(value: 'in_progress', label: 'In Progress'),
                      ],
                      onChanged: (v) => setS(() => status = v ?? 'finished'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Your Role'))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Team Size',
                      value: teamSize,
                      options: const [
                        NaukriSelectOption(value: '1', label: 'Solo (1)'),
                        NaukriSelectOption(value: '2-5', label: '2–5 Members'),
                        NaukriSelectOption(value: '6-15', label: '6–15 Members'),
                        NaukriSelectOption(value: '15+', label: '15+ Cross-Functional'),
                      ],
                      onChanged: (v) => setS(() => teamSize = v ?? '2-5'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriMonthYearField(
                      label: 'Worked From',
                      value: start,
                      onChanged: (d) => setS(() => start = d),
                    ),
                  ),
                  if (status == 'finished') ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: NaukriMonthYearField(
                        label: 'Worked Till',
                        value: end,
                        onChanged: (d) => setS(() => end = d),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: clientCtrl, decoration: const InputDecoration(labelText: 'Client / Organization')),
              const SizedBox(height: 12),
              NaukriMultiSelectField(
                label: 'Tech Stack Used',
                selectedValues: techStack,
                options: allSkills,
                prefixIcon: LucideIcons.layers,
                onChanged: (vals) => setS(() => techStack = vals),
              ),
              const SizedBox(height: 12),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'GitHub / Live Demo URL')),
              const SizedBox(height: 12),
              TextField(controller: descCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Architecture & Business Outcome')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _certificationDialog({CandidateCertification? existing}) async {
    String kind = existing?.kind ?? 'certification';
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final issuerCtrl = TextEditingController(text: existing?.issuer ?? '');
    final credCtrl = TextEditingController(text: existing?.credentialId ?? '');
    final urlCtrl = TextEditingController(text: existing?.url ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    DateTime? issuedAt = existing?.issuedAt;
    DateTime? expiresAt = existing?.expiresAt;
    bool noExpiry = existing?.expiresAt == null;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: existing == null ? 'Add Certification, Award or Profile' : 'Edit Accomplishment',
          primaryLabel: existing == null ? 'Save' : 'Update',
          saving: saving,
          maxWidth: 500,
          managedDisposables: [titleCtrl, issuerCtrl, credCtrl, urlCtrl, descCtrl],
          onSave: () async {
            if (titleCtrl.text.trim().isEmpty) {
              _toast('Title is required.', isError: true);
              return;
            }
            setS(() => saving = true);
            final payload = {
              'kind': kind,
              'title': titleCtrl.text.trim(),
              'issuer': issuerCtrl.text.trim(),
              'credential_id': credCtrl.text.trim().isEmpty ? null : credCtrl.text.trim(),
              'url': urlCtrl.text.trim().isEmpty ? null : urlCtrl.text.trim(),
              'issued_at': issuedAt?.toIso8601String().split('T').first,
              'expires_at': (!noExpiry && expiresAt != null) ? expiresAt!.toIso8601String().split('T').first : null,
              'description': descCtrl.text.trim(),
            };
            await _runModalSave(
              dialogContext: ctx,
              task: () => existing == null
                  ? ref.read(seekerRepositoryProvider).addCertification(payload)
                  : ref.read(seekerRepositoryProvider).updateCertification(existing.id, payload),
              successMsg: existing == null ? 'Accomplishment added!' : 'Accomplishment updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<String>(
                label: 'Accomplishment Type',
                value: kind,
                options: const [
                  NaukriSelectOption(value: 'certification', label: 'Certification (AWS, Google, Azure...)'),
                  NaukriSelectOption(value: 'online_profile', label: 'Online Profile (GitHub, LinkedIn, Portfolio)'),
                  NaukriSelectOption(value: 'award', label: 'Award / Hackathon Win'),
                  NaukriSelectOption(value: 'patent', label: 'Patent'),
                  NaukriSelectOption(value: 'publication', label: 'Publication / White Paper'),
                ],
                onChanged: (v) => setS(() => kind = v ?? 'certification'),
              ),
              const SizedBox(height: 12),
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title * (e.g. AWS Solutions Architect / GitHub)')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: issuerCtrl, decoration: const InputDecoration(labelText: 'Issuer / Platform'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: credCtrl, decoration: const InputDecoration(labelText: 'Credential ID (Optional)'))),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriMonthYearField(
                      label: 'Issued Date',
                      value: issuedAt,
                      onChanged: (d) => setS(() => issuedAt = d),
                    ),
                  ),
                  if (!noExpiry) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: NaukriMonthYearField(
                        label: 'Expires Date',
                        value: expiresAt,
                        onChanged: (d) => setS(() => expiresAt = d),
                      ),
                    ),
                  ],
                ],
              ),
              CheckboxListTile(
                value: noExpiry,
                onChanged: (v) => setS(() => noExpiry = v == true),
                title: const Text('This credential does not expire', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
              ),
              TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Verification / Profile URL')),
              const SizedBox(height: 12),
              TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Notes (Optional)')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editCampusModal(CandidateProfile cp) async {
    final c = Map<String, dynamic>.from(cp.campusDetails);
    final examCtrl = TextEditingController(text: c['competitive_exam']?.toString() ?? '');
    final codingCtrl = TextEditingController(text: c['coding_profiles']?.toString() ?? '');
    final clubsCtrl = TextEditingController(text: c['clubs_societies']?.toString() ?? '');
    DateTime? internAvail = DateTime.tryParse(c['internship_available_from']?.toString() ?? '');
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Competitive Exams, Clubs & Coding Handles',
          primaryLabel: 'Save Highlights',
          saving: saving,
          maxWidth: 480,
          managedDisposables: [examCtrl, codingCtrl, clubsCtrl],
          onSave: () async {
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).updateCandidateProfile({
                'campus_details': {
                  'competitive_exam': examCtrl.text.trim(),
                  'coding_profiles': codingCtrl.text.trim(),
                  'clubs_societies': clubsCtrl.text.trim(),
                  'internship_available_from': internAvail?.toIso8601String().split('T').first,
                },
              }),
              successMsg: 'Campus & coding highlights updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: examCtrl, decoration: const InputDecoration(labelText: 'Competitive Exams & Ranks (GATE / CAT / JEE / GRE)')),
              const SizedBox(height: 12),
              TextField(controller: codingCtrl, decoration: const InputDecoration(labelText: 'Coding / Competitive Profiles (LeetCode, Codeforces, Kaggle)')),
              const SizedBox(height: 12),
              TextField(controller: clubsCtrl, decoration: const InputDecoration(labelText: 'College Clubs, Hackathons & Positions of Responsibility')),
              const SizedBox(height: 12),
              NaukriDatePickerField(
                label: 'Available for Full-Time / Internship From',
                value: internAvail,
                onChanged: (d) => setS(() => internAvail = d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editCareerPrefsModal(CandidateProfile cp) async {
    final tax = ref.read(taxonomyProvider).value;
    final inds = tax?.industries ?? const ['Software Product & SaaS', 'FinTech & Banking', 'IT Services & Consulting', 'E-Commerce & Retail', 'AI & DeepTech'];
    final depts = tax?.departments ?? const ['Engineering - Software & QA', 'Product Management', 'Data Science & Analytics', 'UX, Design & Architecture'];
    final allCities = tax?.cities ?? const ['Bengaluru', 'Hyderabad', 'Pune', 'Mumbai', 'Gurugram', 'Chennai', 'Remote'];

    final prefs = Map<String, dynamic>.from(cp.careerPrefs);
    String ind = prefs['desired_industry']?.toString() ?? inds.first;
    String dept = prefs['desired_department']?.toString() ?? depts.first;
    final roleCtrl = TextEditingController(text: prefs['desired_role']?.toString() ?? '');
    String jobType = prefs['desired_job_type']?.toString() ?? 'Permanent';
    String empType = prefs['desired_employment']?.toString() ?? 'Full Time';
    String shift = prefs['preferred_shift']?.toString() ?? 'Day / Flexible';
    final modes = Set<String>.from(cp.preferredWorkModes);
    List<String> selectedCities = List<String>.from(cp.preferredCityNames);
    bool relocate = cp.openToRelocate;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Desired Career Profile & Job Preferences',
          subtitle: 'Used to rank matching jobs in Recommended & Home alerts.',
          primaryLabel: 'Save Preferences',
          saving: saving,
          maxWidth: 540,
          managedDisposables: [roleCtrl],
          onSave: () async {
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).updateCandidateProfile({
                'preferred_city_names': selectedCities,
                'preferred_work_modes': modes.isEmpty ? ['hybrid', 'wfh'] : modes.toList(),
                'open_to_relocate': relocate,
                'career_prefs': {
                  'desired_industry': ind,
                  'desired_department': dept,
                  'desired_role': roleCtrl.text.trim(),
                  'desired_job_type': jobType,
                  'desired_employment': empType,
                  'preferred_shift': shift,
                },
              }),
              successMsg: 'Career preferences updated!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NaukriSelectField<String>(
                label: 'Desired Industry',
                value: ind,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                options: inds.map((e) => NaukriSelectOption(value: e, label: e)).toList(),
                onChanged: (v) => setS(() => ind = v ?? ind),
              ),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Desired Department',
                value: dept,
                searchable: true,
                allowCustom: true,
                customBuilder: (s) => s,
                options: depts.map((e) => NaukriSelectOption(value: e, label: e)).toList(),
                onChanged: (v) => setS(() => dept = v ?? dept),
              ),
              const SizedBox(height: 12),
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Target Role (e.g. Staff Flutter Architect)')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Desired Job Type',
                      value: jobType,
                      options: const ['Permanent', 'Contractual', 'Internship']
                          .map((e) => NaukriSelectOption(value: e, label: e))
                          .toList(),
                      onChanged: (v) => setS(() => jobType = v ?? 'Permanent'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Employment Type',
                      value: empType,
                      options: const ['Full Time', 'Part Time']
                          .map((e) => NaukriSelectOption(value: e, label: e))
                          .toList(),
                      onChanged: (v) => setS(() => empType = v ?? 'Full Time'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Preferred Work Shift',
                value: shift,
                options: const [
                  NaukriSelectOption(value: 'Day / Flexible', label: 'Day / Flexible'),
                  NaukriSelectOption(value: 'Day Shift', label: 'Day Shift'),
                  NaukriSelectOption(value: 'Night Shift', label: 'Night Shift'),
                  NaukriSelectOption(value: 'US/EU Overlap', label: 'US / EU Overlap'),
                ],
                onChanged: (v) => setS(() => shift = v ?? 'Day / Flexible'),
              ),
              const SizedBox(height: 14),
              const Text('Preferred Work Modes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: const [('wfo', 'Office'), ('hybrid', 'Hybrid'), ('wfh', 'Remote / WFH')].map((p) {
                  return FilterChip(
                    label: Text(p.$2),
                    selected: modes.contains(p.$1),
                    onSelected: (v) => setS(() => v ? modes.add(p.$1) : modes.remove(p.$1)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              NaukriMultiSelectField(
                label: 'Preferred Work Locations (up to 10, +5% boost)',
                selectedValues: selectedCities,
                options: allCities,
                maxSelections: 10,
                prefixIcon: LucideIcons.mapPin,
                onChanged: (vals) => setS(() => selectedCities = vals),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                value: relocate,
                onChanged: (v) => setS(() => relocate = v),
                title: const Text('Open to Relocate (Domestic / International)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editPersonalDetailsModal(CandidateProfile cp) async {
    final p = Map<String, dynamic>.from(cp.personalDetails);
    String gender = p['gender']?.toString() ?? 'Prefer not to say';
    String marital = p['marital_status']?.toString() ?? 'Single / Unmarried';
    String category = p['category']?.toString() ?? 'Prefer not to say';
    DateTime? dob = DateTime.tryParse(p['dob']?.toString() ?? '');
    bool differentlyAbled = p['differently_abled'] == true;
    final hometownCtrl = TextEditingController(text: p['hometown']?.toString() ?? '');
    final pincodeCtrl = TextEditingController(text: p['pincode']?.toString() ?? '');
    final permitCtrl = TextEditingController(text: p['work_permit']?.toString() ?? 'India Authorized');
    List<String> languages = List<String>.from(p['languages'] as List? ?? const ['English (Fluent)', 'Hindi (Fluent)']);
    final divCtrl = TextEditingController(text: p['diversity_note']?.toString() ?? '');
    bool saving = false;

    const languageSuggestions = [
      'English (Fluent)',
      'English (Native)',
      'Hindi (Fluent)',
      'Hindi (Native)',
      'Telugu (Fluent)',
      'Tamil (Fluent)',
      'Kannada (Fluent)',
      'Marathi (Fluent)',
      'Bengali (Fluent)',
      'Gujarati (Fluent)',
      'German (Conversational)',
      'Japanese (Conversational)',
    ];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Personal Details, Diversity & Languages',
          primaryLabel: 'Save Personal Details',
          saving: saving,
          maxWidth: 520,
          managedDisposables: [hometownCtrl, pincodeCtrl, permitCtrl, divCtrl],
          onSave: () async {
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).updateCandidateProfile({
                'personal_details': {
                  'gender': gender,
                  'marital_status': marital,
                  'dob': dob?.toIso8601String().split('T').first,
                  'category': category,
                  'differently_abled': differentlyAbled,
                  'hometown': hometownCtrl.text.trim(),
                  'pincode': pincodeCtrl.text.trim(),
                  'work_permit': permitCtrl.text.trim(),
                  'languages': languages,
                  'diversity_note': divCtrl.text.trim(),
                },
              }),
              successMsg: 'Personal details saved!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Gender',
                      value: gender,
                      options: const ['Male', 'Female', 'Non-Binary', 'Prefer not to say']
                          .map((g) => NaukriSelectOption(value: g, label: g))
                          .toList(),
                      onChanged: (v) => setS(() => gender = v ?? 'Prefer not to say'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Marital Status',
                      value: marital,
                      options: const ['Single / Unmarried', 'Married', 'Divorced', 'Widowed', 'Prefer not to say']
                          .map((m) => NaukriSelectOption(value: m, label: m))
                          .toList(),
                      onChanged: (v) => setS(() => marital = v ?? 'Single / Unmarried'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NaukriDatePickerField(
                      label: 'Date of Birth',
                      value: dob,
                      firstDate: DateTime(1955),
                      lastDate: DateTime(2012),
                      onChanged: (d) => setS(() => dob = d),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NaukriSelectField<String>(
                      label: 'Category',
                      value: category,
                      options: const ['General', 'OBC', 'SC', 'ST', 'Prefer not to say']
                          .map((c) => NaukriSelectOption(value: c, label: c))
                          .toList(),
                      onChanged: (v) => setS(() => category = v ?? 'Prefer not to say'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: hometownCtrl, decoration: const InputDecoration(labelText: 'Hometown / Permanent City'))),
                  const SizedBox(width: 10),
                  SizedBox(width: 130, child: TextField(controller: pincodeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pincode'))),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: permitCtrl, decoration: const InputDecoration(labelText: 'Work Permit / Countries Authorized')),
              const SizedBox(height: 12),
              NaukriMultiSelectField(
                label: 'Languages Known & Proficiency',
                selectedValues: languages,
                options: languageSuggestions,
                prefixIcon: LucideIcons.languages,
                onChanged: (vals) => setS(() => languages = vals),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value: differentlyAbled,
                onChanged: (v) => setS(() => differentlyAbled = v),
                title: const Text('Differently Abled (PwD / Accommodation eligible)', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
              ),
              TextField(controller: divCtrl, decoration: const InputDecoration(labelText: 'Diversity / Veteran / Career Returner Tag (Optional)')),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addBlockedCompanyDialog() async {
    final ctrl = TextEditingController();
    bool saving = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => NaukriFormDialog(
          title: 'Block Company or Domain',
          primaryLabel: 'Block Company',
          saving: saving,
          maxWidth: 420,
          managedDisposables: [ctrl],
          onSave: () async {
            if (ctrl.text.trim().isEmpty) return;
            setS(() => saving = true);
            await _runModalSave(
              dialogContext: ctx,
              task: () => ref.read(seekerRepositoryProvider).addBlockedCompany(ctrl.text),
              successMsg: 'Blocked "${ctrl.text.trim()}" from your profile!',
              onErrorRestore: () => setS(() => saving = false),
            );
          },
          child: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Company name or domain (e.g. acme.com)')),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.icon, required this.child, this.trailing});
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final isMobile = Breakpoints.isMobile(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 17, color: NaukriColors.primaryBlue),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(fontSize: isMobile ? 14.5 : 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                ?trailing,
              ],
            ),
            const Divider(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// Clean full-width profile entry container keeping mobile titles & descriptions
/// readable without cramped ListTile trailing columns.
class _ProfileEntryTile extends StatelessWidget {
  const _ProfileEntryTile({
    required this.title,
    required this.subtitle,
    this.badgeLabel,
    this.description = '',
    this.footnote,
    this.linkUrl,
    this.onEdit,
    required this.onDelete,
  });

  final String title;
  final String subtitle;
  final String? badgeLabel;
  final String description;
  final String? footnote;
  final String? linkUrl;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: NaukriColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (badgeLabel != null && badgeLabel!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: NaukriColors.primaryBlueTint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badgeLabel!,
                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                        ),
                      ),
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: NaukriColors.navyInk)),
                  ],
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  onPressed: onEdit,
                  icon: const Icon(LucideIcons.pencil, size: 15, color: NaukriColors.slateText),
                ),
              IconButton(
                tooltip: 'Delete',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                padding: EdgeInsets.zero,
                onPressed: onDelete,
                icon: const Icon(LucideIcons.trash2, size: 15, color: NaukriColors.rose),
              ),
            ],
          ),
          if (subtitle.trim().isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
          ],
          if (description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _ExpandableDescription(text: description.trim(), collapsedLines: 2),
          ],
          if (footnote != null && footnote!.trim().isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(footnote!, style: const TextStyle(fontSize: 11.5, color: NaukriColors.primaryBlue, fontWeight: FontWeight.w600)),
          ],
          if (linkUrl != null && linkUrl!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            InkWell(
              onTap: () => SecurityValidators.launchSafeUrl(context, linkUrl),
              child: Text(
                linkUrl!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: NaukriColors.primaryBlue, decoration: TextDecoration.underline),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Concise expandable paragraph widget so multi-line summaries & resume
/// descriptions stay compact and uncluttered on mobile screens.
class _ExpandableDescription extends StatefulWidget {
  const _ExpandableDescription({required this.text, this.collapsedLines = 2});
  final String text;
  final int collapsedLines;

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 105 || widget.text.contains('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          maxLines: (!long || _expanded) ? null : widget.collapsedLines,
          overflow: (!long || _expanded) ? TextOverflow.visible : TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.8, height: 1.45, color: NaukriColors.slateText),
        ),
        if (long) ...[
          const SizedBox(height: 3),
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Text(
              _expanded ? 'Show less' : 'Read more',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatMiniTile extends StatelessWidget {
  const _StatMiniTile(this.label, this.value, this.icon, this.color, {this.width = 142});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final trimmed = value.trim();
    final isPct = trimmed.endsWith('%');
    final parsedInt = int.tryParse(isPct ? trimmed.substring(0, trimmed.length - 1) : trimmed);
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: NaukriColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: NaukriColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 6),
          if (parsedInt != null)
            NaukriAnimatedCounter(
              value: parsedInt,
              builder: (_, v) => Text(
                isPct ? '$v%' : '$v',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
              ),
            )
          else
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
          Text(label, style: const TextStyle(fontSize: 11, color: NaukriColors.mutedText)),
        ],
      ),
    );
  }
}

class _MiniInfo extends StatelessWidget {
  const _MiniInfo(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: NaukriColors.mutedText),
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: const TextStyle(fontSize: 12.5, color: NaukriColors.slateText))),
      ],
    );
  }
}
