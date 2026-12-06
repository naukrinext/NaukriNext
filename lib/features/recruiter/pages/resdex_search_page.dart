import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/resdex_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/recruiter_providers.dart';

class ResdexSearchPage extends ConsumerStatefulWidget {
  const ResdexSearchPage({super.key});

  @override
  ConsumerState<ResdexSearchPage> createState() => _ResdexSearchPageState();
}

class _ResdexSearchPageState extends ConsumerState<ResdexSearchPage> {
  final _queryCtrl = TextEditingController();
  final _mustSkillsCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();

  int? _expMinYrs;
  int? _expMaxYrs;
  num? _ctcMaxInr;
  int _noticeMax = 90;
  int? _activeDays;
  bool _servingOnly = false;
  bool _buyoutOnly = false;
  bool _tier1Only = false;
  bool _verifiedBadgeOnly = false;
  bool _videoOnly = false;
  bool _loading = false;

  List<ResdexCandidateItem> _results = [];
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _results = List<ResdexCandidateItem>.from(ref.read(resdexCacheProvider));
    if (_results.isEmpty) {
      Future.microtask(_runSearch);
    }
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    _mustSkillsCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    setState(() => _loading = true);
    try {
      final must = _mustSkillsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final list = await ref.read(recruiterRepositoryProvider).searchResdex(
            orgId: org.id,
            query: _queryCtrl.text.trim().isEmpty ? null : _queryCtrl.text.trim(),
            mustSkills: must.isEmpty ? null : must,
            expMinMonths: _expMinYrs != null ? _expMinYrs! * 12 : null,
            expMaxMonths: _expMaxYrs != null ? _expMaxYrs! * 12 : null,
            ctcMax: _ctcMaxInr,
            noticeMaxDays: _noticeMax,
            servingNoticeOnly: _servingOnly,
            buyoutOnly: _buyoutOnly,
            activeDays: _activeDays,
            city: _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
            tier1Only: _tier1Only,
            verifiedSkillOnly: _verifiedBadgeOnly,
            hasVideoOnly: _videoOnly,
          );
      if (_queryCtrl.text.trim().isEmpty &&
          must.isEmpty &&
          _expMinYrs == null &&
          _expMaxYrs == null &&
          _ctcMaxInr == null &&
          _cityCtrl.text.trim().isEmpty &&
          !_servingOnly &&
          !_buyoutOnly &&
          !_tier1Only &&
          !_verifiedBadgeOnly &&
          !_videoOnly) {
        ref.read(resdexCacheProvider.notifier).setResults(list);
      }
      if (mounted) setState(() => _results = list);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unlockContact(ResdexCandidateItem c) async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    try {
      final res = await ref.read(recruiterRepositoryProvider).unlockResdexCandidate(org.id, c.userId);
      ref.invalidate(recruiterCreditsProvider);
      await _runSearch();
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Unlocked: ${res['full_name']}'),
            content: Text(
              'Email: ${res['email']}\nPhone: ${res['phone'] ?? "Not provided"}\n\n'
              'Unlocked for 30 days across your entire org team.',
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: NaukriColors.rose));
    }
  }

  Future<void> _bulkNviteDialog() async {
    final org = ref.read(authControllerProvider).activeOrg;
    final jobs = ref.read(recruiterOrgJobsProvider).value ?? const [];
    if (org == null || jobs.isEmpty || _selectedIds.isEmpty) return;

    int selectedJobId = jobs.first.id;
    final msgCtrl = TextEditingController(text: 'We reviewed your Resdex profile and think you would be a strong fit for this role!');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Send Bulk NVite (${_selectedIds.length} Candidates)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<int>(
                label: 'Select Job Posting',
                value: selectedJobId,
                searchable: true,
                options: jobs.map((j) => NaukriSelectOption(value: j.id, label: j.title)).toList(),
                onChanged: (v) => setS(() => selectedJobId = v ?? selectedJobId),
              ),
              const SizedBox(height: 12),
              TextField(controller: msgCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'NVite Outreach Message')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  final sent = await ref.read(recruiterRepositoryProvider).sendBulkNvites(
                        orgId: org.id,
                        jobId: selectedJobId,
                        candidateIds: _selectedIds.toList(),
                        message: msgCtrl.text.trim(),
                      );
                  ref.invalidate(recruiterCreditsProvider);
                  setState(() => _selectedIds.clear());
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sent $sent NVites!')));
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: NaukriColors.rose));
                }
              },
              child: const Text('Send NVites'),
            ),
          ],
        ),
      ),
    );
    msgCtrl.dispose();
  }

  Future<void> _saveSearchDialog() async {
    final org = ref.read(authControllerProvider).activeOrg;
    if (org == null) return;
    final nameCtrl = TextEditingController(
      text: _queryCtrl.text.trim().isNotEmpty ? _queryCtrl.text.trim() : 'Talent Sourcing Search',
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Resdex Boolean Search'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Search Name *'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              await ref.read(recruiterRepositoryProvider).saveResdexSearch(
                    orgId: org.id,
                    name: nameCtrl.text.trim(),
                    booleanQuery: _queryCtrl.text.trim(),
                    filters: {
                      'must_skills': _mustSkillsCtrl.text.trim(),
                      'city': _cityCtrl.text.trim(),
                      'exp_min_yrs': _expMinYrs,
                      'exp_max_yrs': _expMaxYrs,
                      'ctc_max_inr': _ctcMaxInr,
                      'notice_max': _noticeMax,
                    },
                  );
              ref.invalidate(recruiterSavedResdexSearchesProvider);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Resdex search saved!')));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _bulkAddToPoolDialog() async {
    final pools = await ref.read(recruiterTalentPoolsProvider.future);
    if (!mounted) return;
    if (pools.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a Talent Pool in Pools & QR first before adding candidates.')),
      );
      return;
    }
    int selectedPoolId = (pools.first['id'] as num).toInt();
    final tagCtrl = TextEditingController(text: 'Resdex Shortlist');
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Add ${_selectedIds.length} Candidates to Talent Pool'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              NaukriSelectField<int>(
                label: 'Target Talent Pool',
                value: selectedPoolId,
                options: pools
                    .map((p) => NaukriSelectOption(
                          value: (p['id'] as num).toInt(),
                          label: p['name']?.toString() ?? 'Pool #${p['id']}',
                        ))
                    .toList(),
                onChanged: (v) => setS(() => selectedPoolId = v ?? selectedPoolId),
              ),
              const SizedBox(height: 10),
              TextField(controller: tagCtrl, decoration: const InputDecoration(labelText: 'Shortlist Tag')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await ref.read(recruiterRepositoryProvider).bulkAddToTalentPool(
                      poolId: selectedPoolId,
                      candidateIds: _selectedIds.toList(),
                      tag: tagCtrl.text.trim().isEmpty ? 'Resdex Shortlist' : tagCtrl.text.trim(),
                    );
                ref.invalidate(recruiterTalentPoolsProvider);
                setState(() => _selectedIds.clear());
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Candidates added to Talent Pool!')));
              },
              child: const Text('Add to Pool'),
            ),
          ],
        ),
      ),
    );
    tagCtrl.dispose();
  }

  void _applySavedSearch(Map<String, dynamic> s) {
    final f = Map<String, dynamic>.from(s['filters'] as Map? ?? const {});
    setState(() {
      _queryCtrl.text = s['boolean_query']?.toString() ?? '';
      _mustSkillsCtrl.text = f['must_skills']?.toString() ?? '';
      _cityCtrl.text = f['city']?.toString() ?? '';
      _expMinYrs = (f['exp_min_yrs'] as num?)?.toInt();
      _expMaxYrs = (f['exp_max_yrs'] as num?)?.toInt();
      _ctcMaxInr = f['ctc_max_inr'] as num?;
      _noticeMax = (f['notice_max'] as num?)?.toInt() ?? 90;
    });
    _runSearch();
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final org = ref.watch(authControllerProvider).activeOrg;
    if (org == null) return const Center(child: Text('Setup Employer Workspace first.'));

    final filtersWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Resdex Precision Filters', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const Divider(),
        TextField(controller: _mustSkillsCtrl, decoration: const InputDecoration(labelText: 'Must-Have Skills (comma)', isDense: true)),
        const SizedBox(height: 10),
        TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'Location / Preferred City', isDense: true)),
        const SizedBox(height: 10),
        NaukriSelectField<int?>(
          label: 'Min Experience',
          value: _expMinYrs,
          options: const [
            NaukriSelectOption<int?>(value: null, label: 'Any Min Exp'),
            NaukriSelectOption<int?>(value: 1, label: '1+ Years'),
            NaukriSelectOption<int?>(value: 3, label: '3+ Years'),
            NaukriSelectOption<int?>(value: 5, label: '5+ Years'),
            NaukriSelectOption<int?>(value: 8, label: '8+ Years'),
          ],
          onChanged: (v) => setState(() => _expMinYrs = v),
        ),
        const SizedBox(height: 10),
        NaukriSelectField<int?>(
          label: 'Max Experience',
          value: _expMaxYrs,
          options: const [
            NaukriSelectOption<int?>(value: null, label: 'Any Max Exp'),
            NaukriSelectOption<int?>(value: 3, label: 'Up to 3 Years'),
            NaukriSelectOption<int?>(value: 6, label: 'Up to 6 Years'),
            NaukriSelectOption<int?>(value: 10, label: 'Up to 10 Years'),
            NaukriSelectOption<int?>(value: 15, label: 'Up to 15 Years'),
          ],
          onChanged: (v) => setState(() => _expMaxYrs = v),
        ),
        const SizedBox(height: 10),
        NaukriSelectField<num?>(
          label: 'Max Current CTC',
          value: _ctcMaxInr,
          options: const [
            NaukriSelectOption<num?>(value: null, label: 'Any CTC Budget'),
            NaukriSelectOption<num?>(value: 1000000, label: 'Up to ₹10 LPA'),
            NaukriSelectOption<num?>(value: 1800000, label: 'Up to ₹18 LPA'),
            NaukriSelectOption<num?>(value: 2800000, label: 'Up to ₹28 LPA'),
            NaukriSelectOption<num?>(value: 4500000, label: 'Up to ₹45 LPA'),
          ],
          onChanged: (v) => setState(() => _ctcMaxInr = v),
        ),
        const SizedBox(height: 10),
        NaukriSelectField<int>(
          label: 'Max Notice Period',
          value: _noticeMax,
          options: const [
            NaukriSelectOption(value: 0, label: 'Immediate Joiners Only'),
            NaukriSelectOption(value: 15, label: '<= 15 Days'),
            NaukriSelectOption(value: 30, label: '<= 30 Days'),
            NaukriSelectOption(value: 60, label: '<= 60 Days'),
            NaukriSelectOption(value: 90, label: 'Any (<= 90 Days)'),
          ],
          onChanged: (v) => setState(() => _noticeMax = v ?? 90),
        ),
        const SizedBox(height: 10),
        NaukriSelectField<int?>(
          label: 'Profile Activity Freshness',
          value: _activeDays,
          options: const [
            NaukriSelectOption<int?>(value: null, label: 'Any Activity'),
            NaukriSelectOption<int?>(value: 1, label: 'Active in 24 Hours'),
            NaukriSelectOption<int?>(value: 7, label: 'Active in 7 Days'),
            NaukriSelectOption<int?>(value: 30, label: 'Active in 30 Days'),
          ],
          onChanged: (v) => setState(() => _activeDays = v),
        ),
        CheckboxListTile(value: _servingOnly, onChanged: (v) => setState(() => _servingOnly = v == true), title: const Text('Serving Notice Period Only', style: TextStyle(fontSize: 12)), dense: true, contentPadding: EdgeInsets.zero),
        CheckboxListTile(value: _buyoutOnly, onChanged: (v) => setState(() => _buyoutOnly = v == true), title: const Text('Buyout Negotiable', style: TextStyle(fontSize: 12)), dense: true, contentPadding: EdgeInsets.zero),
        CheckboxListTile(value: _tier1Only, onChanged: (v) => setState(() => _tier1Only = v == true), title: const Text('Tier-1 / Premier Institute', style: TextStyle(fontSize: 12)), dense: true, contentPadding: EdgeInsets.zero),
        CheckboxListTile(value: _verifiedBadgeOnly, onChanged: (v) => setState(() => _verifiedBadgeOnly = v == true), title: const Text('Verified Skill Badge Only', style: TextStyle(fontSize: 12)), dense: true, contentPadding: EdgeInsets.zero),
        CheckboxListTile(value: _videoOnly, onChanged: (v) => setState(() => _videoOnly = v == true), title: const Text('Has 1-Min Video Intro', style: TextStyle(fontSize: 12)), dense: true, contentPadding: EdgeInsets.zero),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _runSearch, child: const Text('Apply Resdex Filters'))),
      ],
    );

    return Column(
      children: [
        // Resdex Boolean Search Top Bar
        Container(
          color: NaukriColors.card,
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: tier == ScreenTier.mobile ? double.infinity : 520,
                child: TextField(
                  controller: _queryCtrl,
                  onSubmitted: (_) => _runSearch(),
                  decoration: const InputDecoration(
                    labelText: 'Boolean / Keyword Resdex Search (e.g. ("Flutter" OR "Dart") AND "Supabase")',
                    prefixIcon: Icon(LucideIcons.radar, size: 18, color: NaukriColors.primaryBlue),
                  ),
                ),
              ),
              if (tier != ScreenTier.desktop)
                OutlinedButton.icon(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (ctx) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              filtersWidget,
                              const SizedBox(height: 8),
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                  label: const Text('Filters'),
                ),
              FilledButton.icon(
                onPressed: _runSearch,
                icon: const Icon(LucideIcons.search, size: 16),
                label: const Text('Search Resdex'),
              ),
              OutlinedButton.icon(
                onPressed: _saveSearchDialog,
                icon: const Icon(LucideIcons.bookmarkPlus, size: 15),
                label: const Text('Save Search'),
              ),
            ],
          ),
        ),
        Builder(
          builder: (_) {
            final saved = ref.watch(recruiterSavedResdexSearchesProvider).value ?? const [];
            if (saved.isEmpty) return const SizedBox.shrink();
            return Container(
              width: double.infinity,
              color: NaukriColors.card,
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    const Text('Saved: ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: NaukriColors.mutedText)),
                    const SizedBox(width: 4),
                    ...saved.map((s) {
                      final id = (s['id'] as num).toInt();
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InputChip(
                          avatar: const Icon(LucideIcons.bookmark, size: 13, color: NaukriColors.primaryBlue),
                          label: Text(s['name']?.toString() ?? 'Saved', style: const TextStyle(fontSize: 12)),
                          onPressed: () => _applySavedSearch(s),
                          onDeleted: () async {
                            await ref.read(recruiterRepositoryProvider).deleteSavedResdexSearch(id);
                            ref.invalidate(recruiterSavedResdexSearchesProvider);
                          },
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        ),
        if (_selectedIds.isNotEmpty)
          Container(
            color: NaukriColors.primaryBlueTint,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${_selectedIds.length} candidates selected', style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _bulkAddToPoolDialog,
                      icon: const Icon(LucideIcons.folderPlus, size: 15),
                      label: const Text('Add to Pool'),
                    ),
                    FilledButton.icon(
                      onPressed: _bulkNviteDialog,
                      icon: const Icon(LucideIcons.mailCheck, size: 15),
                      label: const Text('Send Bulk NVite'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        if (_loading && _results.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tier == ScreenTier.desktop) ...[
                SizedBox(
                  width: 280,
                  child: SingleChildScrollView(padding: const EdgeInsets.all(14), child: filtersWidget),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: (_loading && _results.isEmpty)
                    ? const NaukriListSkeleton()
                    : _results.isEmpty
                        ? const NaukriEmptyState(
                            icon: LucideIcons.radar,
                            title: 'No Matching Profiles Found',
                            subtitle: 'Try loosening your mandatory skill, notice period, or location filters.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _results.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (_, i) {
                              final c = _results[i];
                              final selected = _selectedIds.contains(c.userId);
                              return Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Checkbox(
                                            value: selected,
                                            onChanged: (v) => setState(() => v == true ? _selectedIds.add(c.userId) : _selectedIds.remove(c.userId)),
                                          ),
                                          ConstrainedBox(
                                            constraints: BoxConstraints(maxWidth: tier == ScreenTier.mobile ? 230 : 480),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Wrap(
                                                  spacing: 6,
                                                  crossAxisAlignment: WrapCrossAlignment.center,
                                                  children: [
                                                    Text(c.displayName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                                    if (c.isSpotlightActive)
                                                      const Chip(label: Text('Spotlight', style: TextStyle(fontSize: 10, color: NaukriColors.coralAccent)), backgroundColor: NaukriColors.coralTint, visualDensity: VisualDensity.compact),
                                                    if (c.hasVerifiedBadge)
                                                      const Icon(LucideIcons.badgeCheck, size: 16, color: NaukriColors.emerald),
                                                  ],
                                                ),
                                                Text(c.headline.isEmpty ? c.currentDesignation : c.headline, style: const TextStyle(fontSize: 13, color: NaukriColors.slateText)),
                                              ],
                                            ),
                                          ),
                                          if (c.isUnlocked)
                                            Chip(
                                              avatar: const Icon(LucideIcons.circleCheck, size: 14, color: NaukriColors.emerald),
                                              label: Text(c.unlockedEmail ?? '', style: const TextStyle(fontSize: 11.5)),
                                              backgroundColor: NaukriColors.emeraldTint,
                                            )
                                          else
                                            FilledButton.icon(
                                              onPressed: () => _unlockContact(c),
                                              icon: const Icon(LucideIcons.lock, size: 14),
                                              label: const Text('Unlock Contact (1 Cr)'),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 14,
                                        children: [
                                          Text('Exp: ${NaukriFormatters.formatExperienceMonths(c.totalExperienceMonths)}', style: const TextStyle(fontSize: 12)),
                                          Text('CTC: ${NaukriFormatters.formatSingleCtcInr(c.currentCtcAmount)}', style: const TextStyle(fontSize: 12)),
                                          Text('Notice: ${NaukriFormatters.formatNoticePeriod(c.noticePeriodDays, serving: c.isServingNotice)}', style: const TextStyle(fontSize: 12)),
                                          Text('City: ${c.currentCityName}', style: const TextStyle(fontSize: 12)),
                                        ],
                                      ),
                                      if (c.skillsFlat.isNotEmpty) ...[
                                        const SizedBox(height: 8),
                                        Text('Skills: ${c.skillsFlat}', style: const TextStyle(fontSize: 12, color: NaukriColors.primaryBlue, fontWeight: FontWeight.w600)),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
