import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../shared/services/resume_smart_parser.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../../seeker/providers/seeker_providers.dart';

/// Guided 4-step Naukri Seeker & Campus Student onboarding wizard.
class SeekerOnboardingWizard extends ConsumerStatefulWidget {
  const SeekerOnboardingWizard({super.key});

  @override
  ConsumerState<SeekerOnboardingWizard> createState() => _SeekerOnboardingWizardState();
}

class _SeekerOnboardingWizardState extends ConsumerState<SeekerOnboardingWizard> {
  int _step = 0;
  bool _saving = false;

  String _workStatus = 'experienced';
  final _phoneCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Bengaluru');
  final _headlineCtrl = TextEditingController();
  final _designationCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _resumeTextCtrl = TextEditingController();

  double _expYears = 3;
  final _currentCtcCtrl = TextEditingController(text: '1200000');
  final _expectedCtcCtrl = TextEditingController(text: '1800000');
  int _noticeDays = 30;
  bool _servingNotice = false;
  bool _buyoutOk = true;
  final Set<String> _selectedSkills = {'Flutter', 'Dart', 'Supabase', 'PostgreSQL'};
  final Set<String> _preferredCities = {'Bengaluru', 'Remote'};
  final Set<String> _workModes = {'hybrid', 'wfh'};
  String? _uploadedFileName;
  ParsedResumeData? _parsedResume;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _cityCtrl.dispose();
    _headlineCtrl.dispose();
    _designationCtrl.dispose();
    _companyCtrl.dispose();
    _resumeTextCtrl.dispose();
    _currentCtcCtrl.dispose();
    _expectedCtcCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadResume() async {
    final client = ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;

    setState(() => _saving = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'doc', 'docx', 'txt'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final check = SecurityValidators.validateUploadFile(
        fileName: file.name,
        bytes: bytes,
        kind: UploadKind.resume,
      );
      if (!check.isValid) {
        showAppSnackBar(check.error ?? 'Invalid resume file.', isError: true);
        return;
      }

      final tax = ref.read(taxonomyProvider).value;
      // Extract & store full sections into profile FIRST, compress toward ~30 KB, then upload.
      final res = await ref.read(seekerRepositoryProvider).uploadResume(
            title: 'Onboarding Resume',
            fileName: file.name,
            bytes: bytes,
            parsedText: _resumeTextCtrl.text.trim(),
            applyToProfile: true,
            skillCatalog: tax?.skills ?? const [],
            cityCatalog: tax?.cities ?? const [],
          );
      final parsed = res['parsed_data'];
      final compLabel = res['compression_label']?.toString() ?? '';
      await ref.read(authControllerProvider.notifier).reloadSession(force: true);
      ref.invalidate(seekerProfileBundleProvider);

      if (mounted && parsed is ParsedResumeData) {
        setState(() {
          _uploadedFileName = '$compLabel · ${file.name}';
          _parsedResume = parsed;
          if (parsed.skills.isNotEmpty) _selectedSkills.addAll(parsed.skills);
          if (parsed.detectedYears != null && parsed.detectedYears! > 0) _expYears = parsed.detectedYears!.clamp(0, 25);
          if (parsed.experiences.isEmpty && parsed.educations.isNotEmpty && (parsed.detectedYears ?? 0) <= 0) {
            _workStatus = 'fresher';
          }
          if ((parsed.phone ?? '').isNotEmpty && _phoneCtrl.text.trim().isEmpty) {
            _phoneCtrl.text = parsed.phone!;
          }
          if ((parsed.city ?? '').isNotEmpty) {
            _cityCtrl.text = parsed.city!;
          }
          if ((parsed.currentDesignation ?? '').isNotEmpty && _designationCtrl.text.trim().isEmpty) {
            _designationCtrl.text = parsed.currentDesignation!;
          }
          if ((parsed.currentCompany ?? '').isNotEmpty && _companyCtrl.text.trim().isEmpty) {
            _companyCtrl.text = parsed.currentCompany!;
          }
          if (_resumeTextCtrl.text.trim().isEmpty && parsed.rawText.isNotEmpty) {
            _resumeTextCtrl.text = parsed.rawText.length > 600 ? parsed.rawText.substring(0, 600) : parsed.rawText;
          }
          if (_headlineCtrl.text.trim().isEmpty && (parsed.headline ?? '').isNotEmpty) {
            _headlineCtrl.text = parsed.headline!;
          }
        });
        showAppSnackBar(
          'Extracted & saved to profile (${parsed.skills.length} skills, '
          '${parsed.experiences.length} exp, ${parsed.projects.length} projects, '
          '${parsed.educations.length} studies) · Compressed $compLabel',
        );
      }
    } catch (e) {
      showAppSnackBar('Upload error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _parseResumeText({
    int? resumeId,
    String? storagePath,
    String? seedText,
    List<String> extractedLinks = const [],
    List<String> skillCatalog = const [],
    List<String> cityCatalog = const [],
  }) async {
    final text = (seedText ?? _resumeTextCtrl.text).trim();
    if (text.isEmpty && storagePath == null && resumeId == null) return;
    setState(() => _saving = true);
    try {
      Map<String, dynamic> serverData = const {};
      try {
        final resp = await ref.read(supabaseClientProvider).functions.invoke(
              'parse-resume',
              body: {
                'resume_id': ?resumeId,
                'storage_path': ?storagePath,
                if (text.isNotEmpty) 'raw_text': text,
                'apply_to_profile': false,
              },
            );
        if (resp.data is Map) serverData = Map<String, dynamic>.from(resp.data as Map);
      } catch (_) {}

      final tax = ref.read(taxonomyProvider).value;
      final bestText = text.length >= (serverData['extracted_preview']?.toString().length ?? 0)
          ? text
          : serverData['extracted_preview']?.toString() ?? text;
      final parsed = ResumeSmartParser.parse(
        bestText,
        extractedLinks: extractedLinks,
        skillCatalog: {...skillCatalog, ...(tax?.skills ?? const []), ...List<String>.from(serverData['detected_skills'] ?? const [])}.toList(),
        cityCatalog: {...cityCatalog, ...(tax?.cities ?? const [])}.toList(),
      );

      final ownerUid = ref.read(supabaseClientProvider).auth.currentUser?.id;
      if (resumeId != null && ownerUid != null) {
        try {
          await ref.read(supabaseClientProvider).from('candidate_resumes').update({
            'parsed_json': parsed.toParsedJson(),
          }).eq('id', resumeId).eq('user_id', ownerUid);
        } catch (_) {}
      }

      if (mounted) {
        setState(() {
          _parsedResume = parsed;
          if (parsed.skills.isNotEmpty) _selectedSkills.addAll(parsed.skills);
          if (parsed.detectedYears != null && parsed.detectedYears! > 0) _expYears = parsed.detectedYears!.clamp(0, 25);
          if (parsed.experiences.isEmpty && parsed.educations.isNotEmpty && (parsed.detectedYears ?? 0) <= 0) {
            _workStatus = 'fresher';
          }
          if ((parsed.phone ?? '').isNotEmpty && _phoneCtrl.text.trim().isEmpty) {
            _phoneCtrl.text = parsed.phone!;
          }
          if ((parsed.city ?? '').isNotEmpty) {
            _cityCtrl.text = parsed.city!;
          }
          if ((parsed.currentDesignation ?? '').isNotEmpty && _designationCtrl.text.trim().isEmpty) {
            _designationCtrl.text = parsed.currentDesignation!;
          }
          if ((parsed.currentCompany ?? '').isNotEmpty && _companyCtrl.text.trim().isEmpty) {
            _companyCtrl.text = parsed.currentCompany!;
          }
          if (_resumeTextCtrl.text.trim().isEmpty && parsed.rawText.isNotEmpty) {
            _resumeTextCtrl.text = parsed.rawText.length > 600 ? parsed.rawText.substring(0, 600) : parsed.rawText;
          }
          if (_headlineCtrl.text.trim().isEmpty && (parsed.headline ?? '').isNotEmpty) {
            _headlineCtrl.text = parsed.headline!;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Extracted ${parsed.wordCount} words: '
              '${parsed.skills.length} skills, '
              '${parsed.experiences.length} exp, '
              '${parsed.projects.length} projects, '
              '${parsed.educations.length} education, '
              '${parsed.certifications.length} certs/links!',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Smart parse notice: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _finishOnboarding() async {
    final client = ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;
    if (uid == null) {
      showAppSnackBar('Session expired. Please sign in again.', isError: true);
      if (mounted) context.go('/auth');
      return;
    }
    setState(() => _saving = true);

    try {
      if (_phoneCtrl.text.trim().isNotEmpty) {
        await client.from('profiles').update({'phone': _phoneCtrl.text.trim()}).eq('id', uid);
      }

      await client.from('candidate_profiles').upsert({
        'user_id': uid,
        'work_status': _workStatus,
        'headline': _headlineCtrl.text.trim().isEmpty
            ? (_workStatus == 'fresher'
                ? 'Campus Graduate | ${_selectedSkills.take(4).join(" · ")}'
                : '${_designationCtrl.text.trim().isEmpty ? "Software Engineer" : _designationCtrl.text.trim()} | ${_expYears.toInt()}+ Yrs')
            : _headlineCtrl.text.trim(),
        'current_designation': _designationCtrl.text.trim(),
        'current_company': _companyCtrl.text.trim(),
        'total_experience_months': _workStatus == 'fresher' ? 0 : (_expYears * 12).round(),
        'current_ctc_amount': num.tryParse(_currentCtcCtrl.text.trim()) ?? 0,
        'expected_ctc_amount': num.tryParse(_expectedCtcCtrl.text.trim()) ?? 0,
        'notice_period_days': _noticeDays,
        'is_serving_notice': _servingNotice,
        'notice_buyout_negotiable': _buyoutOk,
        'current_city_name': _cityCtrl.text.trim(),
        'preferred_city_names': _preferredCities.toList(),
        'preferred_work_modes': _workModes.toList(),
        'profile_refreshed_at': DateTime.now().toIso8601String(),
      });

      for (final sk in _selectedSkills) {
        await client.from('candidate_skills').upsert(
          {'user_id': uid, 'skill_name': sk, 'proficiency': 'intermediate'},
          onConflict: 'user_id,skill_name',
        );
      }

      if (_parsedResume != null) {
        await ref.read(seekerRepositoryProvider).applyParsedResumeToProfile(
              _parsedResume!,
              applyIdentity: false,
              applySummary: true,
              applySkills: false,
              applyExperiences: true,
              applyProjects: true,
              applyEducations: true,
              applyCertifications: true,
              applyLinks: true,
            );
      }

      await ref.read(authControllerProvider.notifier).reloadSession();
      ref.invalidate(seekerProfileBundleProvider);
      if (mounted) context.go('/seeker/profile');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save profile: $e'), backgroundColor: NaukriColors.rose),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final taxonomy = ref.watch(taxonomyProvider).value;
    final allSkills = taxonomy?.skills ?? ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Python', 'Java', 'AWS', 'SQL'];
    final allCities = taxonomy?.cities ?? ['Bengaluru', 'Hyderabad', 'Pune', 'Mumbai', 'Gurugram', 'Chennai', 'Remote'];

    return Scaffold(
      appBar: AppBar(
        title: const NaukriBrandLogo(portalLabel: 'PROFILE SETUP', compact: true),
        actions: [
          TextButton(
            onPressed: () => context.go('/seeker'),
            child: Text(
              (MediaQuery.sizeOf(context).width < 420 || MediaQuery.textScalerOf(context).scale(1) > 1.3)
                  ? 'Skip'
                  : 'Skip for now',
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
              if (context.mounted) context.go('/auth');
            },
            icon: const Icon(LucideIcons.logOut, size: 18),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LinearProgressIndicator(
                      value: (_step + 1) / 4,
                      backgroundColor: NaukriColors.hairline,
                      color: NaukriColors.primaryBlue,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    const SizedBox(height: 16),
                    Text('Step ${_step + 1} of 4', style: const TextStyle(color: NaukriColors.primaryBlue, fontWeight: FontWeight.w700, fontSize: 12)),
                    const SizedBox(height: 6),
                    if (_step == 0) ...[
                      Text('Tell us about your work status', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 14),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                            value: 'experienced',
                            label: FittedBox(fit: BoxFit.scaleDown, child: Text('Experienced Pro', maxLines: 1)),
                            icon: Icon(LucideIcons.briefcase, size: 16),
                          ),
                          ButtonSegment(
                            value: 'fresher',
                            label: FittedBox(fit: BoxFit.scaleDown, child: Text('Fresher / Campus', maxLines: 1)),
                            icon: Icon(LucideIcons.graduationCap, size: 16),
                          ),
                        ],
                        selected: {_workStatus},
                        onSelectionChanged: (s) => setState(() => _workStatus = s.first),
                      ),
                      const SizedBox(height: 16),
                      TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'Current City', prefixIcon: Icon(LucideIcons.mapPin, size: 18))),
                      const SizedBox(height: 12),
                      TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile Number (Masked until you consent)')),
                    ] else if (_step == 1) ...[
                      Text('Upload Resume & Smart Skill Extraction', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: _saving ? null : _pickAndUploadResume,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: NaukriColors.primaryBlueTint.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: NaukriColors.primaryBlue.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            children: [
                              const Icon(LucideIcons.upload, size: 32, color: NaukriColors.primaryBlue),
                              const SizedBox(height: 8),
                              Text(
                                _uploadedFileName ?? 'Upload Resume PDF / DOCX (Stored privately with RLS)',
                                style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.navyInk),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _resumeTextCtrl,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Paste Resume Summary / Text (Optional Smart Parser)',
                          hintText: 'Paste highlights to auto-detect skills & YOE via Supabase Edge Function...',
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _saving ? null : () => _parseResumeText(),
                        icon: const Icon(LucideIcons.sparkles, size: 16),
                        label: const Text('Run Deep Resume Extractor'),
                      ),
                      if (_parsedResume != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: NaukriColors.emeraldTint.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: NaukriColors.emerald.withValues(alpha: 0.35)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Auto-Extracted Sections Ready for Your Profile:',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: NaukriColors.navyInk),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  if ((_parsedResume!.fullName ?? '').isNotEmpty) Chip(label: Text('Name: ${_parsedResume!.fullName}')),
                                  if ((_parsedResume!.summary ?? '').isNotEmpty) const Chip(label: Text('Summary Ready')),
                                  Chip(label: Text('${_parsedResume!.skills.length} Skills')),
                                  Chip(label: Text('${_parsedResume!.experiences.length} Experiences')),
                                  Chip(label: Text('${_parsedResume!.projects.length} Projects')),
                                  Chip(label: Text('${_parsedResume!.educations.length} Education')),
                                  Chip(label: Text('${_parsedResume!.certsOnlyCount + _parsedResume!.achievementsCount} Certs & Awards')),
                                  Chip(label: Text('${_parsedResume!.links.length} Online Links')),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ] else if (_step == 2) ...[
                      Text('Experience, Compensation & Notice Period', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 14),
                      TextField(controller: _headlineCtrl, decoration: const InputDecoration(labelText: 'Resume Headline (e.g. Senior Flutter & Supabase Engineer)')),
                      const SizedBox(height: 12),
                      if (_workStatus == 'experienced') ...[
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final f1 = TextField(controller: _designationCtrl, decoration: const InputDecoration(labelText: 'Current Designation'));
                            final f2 = TextField(controller: _companyCtrl, decoration: const InputDecoration(labelText: 'Current Company'));
                            if (c.maxWidth < 460) {
                              return Column(children: [f1, const SizedBox(height: 12), f2]);
                            }
                            return Row(children: [Expanded(child: f1), const SizedBox(width: 12), Expanded(child: f2)]);
                          },
                        ),
                        const SizedBox(height: 12),
                        Text('Total Experience: ${_expYears.toInt()} Years', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Slider(value: _expYears, min: 0, max: 25, divisions: 25, onChanged: (v) => setState(() => _expYears = v)),
                        LayoutBuilder(
                          builder: (ctx, c) {
                            final f1 = TextField(controller: _currentCtcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Current Annual CTC (INR)'));
                            final f2 = TextField(controller: _expectedCtcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Expected Annual CTC (INR)'));
                            if (c.maxWidth < 460) {
                              return Column(children: [f1, const SizedBox(height: 12), f2]);
                            }
                            return Row(children: [Expanded(child: f1), const SizedBox(width: 12), Expanded(child: f2)]);
                          },
                        ),
                        const SizedBox(height: 12),
                        NaukriSelectField<int>(
                          label: 'Notice Period',
                          value: _noticeDays,
                          options: const [
                            NaukriSelectOption(value: 0, label: 'Immediate Joiner'),
                            NaukriSelectOption(value: 15, label: '15 Days or less'),
                            NaukriSelectOption(value: 30, label: '1 Month (30 Days)'),
                            NaukriSelectOption(value: 60, label: '2 Months (60 Days)'),
                            NaukriSelectOption(value: 90, label: '3 Months (90 Days)'),
                          ],
                          onChanged: (v) => setState(() => _noticeDays = v ?? 30),
                        ),
                        CheckboxListTile(
                          value: _servingNotice,
                          onChanged: (v) => setState(() => _servingNotice = v == true),
                          title: const Text('Currently serving notice period'),
                          contentPadding: EdgeInsets.zero,
                        ),
                        CheckboxListTile(
                          value: _buyoutOk,
                          onChanged: (v) => setState(() => _buyoutOk = v == true),
                          title: const Text('Open to Notice Period Buyout'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ] else ...[
                        const Text('Fresher mode enabled! Highlight your strongest skills & preferred cities in the next step.'),
                      ],
                    ] else ...[
                      Text('Key Skills & Job Preferences', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 12),
                      const Text('Select Key Skills', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: allSkills.take(24).map((s) {
                          final sel = _selectedSkills.contains(s);
                          return FilterChip(
                            label: Text(s),
                            selected: sel,
                            onSelected: (v) => setState(() => v ? _selectedSkills.add(s) : _selectedSkills.remove(s)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      const Text('Preferred Work Locations', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: allCities.take(12).map((c) {
                          final sel = _preferredCities.contains(c);
                          return FilterChip(
                            label: Text(c),
                            selected: sel,
                            onSelected: (v) => setState(() => v ? _preferredCities.add(c) : _preferredCities.remove(c)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                      const Text('Preferred Work Modes', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: ['wfo', 'hybrid', 'wfh'].map((m) {
                          final sel = _workModes.contains(m);
                          return FilterChip(
                            label: Text(m.toUpperCase()),
                            selected: sel,
                            onSelected: (v) => setState(() => v ? _workModes.add(m) : _workModes.remove(m)),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        if (_step > 0)
                          OutlinedButton(
                            onPressed: _saving ? null : () => setState(() => _step--),
                            child: const Text('Back'),
                          ),
                        const Spacer(),
                        FilledButton(
                          onPressed: _saving
                              ? null
                              : (_step < 3 ? () => setState(() => _step++) : _finishOnboarding),
                          style: FilledButton.styleFrom(
                            backgroundColor: _step == 3 ? NaukriColors.emerald : NaukriColors.primaryBlue,
                          ),
                          child: Text(_saving ? 'Saving...' : (_step < 3 ? 'Continue' : 'Launch My Naukri Dashboard')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
