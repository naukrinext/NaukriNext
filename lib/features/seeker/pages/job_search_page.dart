import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/models/job_models.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../../../shared/widgets/naukri_widgets.dart';
import '../providers/seeker_providers.dart';
import 'job_detail_page.dart';

class JobSearchPage extends ConsumerStatefulWidget {
  const JobSearchPage({
    super.key,
    this.initialQuery = '',
    this.initialCity = '',
    this.initialExpYears,
    this.initialMode,
    this.initialJobType,
  });

  final String initialQuery;
  final String initialCity;
  final int? initialExpYears;
  final String? initialMode;
  final String? initialJobType;

  @override
  ConsumerState<JobSearchPage> createState() => _JobSearchPageState();
}

class _JobSearchPageState extends ConsumerState<JobSearchPage> {
  String _query = '';
  String _city = '';
  int? _expYears;
  final Set<String> _workModes = {};
  final Set<String> _companyTypes = {};
  final Set<String> _jobTypes = {};
  final Set<String> _departments = {};
  num? _salaryMin;
  bool _hideUndisclosed = false;
  int? _freshnessDays;
  int? _noticeMaxDays;
  bool _buyoutOnly = false;
  String _sort = 'date';

  List<JobPosting> _jobs = [];
  JobPosting? _selectedJob;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  bool _stealthMode = false;
  bool _savedOnly = false;

  bool get _hasActiveFilters =>
      _query.trim().isNotEmpty ||
      _city.trim().isNotEmpty ||
      _expYears != null ||
      _workModes.isNotEmpty ||
      _companyTypes.isNotEmpty ||
      _jobTypes.isNotEmpty ||
      _departments.isNotEmpty ||
      _salaryMin != null ||
      _hideUndisclosed ||
      _freshnessDays != null ||
      _noticeMaxDays != null ||
      _buyoutOnly ||
      _sort != 'date';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _city = widget.initialCity;
    _expYears = widget.initialExpYears;
    if (widget.initialMode != null && widget.initialMode!.isNotEmpty) {
      _workModes.add(widget.initialMode!);
    }
    if (widget.initialJobType != null && widget.initialJobType!.isNotEmpty) {
      _jobTypes.add(widget.initialJobType!);
    }
    if (!_hasActiveFilters) {
      final cached = ref.read(jobSearchCacheProvider);
      final dash = ref.read(seekerDashboardJobsProvider).value ?? const <JobPosting>[];
      final seed = cached.isNotEmpty ? cached : dash;
      if (seed.isNotEmpty) {
        _jobs = List<JobPosting>.from(seed);
        _selectedJob = _jobs.first;
        _loading = false;
      }
    }
    Future.microtask(() => _runSearch(reset: true));
  }

  @override
  void didUpdateWidget(covariant JobSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = widget.initialQuery != oldWidget.initialQuery ||
        widget.initialCity != oldWidget.initialCity ||
        widget.initialExpYears != oldWidget.initialExpYears ||
        widget.initialMode != oldWidget.initialMode ||
        widget.initialJobType != oldWidget.initialJobType;
    if (changed) {
      setState(() {
        _query = widget.initialQuery;
        _city = widget.initialCity;
        _expYears = widget.initialExpYears;
        _workModes.clear();
        if (widget.initialMode != null && widget.initialMode!.isNotEmpty) {
          _workModes.add(widget.initialMode!);
        }
        _jobTypes.clear();
        if (widget.initialJobType != null && widget.initialJobType!.isNotEmpty) {
          _jobTypes.add(widget.initialJobType!);
        }
      });
      Future.microtask(() => _runSearch(reset: true));
    }
  }

  Future<void> _runSearch({bool reset = false}) async {
    if (reset) {
      setState(() {
        if (_jobs.isEmpty) _loading = true;
        _hasMore = true;
      });
    } else {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    }

    try {
      final last = (!reset && _jobs.isNotEmpty) ? _jobs.last : null;
      final list = await ref.read(seekerRepositoryProvider).searchJobs(
            query: _query.trim().isEmpty ? null : _query.trim(),
            city: _city.trim().isEmpty ? null : _city.trim(),
            expMonths: _expYears != null ? _expYears! * 12 : null,
            workModes: _workModes.isEmpty ? null : _workModes.toList(),
            salaryMin: _salaryMin,
            hideUndisclosed: _hideUndisclosed,
            freshnessDays: _freshnessDays,
            departments: _departments.isEmpty ? null : _departments.toList(),
            companyTypes: _companyTypes.isEmpty ? null : _companyTypes.toList(),
            jobTypes: _jobTypes.isEmpty ? null : _jobTypes.toList(),
            noticeMaxDays: _noticeMaxDays,
            buyoutOnly: _buyoutOnly,
            sort: _sort,
            cursorPublishedAt: last?.publishedAt,
            cursorId: last?.id,
            limit: 20,
          );

      if (mounted) {
        if (reset && !_hasActiveFilters) {
          ref.read(jobSearchCacheProvider.notifier).setResults(list);
        }
        setState(() {
          if (reset) {
            _jobs = list;
            _selectedJob = list.isNotEmpty ? list.first : null;
          } else {
            _jobs = [..._jobs, ...list];
          }
          _hasMore = list.length >= 20;
          _loading = false;
          _loadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Search error: $e')));
      }
    }
  }

  Future<void> _saveSearchAlert() async {
    if (!ref.read(authControllerProvider).isSignedIn) {
      context.go('/auth');
      return;
    }
    final nameCtrl = TextEditingController(text: _query.isEmpty ? 'Matching Jobs Alert' : '$_query Jobs Alert');
    String freq = 'daily';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Save Custom Job Alert'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Alert Name')),
              const SizedBox(height: 12),
              NaukriSelectField<String>(
                label: 'Notification Frequency',
                value: freq,
                options: const [
                  NaukriSelectOption(value: 'instant', label: 'Instant Push Alert'),
                  NaukriSelectOption(value: 'daily', label: 'Daily Digest'),
                  NaukriSelectOption(value: 'weekly', label: 'Weekly Digest'),
                ],
                onChanged: (v) => setS(() => freq = v ?? 'daily'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await ref.read(seekerRepositoryProvider).saveSearchAlert(
                      name: nameCtrl.text.trim(),
                      queryText: _query,
                      filters: {
                        'city': _city,
                        'work_modes': _workModes.toList(),
                        'salary_min': _salaryMin,
                      },
                      frequency: freq,
                    );
                ref.invalidate(seekerSavedAlertsProvider);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Job Alert saved!')));
                }
              },
              child: const Text('Create Alert'),
            ),
          ],
        ),
      ),
    );
    disposeAfterDialogTransition([nameCtrl]);
  }

  void _openMobileFiltersSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        builder: (_, scrollCtrl) => SingleChildScrollView(
          controller: scrollCtrl,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _buildFilterPanel(),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _runSearch(reset: true);
                  },
                  child: const Text('Apply Filters'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  int get _activeFilterCount {
    int count = 0;
    if (_expYears != null) count++;
    if (_workModes.isNotEmpty) count++;
    if (_companyTypes.isNotEmpty) count++;
    if (_jobTypes.isNotEmpty) count++;
    if (_departments.isNotEmpty) count++;
    if (_salaryMin != null || _hideUndisclosed) count++;
    if (_freshnessDays != null) count++;
    if (_noticeMaxDays != null) count++;
    if (_buyoutOnly) count++;
    return count;
  }

  Widget _buildSearchControlsHeader(ScreenTier tier, double hPad) {
    final savedCount = ref.watch(seekerSavedJobsProvider).value?.length ?? 0;
    final visibleCount = _savedOnly ? savedCount : _jobs.length;

    if (tier == ScreenTier.mobile) {
      final filterCount = _activeFilterCount;
      final hasRemote = _workModes.contains('wfh');
      return Container(
        decoration: const BoxDecoration(
          color: NaukriColors.card,
          border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: NaukriPillSearchBar(
                initialQuery: _query,
                initialCity: _city,
                initialExpYears: _expYears,
                onSearch: (q, exp, c) {
                  _query = q;
                  _expYears = exp;
                  _city = c;
                  _runSearch(reset: true);
                },
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _openMobileFiltersSheet,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: filterCount > 0 ? NaukriColors.primaryBlueTint : null,
                      foregroundColor: filterCount > 0 ? NaukriColors.primaryBlue : NaukriColors.navyInk,
                      side: BorderSide(color: filterCount > 0 ? NaukriColors.primaryBlue : NaukriColors.hairline),
                    ),
                    icon: const Icon(LucideIcons.slidersHorizontal, size: 14),
                    label: Text(filterCount > 0 ? 'Filters ($filterCount)' : 'Filters'),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: NaukriColors.surfaceSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: NaukriColors.hairline),
                    ),
                    child: NaukriCompactDropdown<String>(
                      value: _sort,
                      leadingIcon: LucideIcons.arrowUpDown,
                      options: const [
                        NaukriSelectOption(value: 'date', label: 'Sort: Newest'),
                        NaukriSelectOption(value: 'relevance', label: 'Sort: Relevance'),
                        NaukriSelectOption(value: 'salary_desc', label: 'Sort: Salary High'),
                        NaukriSelectOption(value: 'rating_desc', label: 'Sort: Rating High'),
                      ],
                      onChanged: (v) {
                        setState(() => _sort = v);
                        _runSearch(reset: true);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        if (hasRemote) {
                          _workModes.remove('wfh');
                        } else {
                          _workModes.add('wfh');
                        }
                      });
                      _runSearch(reset: true);
                    },
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: hasRemote ? NaukriColors.primaryBlueTint : null,
                      foregroundColor: hasRemote ? NaukriColors.primaryBlue : NaukriColors.slateText,
                      side: BorderSide(color: hasRemote ? NaukriColors.primaryBlue : NaukriColors.hairline),
                    ),
                    icon: const Icon(LucideIcons.laptop, size: 14),
                    label: const Text('Remote'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _savedOnly = !_savedOnly),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: _savedOnly ? NaukriColors.primaryBlueTint : null,
                      foregroundColor: _savedOnly ? NaukriColors.primaryBlue : NaukriColors.slateText,
                      side: BorderSide(color: _savedOnly ? NaukriColors.primaryBlue : NaukriColors.hairline),
                    ),
                    icon: Icon(_savedOnly ? Icons.bookmark_rounded : LucideIcons.bookmark, size: 14),
                    label: Text('Saved ($savedCount)'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _saveSearchAlert,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      side: const BorderSide(color: NaukriColors.hairline),
                    ),
                    icon: const Icon(LucideIcons.bell, size: 14),
                    label: const Text('Save Alert'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _stealthMode = !_stealthMode),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      backgroundColor: _stealthMode ? NaukriColors.primaryBlueTint : null,
                      foregroundColor: _stealthMode ? NaukriColors.primaryBlue : NaukriColors.slateText,
                      side: BorderSide(color: _stealthMode ? NaukriColors.primaryBlue : NaukriColors.hairline),
                    ),
                    icon: Icon(_stealthMode ? LucideIcons.layoutGrid : LucideIcons.table, size: 14),
                    label: Text(_stealthMode ? 'Standard Cards' : 'Stealth Sheet'),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              color: NaukriColors.canvas,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '$visibleCount ${visibleCount == 1 ? 'Job' : 'Jobs'} ${_savedOnly ? 'Saved' : 'Found'}'
                      '${_query.trim().isNotEmpty ? ' · "${_query.trim()}"' : ''}'
                      '${_city.trim().isNotEmpty ? ' · ${_city.trim()}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: NaukriColors.navyInk),
                    ),
                  ),
                  if (_hasActiveFilters || _savedOnly)
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          _query = '';
                          _city = '';
                          _expYears = null;
                          _workModes.clear();
                          _companyTypes.clear();
                          _jobTypes.clear();
                          _departments.clear();
                          _salaryMin = null;
                          _hideUndisclosed = false;
                          _freshnessDays = null;
                          _noticeMaxDays = null;
                          _buyoutOnly = false;
                          _sort = 'date';
                          _savedOnly = false;
                        });
                        _runSearch(reset: true);
                      },
                      child: const Text(
                        'Clear all',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NaukriPillSearchBar(
            initialQuery: _query,
            initialCity: _city,
            initialExpYears: _expYears,
            onSearch: (q, exp, c) {
              _query = q;
              _expYears = exp;
              _city = c;
              _runSearch(reset: true);
            },
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (tier != ScreenTier.desktop)
                      OutlinedButton.icon(
                        onPressed: _openMobileFiltersSheet,
                        icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                        label: const Text('Filters'),
                      ),
                    Text(
                      '$visibleCount ${visibleCount == 1 ? 'Job' : 'Jobs'} ${_savedOnly ? 'Saved' : 'Found'}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: NaukriColors.navyInk),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _savedOnly = !_savedOnly),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _savedOnly ? NaukriColors.primaryBlueTint : null,
                        foregroundColor: _savedOnly ? NaukriColors.primaryBlue : NaukriColors.slateText,
                        side: BorderSide(color: _savedOnly ? NaukriColors.primaryBlue : NaukriColors.hairline),
                      ),
                      icon: Icon(_savedOnly ? Icons.bookmark_rounded : LucideIcons.bookmark, size: 15),
                      label: Text('Saved ($savedCount)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _stealthMode = !_stealthMode),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: _stealthMode ? NaukriColors.primaryBlueTint : null,
                        foregroundColor: _stealthMode ? NaukriColors.primaryBlue : NaukriColors.slateText,
                        side: BorderSide(color: _stealthMode ? NaukriColors.primaryBlue : NaukriColors.hairline),
                      ),
                      icon: Icon(_stealthMode ? LucideIcons.layoutGrid : LucideIcons.table, size: 15),
                      label: Text(_stealthMode ? 'Standard Cards' : 'Stealth Sheet'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveSearchAlert,
                      icon: const Icon(LucideIcons.bell, size: 15),
                      label: const Text('Save Alert'),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: NaukriColors.card,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: NaukriColors.hairline),
                      ),
                      child: NaukriCompactDropdown<String>(
                        value: _sort,
                        leadingIcon: LucideIcons.arrowUpDown,
                        options: const [
                          NaukriSelectOption(value: 'date', label: 'Sort: Newest'),
                          NaukriSelectOption(value: 'relevance', label: 'Sort: Relevance'),
                          NaukriSelectOption(value: 'salary_desc', label: 'Sort: Salary High'),
                          NaukriSelectOption(value: 'rating_desc', label: 'Sort: Rating High'),
                        ],
                        onChanged: (v) {
                          setState(() => _sort = v);
                          _runSearch(reset: true);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 12.0 : 24.0;

    if (tier == ScreenTier.mobile) {
      return RefreshIndicator(
        onRefresh: () => _runSearch(reset: true),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            _buildSearchControlsHeader(tier, hPad),
            if (_loading && _jobs.isNotEmpty) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 24),
              child: _buildResultsList(openSplitOnTap: false, shrinkWrap: true),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _buildSearchControlsHeader(tier, hPad),
        if (_loading && _jobs.isNotEmpty) const LinearProgressIndicator(minHeight: 2),

        // Body: Airy 3-Card Desktop / 2-Pane Tablet Workspace
        Expanded(
          child: tier == ScreenTier.desktop
              ? Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 282,
                        child: SingleChildScrollView(
                          child: Material(
                            color: NaukriColors.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: const BorderSide(color: NaukriColors.hairline),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: _buildFilterPanel(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 18),
                      SizedBox(
                        width: 430,
                        child: _buildResultsList(openSplitOnTap: true, compactPadding: true),
                      ),
                      const SizedBox(width: 18),
                      Expanded(
                        child: _selectedJob == null
                            ? const NaukriEmptyState(
                                icon: LucideIcons.briefcase,
                                title: 'Select a Job Mandate',
                                subtitle: 'Choose a job card on the left to preview role requirements and run an AI ATS Resume Diff.',
                              )
                            : SingleChildScrollView(
                                child: JobDetailPanel(
                                  job: _selectedJob!,
                                  onJobUpdated: (upd) {
                                    setState(() {
                                      _selectedJob = upd;
                                      _jobs = _jobs.map((j) => j.id == upd.id ? upd : j).toList();
                                    });
                                  },
                                ),
                              ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: EdgeInsets.fromLTRB(hPad, 0, hPad, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 330, child: _buildResultsList(openSplitOnTap: true, compactPadding: true)),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _selectedJob == null
                            ? const NaukriEmptyState(
                                icon: LucideIcons.briefcase,
                                title: 'Select a Job',
                                subtitle: 'Tap any mandate card to view requirements and apply.',
                              )
                            : SingleChildScrollView(
                                child: JobDetailPanel(
                                  job: _selectedJob!,
                                  onJobUpdated: (upd) => setState(() => _selectedJob = upd),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildResultsList({required bool openSplitOnTap, bool compactPadding = false, bool shrinkWrap = false}) {
    final listPad = (compactPadding || shrinkWrap) ? EdgeInsets.zero : const EdgeInsets.all(14);
    final savedAsync = ref.watch(seekerSavedJobsProvider);
    final savedList = savedAsync.value ?? const <JobPosting>[];
    final sourceJobs = _savedOnly ? savedList : _jobs;

    if (!_savedOnly && _loading && _jobs.isEmpty) {
      return NaukriJobListSkeleton(
        count: shrinkWrap ? 2 : 4,
        padding: listPad,
      );
    }
    if (sourceJobs.isEmpty) {
      return NaukriEmptyState(
        icon: _savedOnly ? LucideIcons.bookmark : LucideIcons.search,
        title: _savedOnly ? 'No Saved Jobs Yet' : 'No Matching Jobs Found',
        subtitle: _savedOnly
            ? 'Tap the bookmark icon on any job card to save it here for quick comparison.'
            : 'No jobs matched your active filter criteria. Clear filters to browse all verified roles.',
        action: OutlinedButton(
          onPressed: () {
            if (_savedOnly) {
              setState(() => _savedOnly = false);
              return;
            }
            setState(() {
              _query = '';
              _city = '';
              _expYears = null;
              _workModes.clear();
              _companyTypes.clear();
              _jobTypes.clear();
              _departments.clear();
              _salaryMin = null;
              _freshnessDays = null;
              _noticeMaxDays = null;
              _buyoutOnly = false;
            });
            _runSearch(reset: true);
          },
          child: Text(_savedOnly ? 'Show All Jobs' : 'Clear All Filters'),
        ),
      );
    }

    if (_stealthMode) {
      final table = SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 38,
          dataRowMinHeight: 42,
          dataRowMaxHeight: 54,
          horizontalMargin: 12,
          columnSpacing: 16,
          headingRowColor: const WidgetStatePropertyAll(Color(0xFFF8F9FB)),
          columns: const [
            DataColumn(label: Text('ID', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('Role Title', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('Organization', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('Exp', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('CTC', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('City', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
            DataColumn(label: Text('Status', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: NaukriColors.mutedText))),
          ],
          rows: sourceJobs.map((j) {
            final selected = openSplitOnTap && _selectedJob?.id == j.id;
            return DataRow(
              selected: selected,
              onSelectChanged: (_) {
                if (openSplitOnTap) {
                  setState(() => _selectedJob = j);
                } else {
                  context.push('/seeker/jobs/${j.id}', extra: j);
                }
              },
              cells: [
                DataCell(Text('J-${j.id}', style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText))),
                DataCell(Text(j.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NaukriColors.navyInk))),
                DataCell(Text(j.companyName, style: const TextStyle(fontSize: 12, color: NaukriColors.slateText))),
                DataCell(Text(NaukriFormatters.formatExperienceMonths(j.expMinMonths, j.expMaxMonths), style: const TextStyle(fontSize: 12))),
                DataCell(Text(
                  NaukriFormatters.formatSalaryRange(
                    minAmount: j.salaryMin,
                    maxAmount: j.salaryMax,
                    currency: j.salaryCurrency,
                    hideSalary: j.hideSalary,
                  ),
                  style: const TextStyle(fontSize: 12),
                )),
                DataCell(Text(j.cityNames.isEmpty ? 'Remote' : j.cityNames.first, style: const TextStyle(fontSize: 12))),
                DataCell(Text(j.hasApplied ? 'Applied' : 'Open', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: j.hasApplied ? NaukriColors.emerald : NaukriColors.primaryBlue))),
              ],
            );
          }).toList(),
        ),
      );

      return Padding(
        padding: listPad,
        child: Container(
          decoration: BoxDecoration(
            color: NaukriColors.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: NaukriColors.hairline),
          ),
          child: shrinkWrap ? table : SingleChildScrollView(child: table),
        ),
      );
    }

    return ListView.separated(
      padding: listPad,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      itemCount: sourceJobs.length + (!_savedOnly && _hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        if (i == sourceJobs.length) {
          return Center(
            child: OutlinedButton(
              onPressed: _loadingMore ? null : () => _runSearch(reset: false),
              child: Text(_loadingMore ? 'Loading...' : 'Load More Jobs'),
            ),
          );
        }
        final j = sourceJobs[i];
        return NaukriJobCard(
          job: j,
          isSelected: openSplitOnTap && _selectedJob?.id == j.id,
          onTap: () {
            if (openSplitOnTap) {
              setState(() => _selectedJob = j);
            } else {
              context.push('/seeker/jobs/${j.id}', extra: j);
            }
          },
          onSaveToggle: () async {
            try {
              final next = await ref.read(seekerRepositoryProvider).toggleSaveJob(j.id, j.isSaved);
              setState(() {
                final upd = j.copyWith(isSaved: next);
                _jobs = _jobs.map((item) => item.id == j.id ? upd : item).toList();
                if (_selectedJob?.id == j.id) _selectedJob = upd;
              });
              ref.invalidate(seekerSavedJobsProvider);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(next ? 'Saved "${j.title}" to Saved Jobs.' : 'Removed "${j.title}" from Saved Jobs.'),
                    action: next
                        ? SnackBarAction(
                            label: 'View Saved',
                            onPressed: () => context.go('/seeker/applications?tab=1'),
                          )
                        : null,
                  ),
                );
              }
            } catch (e) {
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
            }
          },
          onQuickApply: () {
            if (openSplitOnTap) {
              setState(() => _selectedJob = j);
            } else {
              context.push('/seeker/jobs/${j.id}', extra: j);
            }
          },
        );
      },
    );
  }

  Widget _buildFilterPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.filter, size: 17, color: NaukriColors.primaryBlue),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('All Filters', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16), overflow: TextOverflow.ellipsis),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _workModes.clear();
                  _companyTypes.clear();
                  _jobTypes.clear();
                  _departments.clear();
                  _salaryMin = null;
                  _hideUndisclosed = false;
                  _freshnessDays = null;
                  _noticeMaxDays = null;
                  _buyoutOnly = false;
                });
                _runSearch(reset: true);
              },
              child: const Text('Reset', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Divider(),
        _FilterSection(
          title: 'Work Mode',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['wfo', 'hybrid', 'wfh'].map((m) {
              return FilterChip(
                label: Text(m.toUpperCase(), style: const TextStyle(fontSize: 12.5)),
                selected: _workModes.contains(m),
                onSelected: (v) {
                  setState(() => v ? _workModes.add(m) : _workModes.remove(m));
                  _runSearch(reset: true);
                },
              );
            }).toList(),
          ),
        ),
        _FilterSection(
          title: 'Job Format',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              ('hot_vacancy', 'Hot Vacancy'),
              ('standard', 'Standard'),
              ('walk_in', 'Walk-In'),
              ('internship', 'Campus Intern'),
              ('confidential', 'Confidential'),
            ].map((pair) {
              return FilterChip(
                label: Text(pair.$2, style: const TextStyle(fontSize: 12.5)),
                selected: _jobTypes.contains(pair.$1),
                onSelected: (v) {
                  setState(() => v ? _jobTypes.add(pair.$1) : _jobTypes.remove(pair.$1));
                  _runSearch(reset: true);
                },
              );
            }).toList(),
          ),
        ),
        _FilterSection(
          title: 'Annual Salary (Minimum)',
          child: Column(
            children: [
              NaukriSelectField<num?>(
                label: 'Min Annual Salary',
                hint: 'Any Salary',
                showFloatingLabel: false,
                value: _salaryMin,
                options: const [
                  NaukriSelectOption<num?>(value: null, label: 'Any Salary'),
                  NaukriSelectOption<num?>(value: 600000, label: '₹ 6+ Lacs P.A.'),
                  NaukriSelectOption<num?>(value: 1200000, label: '₹ 12+ Lacs P.A.'),
                  NaukriSelectOption<num?>(value: 2000000, label: '₹ 20+ Lacs P.A.'),
                  NaukriSelectOption<num?>(value: 3000000, label: '₹ 30+ Lacs P.A.'),
                  NaukriSelectOption<num?>(value: 5000000, label: '₹ 50+ Lacs P.A.'),
                ],
                onChanged: (v) {
                  setState(() => _salaryMin = v);
                  _runSearch(reset: true);
                },
              ),
              const SizedBox(height: 4),
              CheckboxListTile(
                value: _hideUndisclosed,
                onChanged: (v) {
                  setState(() => _hideUndisclosed = v == true);
                  _runSearch(reset: true);
                },
                title: const Text('Verified salary only', style: TextStyle(fontSize: 13)),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
            ],
          ),
        ),
        _FilterSection(
          title: 'Company Type',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              ('foreign_mnc', 'Foreign MNC'),
              ('indian_mnc', 'Indian MNC'),
              ('unicorn', 'Unicorn'),
              ('startup', 'Startup'),
              ('agency', 'Agency'),
            ].map((pair) {
              return FilterChip(
                label: Text(pair.$2, style: const TextStyle(fontSize: 12.5)),
                selected: _companyTypes.contains(pair.$1),
                onSelected: (v) {
                  setState(() => v ? _companyTypes.add(pair.$1) : _companyTypes.remove(pair.$1));
                  _runSearch(reset: true);
                },
              );
            }).toList(),
          ),
        ),
        _FilterSection(
          title: 'Freshness',
          child: NaukriSelectField<int?>(
            label: 'Posted Within',
            hint: 'All Dates',
            showFloatingLabel: false,
            value: _freshnessDays,
            options: const [
              NaukriSelectOption<int?>(value: null, label: 'All Dates'),
              NaukriSelectOption<int?>(value: 1, label: 'Last 24 Hours'),
              NaukriSelectOption<int?>(value: 3, label: 'Last 3 Days'),
              NaukriSelectOption<int?>(value: 7, label: 'Last 7 Days'),
              NaukriSelectOption<int?>(value: 30, label: 'Last 30 Days'),
            ],
            onChanged: (v) {
              setState(() => _freshnessDays = v);
              _runSearch(reset: true);
            },
          ),
        ),
        _FilterSection(
          title: 'Notice Period & Buyout',
          child: CheckboxListTile(
            value: _buyoutOnly,
            onChanged: (v) {
              setState(() => _buyoutOnly = v == true);
              _runSearch(reset: true);
            },
            title: const Text('Notice Buyout Supported', style: TextStyle(fontSize: 13)),
            contentPadding: EdgeInsets.zero,
            dense: true,
          ),
        ),
      ],
    );
  }
}

class _FilterSection extends StatelessWidget {
  const _FilterSection({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: NaukriColors.navyInk)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
