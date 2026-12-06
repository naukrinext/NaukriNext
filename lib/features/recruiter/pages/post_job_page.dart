import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class PostJobPage extends ConsumerStatefulWidget {
  const PostJobPage({super.key, this.editJobId, this.cloneJobId, this.initialJob});

  final int? editJobId;
  final int? cloneJobId;
  final JobPosting? initialJob;

  @override
  ConsumerState<PostJobPage> createState() => _PostJobPageState();
}

class _PostJobPageState extends ConsumerState<PostJobPage> {
  static const _perkOptions = [
    'Health Insurance',
    'ESOPs / Equity',
    'Flexible Hours',
    'WFH Setup Stipend',
    'Performance Bonus',
    'Relocation Bonus',
    'Learning Budget',
    'Free Meals & Cab',
    '5-Day Work Week',
  ];

  static const _diversityOptions = [
    'Women Returnees',
    'Freshers Welcome',
    'LGBTQ+ Inclusive',
    'PwD Friendly',
    'Armed Forces Veterans',
  ];

  static const _educationOptions = [
    'Any Graduate',
    'B.Tech / B.E.',
    'BCA / B.Sc IT',
    'MCA / M.Tech',
    'MBA / PGDM',
    'Ph.D. / Doctorate',
  ];

  static const _employmentOptions = [
    ('full_time', 'Full Time'),
    ('part_time', 'Part Time'),
    ('contract', 'Contract'),
    ('internship', 'Internship'),
  ];

  static const _currencyOptions = ['INR', 'USD', 'AED', 'EUR'];

  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _roleCatCtrl = TextEditingController(text: 'Software Development');
  final _clientCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Bengaluru, Remote');
  final _openingsCtrl = TextEditingController(text: '2');
  final _salMinCtrl = TextEditingController(text: '1400000');
  final _salMaxCtrl = TextEditingController(text: '2400000');
  final _descCtrl = TextEditingController();
  final _respCtrl = TextEditingController();
  final _mustSkillsCtrl = TextEditingController(text: 'Flutter, Dart, Supabase, PostgreSQL');
  final _goodSkillsCtrl = TextEditingController(text: 'CI/CD, System Design');
  final _extUrlCtrl = TextEditingController();

  static const _shiftOptions = [
    'Day Shift',
    'Flexible Shift',
    'Morning Shift',
    'Evening / US Overlap',
    'Night Shift',
    'Rotational Shift',
  ];

  // Walk-in details controllers & date pickers
  final _walkinVenueCtrl = TextEditingController();
  final _walkinTimeCtrl = TextEditingController(text: '10:00 AM – 4:00 PM');
  final _walkinContactCtrl = TextEditingController();
  final _walkinDocsCtrl = TextEditingController(text: '2 copies of Resume, Government Photo ID');
  DateTime? _walkinStartDate = DateTime.now().add(const Duration(days: 3));
  DateTime? _walkinEndDate = DateTime.now().add(const Duration(days: 4));

  String _jobType = 'standard';
  String _employmentType = 'full_time';
  String _workMode = 'hybrid';
  String _workShift = 'Day Shift';
  String _department = 'Engineering - Software & QA';
  String _industry = 'Software Product & SaaS';
  String _currency = 'INR';
  RangeValues _expRange = const RangeValues(2, 6);
  int _noticeMaxDays = 60;
  int _autoRefreshDays = 0;
  DateTime? _applicationDeadline;
  int? _gradYearMin;
  int? _gradYearMax;
  bool _relocationAssistance = false;
  bool _visaSponsored = false;
  bool _premierInstitutesOnly = false;
  bool _buyoutSupported = true;
  bool _blindHiring = false;
  bool _hideSalary = false;
  bool _showPreview = false;
  bool _posting = false;
  bool _loadingExisting = false;

  List<String> _cities = ['Bengaluru', 'Remote'];
  List<String> _mustSkills = ['Flutter', 'Dart', 'Supabase', 'PostgreSQL'];
  List<String> _goodSkills = ['CI/CD', 'System Design'];

  final Set<String> _selectedPerks = {'Health Insurance'};
  final Set<String> _selectedDiversity = {};
  final Set<String> _selectedEdu = {'Any Graduate'};

  final List<Map<String, dynamic>> _screeningQuestions = [
    {
      'question_text': 'Are you comfortable working in our specified work mode & location?',
      'question_type': 'yes_no',
      'options': ['Yes', 'No'],
      'is_knockout': true,
      'expected_rule': {'expected': 'Yes'},
    },
  ];

  bool get _isEditing => widget.editJobId != null || (widget.initialJob != null && widget.cloneJobId == null);

  @override
  void initState() {
    super.initState();
    if (widget.initialJob != null) {
      _hydrateFromJob(widget.initialJob!, cloneMode: widget.cloneJobId != null);
      _loadScreeningQuestions(widget.initialJob!.id);
    } else if (widget.editJobId != null) {
      Future.microtask(() => _fetchAndHydrate(widget.editJobId!, cloneMode: false));
    } else if (widget.cloneJobId != null) {
      Future.microtask(() => _fetchAndHydrate(widget.cloneJobId!, cloneMode: true));
    }
  }

  @override
  void didUpdateWidget(covariant PostJobPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialJob != null &&
        (widget.initialJob?.id != oldWidget.initialJob?.id || widget.cloneJobId != oldWidget.cloneJobId)) {
      _hydrateFromJob(widget.initialJob!, cloneMode: widget.cloneJobId != null);
      _loadScreeningQuestions(widget.initialJob!.id);
    } else if (widget.editJobId != null && widget.editJobId != oldWidget.editJobId) {
      Future.microtask(() => _fetchAndHydrate(widget.editJobId!, cloneMode: false));
    } else if (widget.cloneJobId != null && widget.cloneJobId != oldWidget.cloneJobId) {
      Future.microtask(() => _fetchAndHydrate(widget.cloneJobId!, cloneMode: true));
    }
  }

  void _applyTemplate({
    required String title,
    required String department,
    required String roleCategory,
    required List<String> mustSkills,
    required List<String> goodSkills,
    required RangeValues expRange,
    required int minSal,
    required int maxSal,
    required String summary,
    required String responsibilities,
  }) {
    setState(() {
      _titleCtrl.text = title;
      _department = department;
      _roleCatCtrl.text = roleCategory;
      _mustSkills = List<String>.from(mustSkills);
      _goodSkills = List<String>.from(goodSkills);
      _mustSkillsCtrl.text = mustSkills.join(', ');
      _goodSkillsCtrl.text = goodSkills.join(', ');
      _expRange = expRange;
      _salMinCtrl.text = '$minSal';
      _salMaxCtrl.text = '$maxSal';
      _descCtrl.text = summary;
      _respCtrl.text = responsibilities;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Applied "$title" blueprint — tweak & publish anytime.')),
    );
  }

  void _hydrateFromJob(JobPosting j, {bool cloneMode = false}) {
    _titleCtrl.text = cloneMode ? '${j.title} (Copy)' : j.title;
    _roleCatCtrl.text = j.roleCategory;
    _clientCtrl.text = j.clientOrgName ?? '';
    _cities = List<String>.from(j.cityNames);
    _cityCtrl.text = j.cityNames.join(', ');
    _openingsCtrl.text = j.openingsCount.toString();
    _salMinCtrl.text = j.salaryMin.toStringAsFixed(0);
    _salMaxCtrl.text = j.salaryMax.toStringAsFixed(0);
    _descCtrl.text = j.descriptionMd;
    _respCtrl.text = j.responsibilitiesMd;
    _mustSkills = List<String>.from(j.mustHaveSkills);
    _goodSkills = List<String>.from(j.goodToHaveSkills);
    _mustSkillsCtrl.text = j.mustHaveSkills.join(', ');
    _goodSkillsCtrl.text = j.goodToHaveSkills.join(', ');
    _extUrlCtrl.text = j.externalApplyUrl ?? '';
    _jobType = j.jobType;
    _employmentType = j.employmentType;
    _workMode = j.workMode;
    _workShift = j.workShift;
    _applicationDeadline = j.applicationDeadline;
    _relocationAssistance = j.relocationAssistance;
    _visaSponsored = j.visaSponsored;
    _premierInstitutesOnly = j.premierInstitutesOnly;
    _gradYearMin = j.graduationYearMin;
    _gradYearMax = j.graduationYearMax;
    _department = j.departmentName;
    _industry = j.industryName;
    _currency = _currencyOptions.contains(j.salaryCurrency) ? j.salaryCurrency : 'INR';
    _expRange = RangeValues(
      (j.expMinMonths / 12).clamp(0, 25).toDouble(),
      (j.expMaxMonths / 12).clamp((j.expMinMonths / 12).clamp(0, 25), 25).toDouble(),
    );
    _noticeMaxDays = j.noticePeriodMaxDays;
    _autoRefreshDays = j.autoRefreshDays;
    _buyoutSupported = j.buyoutSupported;
    _blindHiring = j.blindHiring;
    _hideSalary = j.hideSalary;
    _selectedPerks
      ..clear()
      ..addAll(j.perks);
    _selectedDiversity
      ..clear()
      ..addAll(j.diversityTags);
    if (j.educationReqs.isNotEmpty) {
      _selectedEdu
        ..clear()
        ..addAll(j.educationReqs);
    }
    _walkinVenueCtrl.text = j.walkinDetails['venue']?.toString() ?? '';
    _walkinTimeCtrl.text = j.walkinDetails['time_window']?.toString() ?? '10:00 AM – 4:00 PM';
    _walkinStartDate = DateTime.tryParse(j.walkinDetails['start_date']?.toString() ?? '') ?? _walkinStartDate;
    _walkinEndDate = DateTime.tryParse(j.walkinDetails['end_date']?.toString() ?? '') ?? _walkinEndDate;
    _walkinContactCtrl.text = j.walkinDetails['contact']?.toString() ?? '';
    if (j.walkinDetails['docs'] != null) {
      _walkinDocsCtrl.text = j.walkinDetails['docs'].toString();
    }
  }

  Future<void> _fetchAndHydrate(int jobId, {bool cloneMode = false}) async {
    setState(() => _loadingExisting = true);
    try {
      final row = await ref.read(supabaseClientProvider).from('jobs').select('*, organizations(*)').eq('id', jobId).maybeSingle();
      if (row != null && mounted) {
        final job = JobPosting.fromMap(row);
        _hydrateFromJob(job, cloneMode: cloneMode);
      }
      await _loadScreeningQuestions(jobId);
    } finally {
      if (mounted) setState(() => _loadingExisting = false);
    }
  }

  Future<void> _loadScreeningQuestions(int jobId) async {
    try {
      final qs = await ref.read(supabaseClientProvider).from('job_screening_questions').select().eq('job_id', jobId).order('sort_order');
      if (mounted && (qs as List).isNotEmpty) {
        setState(() {
          _screeningQuestions
            ..clear()
            ..addAll(qs.map((e) => Map<String, dynamic>.from(e as Map)));
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _roleCatCtrl.dispose();
    _clientCtrl.dispose();
    _cityCtrl.dispose();
    _openingsCtrl.dispose();
    _salMinCtrl.dispose();
    _salMaxCtrl.dispose();
    _descCtrl.dispose();
    _respCtrl.dispose();
    _mustSkillsCtrl.dispose();
    _goodSkillsCtrl.dispose();
    _extUrlCtrl.dispose();
    _walkinVenueCtrl.dispose();
    _walkinTimeCtrl.dispose();
    _walkinContactCtrl.dispose();
    _walkinDocsCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _buildWalkinPayload() {
    if (_jobType != 'walk_in') return const {};
    final startStr = _walkinStartDate != null ? DateFormat('dd MMM yyyy').format(_walkinStartDate!) : '';
    final endStr = _walkinEndDate != null ? DateFormat('dd MMM yyyy').format(_walkinEndDate!) : '';
    final datePart = startStr.isEmpty ? '' : (endStr.isNotEmpty && endStr != startStr ? '$startStr – $endStr' : startStr);
    final schedule = [datePart, _walkinTimeCtrl.text.trim()].where((e) => e.isNotEmpty).join(' · ');
    return {
      'venue': _walkinVenueCtrl.text.trim(),
      'schedule': schedule,
      'time_window': _walkinTimeCtrl.text.trim(),
      'start_date': _walkinStartDate?.toIso8601String().split('T').first,
      'end_date': _walkinEndDate?.toIso8601String().split('T').first,
      'contact': _walkinContactCtrl.text.trim(),
      'docs': _walkinDocsCtrl.text.trim(),
    };
  }

  Future<void> _submit({bool saveAsDraft = false}) async {
    if (!saveAsDraft && !(_formKey.currentState?.validate() ?? false)) return;
    if (_titleCtrl.text.trim().length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a valid Job Title.')));
      return;
    }
    if (_mustSkills.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select at least 1 Must-Have Skill.')));
      return;
    }
    final extUrl = _extUrlCtrl.text.trim();
    if (extUrl.isNotEmpty && SecurityValidators.parseSafeExternalUri(extUrl) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('External Apply URL must be a valid http:// or https:// link.'), backgroundColor: NaukriColors.rose),
      );
      return;
    }
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;

    setState(() => _posting = true);
    try {
      final repo = ref.read(recruiterRepositoryProvider);
      final cities = _cities;
      final mustSkills = _mustSkills;
      final goodSkills = _goodSkills;
      final perksList = {..._selectedPerks, if (_buyoutSupported) 'Notice Buyout'}.toList();
      final openings = int.tryParse(_openingsCtrl.text.trim()) ?? 1;

      if (_isEditing) {
        final jobId = widget.initialJob?.id ?? widget.editJobId!;
        await repo.updateRecruiterJob({
          'p_job_id': jobId,
          'p_title': _titleCtrl.text.trim(),
          'p_department_name': _department,
          'p_industry_name': _industry,
          'p_role_category': _roleCatCtrl.text.trim().isEmpty ? _department : _roleCatCtrl.text.trim(),
          'p_employment_type': _employmentType,
          'p_work_mode': _workMode,
          'p_exp_min_months': (_expRange.start * 12).round(),
          'p_exp_max_months': (_expRange.end * 12).round(),
          'p_salary_min': num.tryParse(_salMinCtrl.text.trim()) ?? 0,
          'p_salary_max': num.tryParse(_salMaxCtrl.text.trim()) ?? 0,
          'p_salary_currency': _currency,
          'p_hide_salary': _hideSalary,
          'p_openings_count': openings.clamp(1, 999),
          'p_city_names': cities.isEmpty ? ['Remote'] : cities,
          'p_must_have_skills': mustSkills,
          'p_good_to_have_skills': goodSkills,
          'p_education_reqs': _selectedEdu.toList(),
          'p_description_md': _descCtrl.text.trim(),
          'p_responsibilities_md': _respCtrl.text.trim(),
          'p_perks': perksList,
          'p_diversity_tags': _selectedDiversity.toList(),
          'p_notice_period_max_days': _noticeMaxDays,
          'p_buyout_supported': _buyoutSupported,
          'p_blind_hiring': _blindHiring,
          'p_client_org_name': _clientCtrl.text.trim().isEmpty ? null : _clientCtrl.text.trim(),
          'p_external_apply_url': _extUrlCtrl.text.trim().isEmpty ? null : _extUrlCtrl.text.trim(),
          'p_walkin_details': _buildWalkinPayload(),
          'p_auto_refresh_days': _autoRefreshDays,
          'p_screening_questions': _screeningQuestions,
          'p_work_shift': _workShift,
          'p_application_deadline': _applicationDeadline?.toIso8601String().split('T').first,
          'p_relocation_assistance': _relocationAssistance,
          'p_visa_sponsored': _visaSponsored,
          'p_premier_institutes_only': _premierInstitutesOnly,
          'p_graduation_year_min': _gradYearMin,
          'p_graduation_year_max': _gradYearMax,
        });
      } else {
        await repo.postJobWithCredits({
          'p_org_id': org.id,
          'p_title': _titleCtrl.text.trim(),
          'p_department_name': _department,
          'p_industry_name': _industry,
          'p_role_category': _roleCatCtrl.text.trim().isEmpty ? _department : _roleCatCtrl.text.trim(),
          'p_job_type': _jobType,
          'p_employment_type': _jobType == 'internship' ? 'internship' : _employmentType,
          'p_work_mode': _workMode,
          'p_exp_min_months': (_expRange.start * 12).round(),
          'p_exp_max_months': (_expRange.end * 12).round(),
          'p_salary_min': num.tryParse(_salMinCtrl.text.trim()) ?? 0,
          'p_salary_max': num.tryParse(_salMaxCtrl.text.trim()) ?? 0,
          'p_salary_currency': _currency,
          'p_hide_salary': _hideSalary,
          'p_openings_count': openings.clamp(1, 999),
          'p_city_names': cities.isEmpty ? ['Remote'] : cities,
          'p_must_have_skills': mustSkills,
          'p_good_to_have_skills': goodSkills,
          'p_description_md': _descCtrl.text.trim(),
          'p_responsibilities_md': _respCtrl.text.trim(),
          'p_perks': perksList,
          'p_diversity_tags': _selectedDiversity.toList(),
          'p_notice_period_max_days': _noticeMaxDays,
          'p_buyout_supported': _buyoutSupported,
          'p_blind_hiring': _blindHiring,
          'p_client_org_name': _clientCtrl.text.trim().isEmpty ? null : _clientCtrl.text.trim(),
          'p_external_apply_url': _extUrlCtrl.text.trim().isEmpty ? null : _extUrlCtrl.text.trim(),
          'p_walkin_details': _buildWalkinPayload(),
          'p_screening_questions': _screeningQuestions,
          'p_education_reqs': _selectedEdu.toList(),
          'p_auto_refresh_days': _autoRefreshDays,
          'p_status': saveAsDraft ? 'draft' : 'active',
          'p_work_shift': _workShift,
          'p_application_deadline': _applicationDeadline?.toIso8601String().split('T').first,
          'p_relocation_assistance': _relocationAssistance,
          'p_visa_sponsored': _visaSponsored,
          'p_premier_institutes_only': _premierInstitutesOnly,
          'p_graduation_year_min': _gradYearMin,
          'p_graduation_year_max': _gradYearMax,
        });
      }

      ref.invalidate(recruiterOrgJobsProvider);
      ref.invalidate(recruiterCreditsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Job mandate updated successfully!'
                  : (saveAsDraft ? 'Saved as Draft (no credits spent).' : 'Job published & follower alerts sent!'),
            ),
          ),
        );
        context.go('/recruiter');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: NaukriColors.rose));
      }
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  JobPosting _buildPreviewJob(dynamic org) {
    final now = DateTime.now();
    return JobPosting(
      id: widget.initialJob?.id ?? 0,
      slug: 'preview',
      organizationId: org.id as int,
      companyName: org.name as String,
      companyRating: org.avgRating as num,
      companyReviewsCount: org.reviewsCount as int,
      companyKycStatus: org.kycStatus as String,
      jobType: _jobType,
      employmentType: _employmentType,
      workMode: _workMode,
      title: _titleCtrl.text.trim().isEmpty ? 'Role Title Preview' : _titleCtrl.text.trim(),
      departmentName: _department,
      industryName: _industry,
      roleCategory: _roleCatCtrl.text.trim(),
      expMinMonths: (_expRange.start * 12).round(),
      expMaxMonths: (_expRange.end * 12).round(),
      salaryMin: num.tryParse(_salMinCtrl.text.trim()) ?? 0,
      salaryMax: num.tryParse(_salMaxCtrl.text.trim()) ?? 0,
      salaryCurrency: _currency,
      hideSalary: _hideSalary,
      openingsCount: int.tryParse(_openingsCtrl.text.trim()) ?? 1,
      cityNames: _cities,
      mustHaveSkills: _mustSkills,
      goodToHaveSkills: _goodSkills,
      educationReqs: _selectedEdu.toList(),
      descriptionMd: _descCtrl.text.trim(),
      responsibilitiesMd: _respCtrl.text.trim(),
      perks: _selectedPerks.toList(),
      diversityTags: _selectedDiversity.toList(),
      noticePeriodMaxDays: _noticeMaxDays,
      buyoutSupported: _buyoutSupported,
      blindHiring: _blindHiring,
      externalApplyUrl: _extUrlCtrl.text.trim().isEmpty ? null : _extUrlCtrl.text.trim(),
      walkinDetails: _buildWalkinPayload(),
      workShift: _workShift,
      applicationDeadline: _applicationDeadline,
      relocationAssistance: _relocationAssistance,
      visaSponsored: _visaSponsored,
      premierInstitutesOnly: _premierInstitutesOnly,
      graduationYearMin: _gradYearMin,
      graduationYearMax: _gradYearMax,
      lastRecruiterActivityAt: now,
      publishedAt: now,
    );
  }

  @override
  Widget build(BuildContext context) {
    final org = ref.watch(authControllerProvider).activeOrg;
    if (org == null) {
      return const Center(child: Text('Setup an Employer Workspace first.'));
    }
    if (_loadingExisting) {
      return const Center(child: CircularProgressIndicator());
    }

    final taxonomy = ref.watch(taxonomyProvider).value;
    final tier = Breakpoints.of(context);
    final pad = tier == ScreenTier.mobile ? 12.0 : 20.0;

    final departments = <String>{
      'Engineering - Software & QA',
      'Product Management',
      'Data Science & Analytics',
      'UX, Design & Architecture',
      'Sales & Business Development',
      'Human Resources',
      ...?taxonomy?.departments,
      _department,
    }.toList();

    final industries = <String>{
      'Software Product & SaaS',
      'IT Services & Consulting',
      'FinTech & Banking',
      'E-Commerce & Quick Commerce',
      'AI & DeepTech',
      ...?taxonomy?.industries,
      _industry,
    }.toList();

    final suggestedCities = taxonomy?.cities ?? const ['Bengaluru', 'Hyderabad', 'Pune', 'Mumbai', 'Delhi NCR', 'Chennai', 'Remote'];
    final suggestedSkills = taxonomy?.skills ?? const ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'React', 'Node.js', 'Python', 'AWS', 'Kubernetes', 'TypeScript'];

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: Material(
            color: NaukriColors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: NaukriColors.hairline),
            ),
            child: Padding(
              padding: EdgeInsets.all(tier == ScreenTier.mobile ? 16 : 24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isEditing
                                  ? 'Edit Job Requisition #${widget.initialJob?.id ?? widget.editJobId}'
                                  : (widget.cloneJobId != null ? 'Clone Requisition #${widget.cloneJobId}' : 'Post a New Job (Naukri Classify & RMS)'),
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 4),
                            const Text('Use 1-click role templates, structured CTC, diversity tags, knockout screening & live card preview.', style: TextStyle(fontSize: 12.5, color: NaukriColors.slateText)),
                          ],
                        ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() => _showPreview = !_showPreview),
                          icon: Icon(_showPreview ? LucideIcons.eyeOff : LucideIcons.eye, size: 15),
                          label: Text(_showPreview ? 'Hide Preview' : 'Preview Card'),
                        ),
                      ],
                    ),
                    if (_showPreview) ...[
                      const SizedBox(height: 14),
                      NaukriJobCard(job: _buildPreviewJob(org), onTap: () {}),
                    ],
                    if (!_isEditing && widget.cloneJobId == null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: NaukriColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: NaukriColors.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('1-Click Role Blueprints (Fast Start)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ActionChip(
                                  avatar: const Icon(LucideIcons.smartphone, size: 14, color: NaukriColors.primaryBlue),
                                  label: const Text('Flutter Architect'),
                                  onPressed: () => _applyTemplate(
                                    title: 'Staff Flutter & Supabase Architect',
                                    department: 'Engineering - Software & QA',
                                    roleCategory: 'Mobile Engineering',
                                    mustSkills: ['Flutter', 'Dart', 'Supabase', 'PostgreSQL', 'Riverpod'],
                                    goodSkills: ['WebAssembly', 'CI/CD', 'Figma'],
                                    expRange: const RangeValues(4, 8),
                                    minSal: 2400000,
                                    maxSal: 3800000,
                                    summary: 'Architect high-throughput responsive Flutter apps across web, Android & iOS backed by Supabase PostgreSQL.',
                                    responsibilities: 'Own mobile architecture, optimize render frames, review PRs & partner with Product.',
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(LucideIcons.server, size: 14, color: NaukriColors.emerald),
                                  label: const Text('Backend SDE-2'),
                                  onPressed: () => _applyTemplate(
                                    title: 'Senior Backend Platform Engineer (Go / Postgres)',
                                    department: 'Engineering - Software & QA',
                                    roleCategory: 'Backend Architecture',
                                    mustSkills: ['Go', 'PostgreSQL', 'Microservices', 'AWS', 'Docker'],
                                    goodSkills: ['Kubernetes', 'Kafka', 'Redis'],
                                    expRange: const RangeValues(3, 6),
                                    minSal: 2000000,
                                    maxSal: 3400000,
                                    summary: 'Build resilient distributed APIs, search indexing pipelines, and multi-tenant data stores.',
                                    responsibilities: 'Design low-latency SQL schemas, maintain 99.99% SLAs & lead incident postmortems.',
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(LucideIcons.compass, size: 14, color: NaukriColors.purple),
                                  label: const Text('Product Manager'),
                                  onPressed: () => _applyTemplate(
                                    title: 'Senior Product Manager · B2B SaaS Growth',
                                    department: 'Product Management',
                                    roleCategory: 'Product Strategy',
                                    mustSkills: ['Product Strategy', 'SQL', 'User Research', 'A/B Testing', 'Roadmapping'],
                                    goodSkills: ['Figma', 'Mixpanel', 'PLG'],
                                    expRange: const RangeValues(4, 8),
                                    minSal: 2600000,
                                    maxSal: 4200000,
                                    summary: 'Drive recruiter workflow adoption, activation funnels, and AI matching experiences end-to-end.',
                                    responsibilities: 'Write crisp PRDs, align engineering & design squads, and own quarterly retention KPIs.',
                                  ),
                                ),
                                ActionChip(
                                  avatar: const Icon(LucideIcons.sparkles, size: 14, color: NaukriColors.coralAccent),
                                  label: const Text('AI / ML Engineer'),
                                  onPressed: () => _applyTemplate(
                                    title: 'Applied AI & LLM Systems Engineer',
                                    department: 'Data Science & Analytics',
                                    roleCategory: 'AI & Machine Learning',
                                    mustSkills: ['Python', 'PyTorch', 'LLMs', 'RAG', 'PostgreSQL'],
                                    goodSkills: ['pgvector', 'FastAPI', 'Eval Pipelines'],
                                    expRange: const RangeValues(2, 6),
                                    minSal: 2200000,
                                    maxSal: 3800000,
                                    summary: 'Productionize semantic search, resume parsing & ranking evaluation workflows at scale.',
                                    responsibilities: 'Fine-tune retrieval pipelines, measure latency/quality tradeoffs & ship guardrails.',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),

                    // Job Format
                    if (!_isEditing) ...[
                      const Text('1. Job Classification & Format', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const [
                          ('standard', 'Standard (1 Credit)'),
                          ('hot_vacancy', 'Hot Vacancy Boost'),
                          ('walk_in', 'Walk-In Drive'),
                          ('internship', 'Campus Internship'),
                          ('confidential', 'Confidential / Stealth'),
                        ].map((pair) {
                          return ChoiceChip(
                            label: Text(pair.$2),
                            selected: _jobType == pair.$1,
                            onSelected: (_) => setState(() {
                              _jobType = pair.$1;
                              if (_jobType == 'internship') _employmentType = 'internship';
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 16),
                    ],

                    const Text('2. Role, Department & Openings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(labelText: 'Job Title / Designation *', hintText: 'e.g. Senior Flutter & Supabase Engineer'),
                      validator: (v) => (v == null || v.trim().length < 3) ? 'Enter job title (min 3 chars)' : null,
                    ),
                    const SizedBox(height: 12),
                    if (org.isAgency || _jobType == 'confidential') ...[
                      TextFormField(
                        controller: _clientCtrl,
                        decoration: const InputDecoration(labelText: 'Client Organization Name / Stealth Showcase Label'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    _ResponsivePair(
                      first: TextFormField(
                        controller: _roleCatCtrl,
                        decoration: const InputDecoration(labelText: 'Role Category', hintText: 'e.g. Mobile / Full-Stack Engineering'),
                      ),
                      second: TextFormField(
                        controller: _openingsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Number of Vacancies / Openings *'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: NaukriSelectField<String>(
                        label: 'Employment Type',
                        value: _employmentType,
                        options: _employmentOptions.map((e) => NaukriSelectOption(value: e.$1, label: e.$2)).toList(),
                        onChanged: (v) => setState(() => _employmentType = v ?? 'full_time'),
                      ),
                      second: NaukriSelectField<String>(
                        label: 'Work Mode',
                        value: _workMode,
                        options: const [
                          NaukriSelectOption(value: 'wfo', label: 'Work from Office'),
                          NaukriSelectOption(value: 'hybrid', label: 'Hybrid'),
                          NaukriSelectOption(value: 'wfh', label: 'Remote / WFH'),
                        ],
                        onChanged: (v) => setState(() => _workMode = v ?? 'hybrid'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: NaukriSelectField<String>(
                        label: 'Department',
                        value: _department,
                        searchable: true,
                        allowCustom: true,
                        customBuilder: (s) => s,
                        options: departments.map((d) => NaukriSelectOption(value: d, label: d)).toList(),
                        onChanged: (v) => setState(() => _department = v ?? _department),
                      ),
                      second: NaukriSelectField<String>(
                        label: 'Industry',
                        value: _industry,
                        searchable: true,
                        allowCustom: true,
                        customBuilder: (s) => s,
                        options: industries.map((ind) => NaukriSelectOption(value: ind, label: ind)).toList(),
                        onChanged: (v) => setState(() => _industry = v ?? _industry),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: NaukriSelectField<String>(
                        label: 'Work Shift',
                        value: _workShift,
                        options: _shiftOptions.map((s) => NaukriSelectOption(value: s, label: s)).toList(),
                        onChanged: (v) => setState(() => _workShift = v ?? 'Day Shift'),
                      ),
                      second: NaukriDatePickerField(
                        label: 'Application Deadline (Optional)',
                        value: _applicationDeadline,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                        onChanged: (d) => setState(() => _applicationDeadline = d),
                      ),
                    ),

                    const SizedBox(height: 14),
                    NaukriMultiSelectField(
                      label: 'Hiring Locations / Cities *',
                      selectedValues: _cities,
                      options: suggestedCities,
                      prefixIcon: LucideIcons.mapPin,
                      onChanged: (vals) => setState(() => _cities = vals),
                    ),

                    if (_jobType == 'walk_in') ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: NaukriColors.amberTint.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: NaukriColors.amber.withValues(alpha: 0.5)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Walk-In Drive Venue & Calendar Schedule', style: TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                            const SizedBox(height: 10),
                            TextField(controller: _walkinVenueCtrl, decoration: const InputDecoration(labelText: 'Venue Address *')),
                            const SizedBox(height: 10),
                            _ResponsivePair(
                              first: NaukriDatePickerField(
                                label: 'Walk-In Start Date',
                                value: _walkinStartDate,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(const Duration(days: 180)),
                                onChanged: (d) => setState(() => _walkinStartDate = d),
                              ),
                              second: NaukriDatePickerField(
                                label: 'Walk-In End Date',
                                value: _walkinEndDate,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(const Duration(days: 180)),
                                onChanged: (d) => setState(() => _walkinEndDate = d),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _ResponsivePair(
                              first: TextField(controller: _walkinTimeCtrl, decoration: const InputDecoration(labelText: 'Daily Walk-In Time Window')),
                              second: TextField(controller: _walkinContactCtrl, decoration: const InputDecoration(labelText: 'HR Contact Person / Desk')),
                            ),
                            const SizedBox(height: 10),
                            TextField(controller: _walkinDocsCtrl, decoration: const InputDecoration(labelText: 'Required Documents to Carry')),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    const Text('3. Experience, Compensation & Notice Policy', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 6),
                    Text('Experience Required: ${_expRange.start.round()} - ${_expRange.end.round()} Years', style: const TextStyle(fontWeight: FontWeight.w600)),
                    RangeSlider(
                      values: _expRange,
                      min: 0,
                      max: 25,
                      divisions: 25,
                      onChanged: (v) => setState(() => _expRange = v),
                    ),
                    _ResponsivePair(
                      first: NaukriSelectField<String>(
                        label: 'Salary Currency',
                        value: _currency,
                        options: _currencyOptions.map((c) => NaukriSelectOption(value: c, label: c)).toList(),
                        onChanged: (v) => setState(() => _currency = v ?? 'INR'),
                      ),
                      second: NaukriSelectField<int>(
                        label: 'Max Acceptable Notice Period',
                        value: _noticeMaxDays,
                        options: const [
                          NaukriSelectOption(value: 0, label: 'Immediate Joiners Only'),
                          NaukriSelectOption(value: 15, label: '15 Days'),
                          NaukriSelectOption(value: 30, label: '30 Days'),
                          NaukriSelectOption(value: 60, label: '60 Days'),
                          NaukriSelectOption(value: 90, label: '90 Days'),
                        ],
                        onChanged: (v) => setState(() => _noticeMaxDays = v ?? _noticeMaxDays),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: TextField(controller: _salMinCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Min Annual CTC ($_currency)')),
                      second: TextField(controller: _salMaxCtrl, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Max Annual CTC ($_currency)')),
                    ),

                    const SizedBox(height: 18),
                    const Text('4. Skills, Education, Pedigree & Perks', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 10),
                    NaukriMultiSelectField(
                      label: 'Must-Have Skills (AI ATS & Ranking) *',
                      selectedValues: _mustSkills,
                      options: suggestedSkills,
                      prefixIcon: LucideIcons.award,
                      onChanged: (vals) => setState(() => _mustSkills = vals),
                    ),
                    const SizedBox(height: 12),
                    NaukriMultiSelectField(
                      label: 'Good-to-Have / Bonus Skills',
                      selectedValues: _goodSkills,
                      options: suggestedSkills,
                      prefixIcon: LucideIcons.sparkles,
                      onChanged: (vals) => setState(() => _goodSkills = vals),
                    ),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: NaukriSelectField<int?>(
                        label: 'Graduation Batch From (Optional)',
                        value: _gradYearMin,
                        allowClear: true,
                        options: List.generate(25, (i) => DateTime.now().year + 2 - i)
                            .map((y) => NaukriSelectOption<int?>(value: y, label: '$y'))
                            .toList(),
                        onChanged: (v) => setState(() => _gradYearMin = v),
                      ),
                      second: NaukriSelectField<int?>(
                        label: 'Graduation Batch To (Optional)',
                        value: _gradYearMax,
                        allowClear: true,
                        options: List.generate(25, (i) => DateTime.now().year + 2 - i)
                            .map((y) => NaukriSelectOption<int?>(value: y, label: '$y'))
                            .toList(),
                        onChanged: (v) => setState(() => _gradYearMax = v),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text('Minimum Education Qualifications', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _educationOptions.map((ed) {
                        return FilterChip(
                          label: Text(ed, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedEdu.contains(ed),
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setState(() => v ? _selectedEdu.add(ed) : _selectedEdu.remove(ed)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    const Text('Perks & Benefits', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _perkOptions.map((pk) {
                        return FilterChip(
                          label: Text(pk, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedPerks.contains(pk),
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setState(() => v ? _selectedPerks.add(pk) : _selectedPerks.remove(pk)),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    const Text('Diversity & Inclusion Tags', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _diversityOptions.map((dv) {
                        return FilterChip(
                          label: Text(dv, style: const TextStyle(fontSize: 11.5)),
                          selected: _selectedDiversity.contains(dv),
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setState(() => v ? _selectedDiversity.add(dv) : _selectedDiversity.remove(dv)),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 18),
                    const Text('5. Description, Responsibilities & Settings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _descCtrl,
                      maxLines: 5,
                      decoration: const InputDecoration(labelText: 'Role Overview & About Team *'),
                      validator: (v) => (v == null || v.trim().length < 20) ? 'Add at least 20 characters' : null,
                    ),
                    const SizedBox(height: 12),
                    TextField(controller: _respCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Key Day-to-Day Responsibilities')),
                    const SizedBox(height: 12),
                    _ResponsivePair(
                      first: TextField(controller: _extUrlCtrl, decoration: const InputDecoration(labelText: 'External ATS / Career URL (Optional)')),
                      second: NaukriSelectField<int>(
                        label: 'Auto-Refresh Visibility Boost',
                        value: _autoRefreshDays,
                        options: const [
                          NaukriSelectOption(value: 0, label: 'Manual Refresh'),
                          NaukriSelectOption(value: 3, label: 'Auto-Boost Every 3 Days'),
                          NaukriSelectOption(value: 7, label: 'Auto-Boost Every 7 Days'),
                          NaukriSelectOption(value: 14, label: 'Auto-Boost Every 14 Days'),
                        ],
                        onChanged: (v) => setState(() => _autoRefreshDays = v ?? 0),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      value: _relocationAssistance,
                      onChanged: (v) => setState(() => _relocationAssistance = v),
                      title: const Text('Relocation Assistance Provided'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _visaSponsored,
                      onChanged: (v) => setState(() => _visaSponsored = v),
                      title: const Text('Visa / Work Permit Sponsorship Available'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _premierInstitutesOnly,
                      onChanged: (v) => setState(() => _premierInstitutesOnly = v),
                      title: const Text('Prefer Premier Institutes (IIT / NIT / IIM / BITS / IIIT)'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      value: _buyoutSupported,
                      onChanged: (v) => setState(() => _buyoutSupported = v),
                      title: const Text('Willing to Reimburse Notice Period Buyout'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _blindHiring,
                      onChanged: (v) => setState(() => _blindHiring = v),
                      title: const Text('Enable Blind Hiring Mode (Masks candidate PII in initial ATS)'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    SwitchListTile(
                      value: _hideSalary,
                      onChanged: (v) => setState(() => _hideSalary = v),
                      title: const Text('Hide Salary Range on Public Job Card'),
                      contentPadding: EdgeInsets.zero,
                    ),

                    const Divider(height: 24),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('6. Multi-Type Screening & Knockout Questions', style: TextStyle(fontWeight: FontWeight.w800)),
                        OutlinedButton.icon(
                          onPressed: _addScreeningQDialog,
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: const Text('Add Question'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ..._screeningQuestions.asMap().entries.map((entry) {
                      final q = entry.value;
                      final qType = q['question_type']?.toString() ?? 'yes_no';
                      final ko = q['is_knockout'] == true;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(ko ? LucideIcons.shieldCheck : LucideIcons.fileText, size: 16, color: ko ? NaukriColors.emerald : NaukriColors.primaryBlue),
                        title: Text(q['question_text'].toString()),
                        subtitle: Text('${qType.toUpperCase()} · ${ko ? "Knockout Enabled" : "Informational"}'),
                        trailing: IconButton(
                          onPressed: () => setState(() => _screeningQuestions.removeAt(entry.key)),
                          icon: const Icon(LucideIcons.trash2, size: 15, color: NaukriColors.rose),
                        ),
                      );
                    }),

                    const SizedBox(height: 22),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        if (!_isEditing)
                          OutlinedButton.icon(
                            onPressed: _posting ? null : () => _submit(saveAsDraft: true),
                            icon: const Icon(LucideIcons.save, size: 16),
                            label: const Text('Save Draft (Free)'),
                          ),
                        FilledButton.icon(
                          onPressed: _posting ? null : () => _submit(saveAsDraft: false),
                          icon: Icon(_isEditing ? LucideIcons.check : LucideIcons.send, size: 16),
                          label: Text(_posting ? 'Saving...' : (_isEditing ? 'Save Job Updates' : 'Publish Job Live')),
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

  Future<void> _addScreeningQDialog() async {
    final qCtrl = TextEditingController();
    final optsCtrl = TextEditingController(text: 'Yes, No');
    final minValCtrl = TextEditingController(text: '2');
    String qType = 'yes_no';
    bool knockout = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Screening Question'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NaukriSelectField<String>(
                    label: 'Question Type',
                    value: qType,
                    options: const [
                      NaukriSelectOption(value: 'yes_no', label: 'Yes / No Knockout'),
                      NaukriSelectOption(value: 'numeric', label: 'Numeric Minimum (e.g. Years Experience)'),
                      NaukriSelectOption(value: 'single_choice', label: 'Single Choice (MCQ)'),
                      NaukriSelectOption(value: 'multi_choice', label: 'Multiple Choice'),
                      NaukriSelectOption(value: 'text', label: 'Short Text Answer'),
                    ],
                    onChanged: (v) => setS(() {
                      qType = v ?? 'yes_no';
                      if (qType == 'yes_no') optsCtrl.text = 'Yes, No';
                      if (qType == 'single_choice') optsCtrl.text = 'Immediate, 15 Days, 30 Days, 60 Days';
                    }),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: qCtrl, decoration: const InputDecoration(labelText: 'Question Prompt')),
                  if (qType == 'single_choice' || qType == 'multi_choice') ...[
                    const SizedBox(height: 10),
                    TextField(controller: optsCtrl, decoration: const InputDecoration(labelText: 'Choices (comma-separated)')),
                  ],
                  if (qType == 'numeric') ...[
                    const SizedBox(height: 10),
                    TextField(controller: minValCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Minimum Acceptable Value')),
                  ],
                  CheckboxListTile(
                    value: knockout,
                    onChanged: (v) => setS(() => knockout = v == true),
                    title: const Text('Enable Automated Knockout Evaluation'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (qCtrl.text.trim().isNotEmpty) {
                  final opts = qType == 'yes_no'
                      ? ['Yes', 'No']
                      : (qType == 'single_choice' || qType == 'multi_choice')
                          ? optsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
                          : const <String>[];
                  setState(() {
                    _screeningQuestions.add({
                      'question_text': qCtrl.text.trim(),
                      'question_type': qType,
                      'options': opts,
                      'is_knockout': knockout,
                      'expected_rule': !knockout
                          ? {}
                          : (qType == 'numeric'
                              ? {'min': num.tryParse(minValCtrl.text.trim()) ?? 1}
                              : {'expected': opts.isNotEmpty ? opts.first : 'Yes'}),
                    });
                  });
                }
                Navigator.pop(ctx);
              },
              child: const Text('Add Question'),
            ),
          ],
        ),
      ),
    );
    qCtrl.dispose();
    optsCtrl.dispose();
    minValCtrl.dispose();
  }
}

class _ResponsivePair extends StatelessWidget {
  const _ResponsivePair({required this.first, required this.second});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth < 560) {
          return Column(children: [first, const SizedBox(height: 12), second]);
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}
