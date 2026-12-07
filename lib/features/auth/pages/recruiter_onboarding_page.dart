import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/security/security_validators.dart';
import '../../../core/ui/app_messenger.dart';
import '../../../shared/services/file_compression_service.dart';
import '../../../shared/services/resume_smart_parser.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_widgets.dart';

class RecruiterOnboardingPage extends ConsumerStatefulWidget {
  const RecruiterOnboardingPage({super.key});

  @override
  ConsumerState<RecruiterOnboardingPage> createState() => _RecruiterOnboardingPageState();
}

class _RecruiterOnboardingPageState extends ConsumerState<RecruiterOnboardingPage> {
  final _formKey = GlobalKey<FormState>();
  final _companyCtrl = TextEditingController();
  final _legalCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _domainCtrl = TextEditingController();
  final _cityCtrl = TextEditingController(text: 'Bengaluru');
  final _aboutCtrl = TextEditingController();
  final _designationCtrl = TextEditingController(text: 'Talent Acquisition Lead');
  final _gstMaskedCtrl = TextEditingController();

  bool _isAgency = false;
  String _companyType = 'startup';
  String _industry = 'Software Product & SaaS';
  String _headcount = '51-200';
  String? _kycFileName;
  String? _kycCompressionLabel;
  String? _kycContentType;
  Uint8List? _kycBytes;
  bool _pickingKyc = false;
  bool _submitting = false;

  @override
  void dispose() {
    _companyCtrl.dispose();
    _legalCtrl.dispose();
    _websiteCtrl.dispose();
    _domainCtrl.dispose();
    _cityCtrl.dispose();
    _aboutCtrl.dispose();
    _designationCtrl.dispose();
    _gstMaskedCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickKycDoc() async {
    if (_pickingKyc || _submitting) return;
    setState(() => _pickingKyc = true);
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg'],
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final check = SecurityValidators.validateUploadFile(
        fileName: file.name,
        bytes: bytes,
        kind: UploadKind.kycDocument,
      );
      if (!check.isValid) {
        showAppSnackBar(check.error ?? 'Invalid KYC document.', isError: true);
        return;
      }
      var kycText = '';
      if (file.name.toLowerCase().endsWith('.pdf')) {
        final ext = await ResumeSmartParser.extractFromBytes(bytes, fileName: file.name);
        kycText = ext.text;
      }
      final compressed = await FileCompressionService.compressForUpload(
        bytes: bytes,
        fileName: file.name,
        kind: UploadKind.kycDocument,
        extractedText: kycText,
      );
      if (mounted) {
        setState(() {
          _kycBytes = compressed.bytes;
          _kycFileName = compressed.fileName;
          _kycContentType = compressed.contentType;
          _kycCompressionLabel = '${compressed.fileName} (${compressed.summaryLabel})';
        });
      }
    } catch (e) {
      showAppSnackBar('Could not attach KYC document: $e', isError: true);
    } finally {
      if (mounted) setState(() => _pickingKyc = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    final client = ref.read(supabaseClientProvider);

    try {
      final rawDomain = _domainCtrl.text.trim().toLowerCase();
      final domainRulesRow = await client.from('system_settings').select('value').eq('key', 'domain_rules').maybeSingle();
      final blockFreeDomains = (domainRulesRow?['value'] as Map?)?['block_free_domains'] != false;
      if (blockFreeDomains && SecurityValidators.isFreePersonalDomain(rawDomain)) {
        throw Exception('Free consumer email domains (@gmail.com, @yahoo.com) are blocked for corporate accounts.');
      }

      final webRaw = _websiteCtrl.text.trim();
      if (webRaw.isNotEmpty && SecurityValidators.parseSafeExternalUri(webRaw) == null) {
        throw Exception('Company website URL must start with https:// or http://.');
      }

      final orgId = await client.rpc('onboard_recruiter_organization', params: {
        'p_name': _companyCtrl.text.trim(),
        'p_legal_name': _legalCtrl.text.trim().isEmpty ? _companyCtrl.text.trim() : _legalCtrl.text.trim(),
        'p_website_url': _websiteCtrl.text.trim(),
        'p_official_domain': _domainCtrl.text.trim(),
        'p_is_agency': _isAgency,
        'p_company_type': _isAgency ? 'agency' : _companyType,
        'p_industry_name': _industry,
        'p_headcount_range': _headcount,
        'p_hq_city': _cityCtrl.text.trim(),
        'p_about': _aboutCtrl.text.trim(),
        'p_designation': _designationCtrl.text.trim(),
      });

      if (_kycBytes != null && _kycFileName != null && orgId != null) {
        final path = SecurityValidators.safeStorageObjectKey('$orgId', _kycFileName!);
        await client.storage.from('kyc-documents').uploadBinary(
              path,
              _kycBytes!,
              fileOptions: FileOptions(upsert: true, contentType: _kycContentType),
            );
        await client.from('org_kyc_documents').insert({
          'organization_id': orgId,
          'doc_type': 'gstin',
          'doc_number_masked': _gstMaskedCtrl.text.trim().isEmpty ? 'Uploaded KYC' : _gstMaskedCtrl.text.trim(),
          'storage_path': path,
          'status': 'pending',
        });
      }

      await client.auth.refreshSession();
      await ref.read(authControllerProvider.notifier).reloadSession();
      showAppSnackBar('Employer workspace created with trial credits! Pending KYC verification for public launch.');
      if (mounted) {
        context.go('/recruiter');
      }
    } catch (e) {
      showAppSnackBar('Error creating workspace: $e', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final industries = ref.watch(taxonomyProvider).value?.industries ?? ['Software Product & SaaS', 'FinTech & Banking', 'IT Services & Consulting'];

    return Scaffold(
      appBar: AppBar(
        title: const NaukriBrandLogo(portalLabel: 'EMPLOYER & KYC SETUP', compact: true),
        actions: [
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
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Set up your Naukri Recruiter Workspace', style: Theme.of(context).textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      const Text('Includes 5 Free Job Credits, 20 Resdex Unlocks, 30 NVites & ATS Pipeline.'),
                      const SizedBox(height: 18),
                      SwitchListTile(
                        value: _isAgency,
                        onChanged: (v) => setState(() => _isAgency = v),
                        title: const Text('We are a Third-Party Staffing / Recruitment Agency'),
                        subtitle: const Text('Transparently tags job postings as Agency mandates with Candidate Ownership protection.'),
                        contentPadding: EdgeInsets.zero,
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, c) {
                          final wide = c.maxWidth >= 520;
                          final f1 = TextFormField(
                            controller: _companyCtrl,
                            decoration: const InputDecoration(labelText: 'Brand / Company Name *'),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          );
                          final f2 = TextFormField(
                            controller: _legalCtrl,
                            decoration: const InputDecoration(labelText: 'Registered Legal Name'),
                          );
                          if (!wide) {
                            return Column(children: [f1, const SizedBox(height: 12), f2]);
                          }
                          return Row(children: [Expanded(child: f1), const SizedBox(width: 12), Expanded(child: f2)]);
                        },
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, c) {
                          final wide = c.maxWidth >= 520;
                          final f1 = TextFormField(
                            controller: _domainCtrl,
                            decoration: const InputDecoration(labelText: 'Official Email Domain (e.g. acme.com) *'),
                            validator: (v) => (v == null || !v.contains('.')) ? 'Enter valid domain' : null,
                          );
                          final f2 = TextFormField(
                            controller: _websiteCtrl,
                            decoration: const InputDecoration(labelText: 'Company Website URL'),
                          );
                          if (!wide) {
                            return Column(children: [f1, const SizedBox(height: 12), f2]);
                          }
                          return Row(children: [Expanded(child: f1), const SizedBox(width: 12), Expanded(child: f2)]);
                        },
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, c) {
                          final wide = c.maxWidth >= 520;
                          final d1 = NaukriSelectField<String>(
                            label: 'Company Type',
                            value: _companyType,
                            options: const [
                              NaukriSelectOption(value: 'startup', label: 'Startup'),
                              NaukriSelectOption(value: 'unicorn', label: 'Unicorn'),
                              NaukriSelectOption(value: 'indian_mnc', label: 'Indian MNC'),
                              NaukriSelectOption(value: 'foreign_mnc', label: 'Foreign MNC'),
                              NaukriSelectOption(value: 'corporate', label: 'Corporate'),
                              NaukriSelectOption(value: 'agency', label: 'Agency / Consultancy'),
                            ],
                            onChanged: (v) => setState(() => _companyType = v ?? 'startup'),
                          );
                          final d2 = NaukriSelectField<String>(
                            label: 'Industry',
                            value: _industry,
                            searchable: true,
                            allowCustom: true,
                            customBuilder: (s) => s,
                            options: industries.map((i) => NaukriSelectOption(value: i, label: i)).toList(),
                            onChanged: (v) => setState(() => _industry = v ?? _industry),
                          );
                          if (!wide) {
                            return Column(children: [d1, const SizedBox(height: 12), d2]);
                          }
                          return Row(children: [Expanded(child: d1), const SizedBox(width: 12), Expanded(child: d2)]);
                        },
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (ctx, c) {
                          final wide = c.maxWidth >= 520;
                          final d1 = NaukriSelectField<String>(
                            label: 'Employee Headcount',
                            value: _headcount,
                            options: const ['1-10', '11-50', '51-200', '201-500', '501-1000', '1001-5000', '10000+']
                                .map((h) => NaukriSelectOption(value: h, label: h))
                                .toList(),
                            onChanged: (v) => setState(() => _headcount = v ?? '51-200'),
                          );
                          final f2 = TextFormField(
                            controller: _cityCtrl,
                            decoration: const InputDecoration(labelText: 'HQ City'),
                          );
                          if (!wide) {
                            return Column(children: [d1, const SizedBox(height: 12), f2]);
                          }
                          return Row(children: [Expanded(child: d1), const SizedBox(width: 12), Expanded(child: f2)]);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(controller: _designationCtrl, decoration: const InputDecoration(labelText: 'Your Designation (for Public Recruiter vCard)')),
                      const SizedBox(height: 12),
                      TextFormField(controller: _aboutCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'About Company & Culture')),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: NaukriColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: NaukriColors.hairline),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(LucideIcons.shieldCheck, size: 18, color: NaukriColors.primaryBlue),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text('Trust & KYC Verification (Anti-Scam Shield)', style: TextStyle(fontWeight: FontWeight.w700)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              controller: _gstMaskedCtrl,
                              decoration: const InputDecoration(labelText: 'GSTIN / CIN Number (e.g. 29AABCU9603R1ZM)'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _pickingKyc || _submitting ? null : _pickKycDoc,
                              icon: const Icon(LucideIcons.upload, size: 16),
                              label: Text(_pickingKyc
                                  ? 'Processing document...'
                                  : (_kycCompressionLabel ?? _kycFileName ?? 'Upload GST / Incorporation Certificate (PDF/JPG)')),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton(
                          onPressed: _submitting ? null : _submit,
                          child: Text(_submitting ? 'Creating Employer Workspace...' : 'Create Workspace & Claim Trial Credits'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
