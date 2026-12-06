import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_widgets.dart';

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
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx', 'txt'],
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;

    final client = ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;

    setState(() => _saving = true);
    try {
      final safeName = file.name.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_$safeName';
      await client.storage.from('resumes').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      final inserted = await client
          .from('candidate_resumes')
          .insert({
            'user_id': uid,
            'title': 'Onboarding Resume',
            'storage_path': path,
            'file_name': file.name,
            'file_size_bytes': bytes.length,
            'parsed_text': _resumeTextCtrl.text.trim(),
            'is_default': true,
          })
          .select()
          .single();

      setState(() => _uploadedFileName = file.name);
      // Automatically extract text & skills directly from uploaded PDF/DOCX/TXT in Supabase Storage
      await _parseResumeText(resumeId: (inserted['id'] as num).toInt(), storagePath: path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload error: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _parseResumeText({int? resumeId, String? storagePath}) async {
    final text = _resumeTextCtrl.text.trim();
    if (text.isEmpty && storagePath == null && resumeId == null) return;
    setState(() => _saving = true);
    try {
      final resp = await ref.read(supabaseClientProvider).functions.invoke(
            'parse-resume',
            body: {
              'resume_id': ?resumeId,
              'storage_path': ?storagePath,
              'raw_text': text,
              'apply_to_profile': false,
            },
          );
      final data = resp.data is Map ? Map<String, dynamic>.from(resp.data as Map) : null;
      if (data != null && mounted) {
        final detected = List<String>.from(data['detected_skills'] ?? const []);
        final yrs = (data['detected_years'] as num?)?.toDouble();
        final preview = data['extracted_preview']?.toString() ?? '';
        final headline = data['suggested_headline']?.toString() ?? '';
        setState(() {
          _selectedSkills.addAll(detected);
          if (yrs != null && yrs > 0) _expYears = yrs;
          if (_resumeTextCtrl.text.trim().isEmpty && preview.isNotEmpty) {
            _resumeTextCtrl.text = preview;
          }
          if (_headlineCtrl.text.trim().isEmpty && headline.isNotEmpty) {
            _headlineCtrl.text = headline;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detected.isNotEmpty
                  ? 'Extracted ${data['word_count'] ?? 0} words & detected ${detected.length} skills (${detected.take(5).join(", ")})!'
                  : 'Resume uploaded (${data['word_count'] ?? 0} words extracted). Add/select key skills on Step 4.',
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
    setState(() => _saving = true);
    final client = ref.read(supabaseClientProvider);
    final uid = client.auth.currentUser?.id;
    if (uid == null) return;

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

      await ref.read(authControllerProvider.notifier).reloadSession();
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
                          ButtonSegment(value: 'experienced', label: Text('Experienced Professional'), icon: Icon(LucideIcons.briefcase, size: 16)),
                          ButtonSegment(value: 'fresher', label: Text('Fresher / Campus Student'), icon: Icon(LucideIcons.graduationCap, size: 16)),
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
                        label: const Text('Run Smart Resume Parser'),
                      ),
                    ] else if (_step == 2) ...[
                      Text('Experience, Compensation & Notice Period', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 14),
                      TextField(controller: _headlineCtrl, decoration: const InputDecoration(labelText: 'Resume Headline (e.g. Senior Flutter & Supabase Engineer)')),
                      const SizedBox(height: 12),
                      if (_workStatus == 'experienced') ...[
                        Row(
                          children: [
                            Expanded(child: TextField(controller: _designationCtrl, decoration: const InputDecoration(labelText: 'Current Designation'))),
                            const SizedBox(width: 12),
                            Expanded(child: TextField(controller: _companyCtrl, decoration: const InputDecoration(labelText: 'Current Company'))),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('Total Experience: ${_expYears.toInt()} Years', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Slider(value: _expYears, min: 0, max: 25, divisions: 25, onChanged: (v) => setState(() => _expYears = v)),
                        Row(
                          children: [
                            Expanded(child: TextField(controller: _currentCtcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Current Annual CTC (INR)'))),
                            const SizedBox(width: 12),
                            Expanded(child: TextField(controller: _expectedCtcCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Expected Annual CTC (INR)'))),
                          ],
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
