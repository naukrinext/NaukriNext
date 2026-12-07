import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../app/theme/breakpoints.dart';
import '../../../app/theme/naukri_colors.dart';
import '../../../core/providers/supabase_providers.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/naukri_pickers.dart';
import '../../../shared/widgets/naukri_skeletons.dart';
import '../providers/admin_providers.dart';
import 'admin_ops_expansion_pages.dart';

class AdminBillingLedgerPage extends ConsumerStatefulWidget {
  const AdminBillingLedgerPage({super.key});

  @override
  ConsumerState<AdminBillingLedgerPage> createState() => _AdminBillingLedgerPageState();
}

class _AdminBillingLedgerPageState extends ConsumerState<AdminBillingLedgerPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreatePlanDialog() async {
    final codeCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '4999');
    final daysCtrl = TextEditingController(text: '30');
    final featsCtrl = TextEditingController(text: 'Priority Search Boost, Verified Badge');
    String audience = 'recruiter';
    String tier = 'growth';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Create Subscription Plan'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NaukriSelectField<String>(
                    label: 'Audience',
                    value: audience,
                    options: const [
                      NaukriSelectOption(value: 'recruiter', label: 'Recruiter / Employer'),
                      NaukriSelectOption(value: 'seeker', label: 'Job Seeker FastForward'),
                    ],
                    onChanged: (v) => setS(() => audience = v ?? 'recruiter'),
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Plan Code (unique slug)')),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Display Name')),
                  const SizedBox(height: 10),
                  TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (INR)')),
                  const SizedBox(height: 10),
                  TextField(controller: daysCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (Days)')),
                  const SizedBox(height: 10),
                  TextField(controller: featsCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Features (comma-separated)')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create Plan')),
          ],
        ),
      ),
    );
    if (ok == true && codeCtrl.text.trim().isNotEmpty && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).createPlan(
            code: codeCtrl.text,
            name: nameCtrl.text,
            audience: audience,
            tier: tier,
            priceInr: num.tryParse(priceCtrl.text.trim()) ?? 0,
            durationDays: int.tryParse(daysCtrl.text.trim()) ?? 30,
            features: featsCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
          );
      ref.invalidate(adminPlansProvider);
    }
    disposeAfterDialogTransition([codeCtrl, nameCtrl, priceCtrl, daysCtrl, featsCtrl]);
  }

  Future<void> _showEditPlanDialog(Map<String, dynamic> p) async {
    final priceCtrl = TextEditingController(text: '${p['price_inr'] ?? 0}');
    bool active = p['is_active'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Update · ${p['name']}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (INR)')),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('Plan Active'),
                value: active,
                onChanged: (v) => setS(() => active = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Changes')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await ref.read(adminRepositoryProvider).updatePlanPrice(
            (p['id'] as num).toInt(),
            num.tryParse(priceCtrl.text.trim()) ?? 0,
            active,
          );
      ref.invalidate(adminPlansProvider);
    }
    disposeAfterDialogTransition([priceCtrl]);
  }

  Future<void> _showCreatePromoDialog() async {
    final codeCtrl = TextEditingController();
    final pctCtrl = TextEditingController(text: '20');
    final usesCtrl = TextEditingController(text: '100');
    String audience = 'all';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Create Promo Discount Code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codeCtrl, decoration: const InputDecoration(labelText: 'Promo Code (e.g. LAUNCH20)')),
              const SizedBox(height: 10),
              TextField(controller: pctCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Discount Percentage (%)')),
              const SizedBox(height: 10),
              NaukriSelectField<String>(
                label: 'Target Audience',
                value: audience,
                options: const [
                  NaukriSelectOption(value: 'all', label: 'All Portals'),
                  NaukriSelectOption(value: 'recruiter', label: 'Recruiters Only'),
                  NaukriSelectOption(value: 'seeker', label: 'Seekers Only'),
                ],
                onChanged: (v) => setS(() => audience = v ?? 'all'),
              ),
              const SizedBox(height: 10),
              TextField(controller: usesCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Max Redemptions')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create Promo')),
          ],
        ),
      ),
    );
    if (ok == true && codeCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).createPromoCode(
            code: codeCtrl.text,
            discountPct: (num.tryParse(pctCtrl.text.trim()) ?? 10).clamp(1, 100),
            audience: audience,
            maxUses: int.tryParse(usesCtrl.text.trim()) ?? 100,
          );
      ref.invalidate(adminPromoCodesProvider);
    }
    disposeAfterDialogTransition([codeCtrl, pctCtrl, usesCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'Subscription Plans'),
              Tab(text: 'Promo Codes'),
              Tab(text: 'Global Credit Ledger'),
              Tab(text: 'Sales CRM & Quotes'),
              Tab(text: 'Tax, Geo & Refunds'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              ref.watch(adminPlansProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (plans) => ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${plans.length} Subscription Plans', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            FilledButton.icon(onPressed: _showCreatePlanDialog, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Add Plan')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...plans.map((p) {
                          final active = p['is_active'] == true;
                          final features = List<String>.from(p['features'] ?? const []);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                              title: Text('${p['name']} · ${p['audience'].toString().toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 4),
                                  Text('${NaukriFormatters.formatSingleCtcInr((p['price_inr'] as num?) ?? 0)} · ${p['duration_days']} days · Code: ${p['code']}'),
                                  if (features.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(features.join(' · '), style: const TextStyle(fontSize: 12.5, color: NaukriColors.mutedText)),
                                    ),
                                ],
                              ),
                              trailing: Wrap(
                                spacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Chip(
                                    backgroundColor: active ? NaukriColors.emeraldTint : NaukriColors.canvas,
                                    label: Text(active ? 'ACTIVE' : 'PAUSED', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: active ? NaukriColors.emerald : NaukriColors.mutedText)),
                                  ),
                                  OutlinedButton(onPressed: () => _showEditPlanDialog(p), child: const Text('Edit')),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
              ref.watch(adminPromoCodesProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (promos) => ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${promos.length} Promo Codes', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            FilledButton.icon(onPressed: _showCreatePromoDialog, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Create Promo')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...promos.map((c) {
                          final active = c['is_active'] == true;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: SwitchListTile(
                              title: Text('${c['code']} · ${c['discount_pct']}% OFF', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('Audience: ${c['audience']} · Redemptions: ${c['used_count']}/${c['max_uses']}'),
                              value: active,
                              onChanged: (v) async {
                                await ref.read(adminRepositoryProvider).togglePromoCode((c['id'] as num).toInt(), v);
                                ref.invalidate(adminPromoCodesProvider);
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
              ref.watch(adminCreditLedgerProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (entries) => ListView.builder(
                      padding: EdgeInsets.all(hPad),
                      itemCount: entries.length,
                      itemBuilder: (_, i) {
                        final e = entries[i];
                        final delta = (e['delta'] as num?)?.toInt() ?? 0;
                        final orgName = (e['organizations'] as Map?)?['name']?.toString() ?? 'Org #${e['organization_id']}';
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: delta >= 0 ? NaukriColors.emeraldTint : NaukriColors.primaryBlueTint,
                              child: Icon(delta >= 0 ? LucideIcons.arrowUpRight : LucideIcons.arrowDownRight, size: 17, color: delta >= 0 ? NaukriColors.emerald : NaukriColors.primaryBlue),
                            ),
                            title: Text('$orgName · ${e['credit_type']} (${delta >= 0 ? '+$delta' : '$delta'})', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('Balance After: ${e['balance_after']} · ${e['reference_type']} · ${e['note'] ?? ''}'),
                          ),
                        );
                      },
                    ),
                  ),
              _SalesQuotesTab(hPad: hPad),
              _TaxGeoRefundsTab(hPad: hPad),
            ],
          ),
        ),
      ],
    );
  }
}

class AdminTaxonomyCmsPage extends ConsumerStatefulWidget {
  const AdminTaxonomyCmsPage({super.key});

  @override
  ConsumerState<AdminTaxonomyCmsPage> createState() => _AdminTaxonomyCmsPageState();
}

class _AdminTaxonomyCmsPageState extends ConsumerState<AdminTaxonomyCmsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 8, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'Skills'),
              Tab(text: 'Cities & Hubs'),
              Tab(text: 'Industries'),
              Tab(text: 'Departments'),
              Tab(text: 'Roles Master'),
              Tab(text: 'Institutes'),
              Tab(text: 'Search Weights'),
              Tab(text: 'Zero-Result & AI Loop'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              _SkillsTab(hPad: hPad),
              _LocationsTab(hPad: hPad),
              _SimpleMasterTab(
                hPad: hPad,
                title: 'Industries Master',
                tableName: 'industries_master',
                asyncValue: ref.watch(adminIndustriesProvider),
                onAdd: (name) async {
                  await ref.read(adminRepositoryProvider).addIndustry(name);
                  ref.invalidate(adminIndustriesProvider);
                  ref.invalidate(taxonomyProvider);
                },
                onToggle: () => ref.invalidate(adminIndustriesProvider),
              ),
              _SimpleMasterTab(
                hPad: hPad,
                title: 'Departments Master',
                tableName: 'departments_master',
                asyncValue: ref.watch(adminDepartmentsProvider),
                onAdd: (name) async {
                  await ref.read(adminRepositoryProvider).addDepartment(name);
                  ref.invalidate(adminDepartmentsProvider);
                  ref.invalidate(taxonomyProvider);
                },
                onToggle: () => ref.invalidate(adminDepartmentsProvider),
              ),
              _RolesMasterTab(hPad: hPad),
              _InstitutesTab(hPad: hPad),
              _SearchWeightsTab(hPad: hPad),
              _ZeroResultFeedbackTab(hPad: hPad),
            ],
          ),
        ),
      ],
    );
  }
}

class _SkillsTab extends ConsumerStatefulWidget {
  const _SkillsTab({required this.hPad});
  final double hPad;

  @override
  ConsumerState<_SkillsTab> createState() => _SkillsTabState();
}

class _SkillsTabState extends ConsumerState<_SkillsTab> {
  Future<void> _addSkill() async {
    final nameCtrl = TextEditingController();
    final catCtrl = TextEditingController(text: 'Technical');
    final aliasCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Master Skill'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Skill Name')),
            const SizedBox(height: 10),
            TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category')),
            const SizedBox(height: 10),
            TextField(controller: aliasCtrl, decoration: const InputDecoration(labelText: 'Aliases (comma-separated)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Skill')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).addSkill(
            name: nameCtrl.text,
            category: catCtrl.text,
            aliases: aliasCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
          );
      ref.invalidate(adminSkillsProvider);
      ref.invalidate(taxonomyProvider);
    }
    disposeAfterDialogTransition([nameCtrl, catCtrl, aliasCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    return ref.watch(adminSkillsProvider).when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('$e')),
      data: (skills) {
        return ListView(
          padding: EdgeInsets.all(widget.hPad),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${skills.length} Canonical Skills', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                FilledButton.icon(onPressed: _addSkill, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Add Skill')),
              ],
            ),
            const SizedBox(height: 12),
            ...skills.map((s) {
              final aliases = List<String>.from(s['aliases'] ?? const []);
              final active = s['is_active'] != false;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: SwitchListTile(
                  title: Text('${s['name']} · ${s['category']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(aliases.isNotEmpty ? 'Aliases: ${aliases.join(', ')}' : 'Slug: ${s['slug']}'),
                  value: active,
                  onChanged: (v) async {
                    await ref.read(adminRepositoryProvider).toggleTaxonomyActive('skills_master', (s['id'] as num).toInt(), v);
                    ref.invalidate(adminSkillsProvider);
                    ref.invalidate(taxonomyProvider);
                  },
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _LocationsTab extends ConsumerStatefulWidget {
  const _LocationsTab({required this.hPad});
  final double hPad;

  @override
  ConsumerState<_LocationsTab> createState() => _LocationsTabState();
}

class _LocationsTabState extends ConsumerState<_LocationsTab> {
  Future<void> _addCity() async {
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    bool popular = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Master City Hub'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City Name')),
              const SizedBox(height: 10),
              TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State')),
              CheckboxListTile(title: const Text('Popular Hiring Hub'), value: popular, onChanged: (v) => setLocal(() => popular = v ?? true)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add City')),
          ],
        ),
      ),
    );
    if (ok == true && cityCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).addLocation(city: cityCtrl.text, state: stateCtrl.text, isPopular: popular);
      ref.invalidate(adminLocationsProvider);
      ref.invalidate(taxonomyProvider);
    }
    disposeAfterDialogTransition([cityCtrl, stateCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    return ref.watch(adminLocationsProvider).when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('$e')),
      data: (cities) {
        return ListView(
          padding: EdgeInsets.all(widget.hPad),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('${cities.length} Master Cities', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                FilledButton.icon(onPressed: _addCity, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Add City')),
              ],
            ),
            const SizedBox(height: 12),
            ...cities.map((c) {
              final id = (c['id'] as num).toInt();
              final pop = c['is_popular'] == true;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(LucideIcons.mapPin, color: NaukriColors.primaryBlue),
                  title: Text('${c['city']}, ${c['state']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${c['country'] ?? 'India'} · ${pop ? 'Popular Hub' : 'Standard Hub'}'),
                  trailing: IconButton(
                    tooltip: pop ? 'Remove Popular Hub' : 'Mark Popular Hub',
                    icon: Icon(pop ? Icons.star_rounded : Icons.star_outline_rounded, color: pop ? NaukriColors.amber : NaukriColors.mutedText),
                    onPressed: () async {
                      await ref.read(adminRepositoryProvider).toggleLocationPopular(id, !pop);
                      ref.invalidate(adminLocationsProvider);
                    },
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}

class _SimpleMasterTab extends ConsumerWidget {
  const _SimpleMasterTab({
    required this.hPad,
    required this.title,
    required this.tableName,
    required this.asyncValue,
    required this.onAdd,
    required this.onToggle,
  });

  final double hPad;
  final String title;
  final String tableName;
  final AsyncValue<List<Map<String, dynamic>>> asyncValue;
  final Future<void> Function(String name) onAdd;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return asyncValue.when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('$e')),
      data: (items) => ListView(
        padding: EdgeInsets.all(hPad),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${items.length} $title', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: () async {
                  final ctrl = TextEditingController();
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text('Add to $title'),
                      content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Name')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
                      ],
                    ),
                  );
                  if (ok == true && ctrl.text.trim().isNotEmpty) {
                    await onAdd(ctrl.text.trim());
                  }
                  disposeAfterDialogTransition([ctrl]);
                },
                icon: const Icon(LucideIcons.plus, size: 15),
                label: const Text('Add Entry'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...items.map((item) {
            final active = item['is_active'] != false;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: SwitchListTile(
                title: Text(item['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Slug: ${item['slug']}'),
                value: active,
                onChanged: (v) async {
                  await ref.read(adminRepositoryProvider).toggleTaxonomyActive(tableName, (item['id'] as num).toInt(), v);
                  onToggle();
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _RolesMasterTab extends ConsumerWidget {
  const _RolesMasterTab({required this.hPad});
  final double hPad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rolesAsync = ref.watch(adminRolesMasterProvider);
    final depts = ref.watch(adminDepartmentsProvider).value ?? const [];

    return rolesAsync.when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('$e')),
      data: (roles) => ListView(
        padding: EdgeInsets.all(hPad),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${roles.length} Standard Functional Roles', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: () async {
                  final ctrl = TextEditingController();
                  int? deptId = depts.isNotEmpty ? (depts.first['id'] as num).toInt() : null;
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => StatefulBuilder(
                      builder: (ctx, setS) => AlertDialog(
                        title: const Text('Add Functional Role'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (depts.isNotEmpty)
                              NaukriSelectField<int>(
                                label: 'Department',
                                value: deptId,
                                options: depts
                                    .map((d) => NaukriSelectOption<int>(value: (d['id'] as num).toInt(), label: d['name'].toString()))
                                    .toList(),
                                onChanged: (v) => setS(() => deptId = v),
                              ),
                            const SizedBox(height: 10),
                            TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Role Title')),
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Role')),
                        ],
                      ),
                    ),
                  );
                  if (ok == true && ctrl.text.trim().isNotEmpty) {
                    await ref.read(adminRepositoryProvider).addRoleMaster(departmentId: deptId, name: ctrl.text);
                    ref.invalidate(adminRolesMasterProvider);
                  }
                  disposeAfterDialogTransition([ctrl]);
                },
                icon: const Icon(LucideIcons.plus, size: 15),
                label: const Text('Add Role'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...roles.map((r) {
            final deptName = (r['departments_master'] as Map?)?['name']?.toString() ?? 'General';
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: SwitchListTile(
                title: Text(r['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('Department: $deptName'),
                value: r['is_active'] != false,
                onChanged: (v) async {
                  await ref.read(adminRepositoryProvider).toggleTaxonomyActive('roles_master', (r['id'] as num).toInt(), v);
                  ref.invalidate(adminRolesMasterProvider);
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _InstitutesTab extends ConsumerWidget {
  const _InstitutesTab({required this.hPad});
  final double hPad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(adminInstitutesProvider).when(
      loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
      error: (e, _) => Center(child: Text('$e')),
      data: (institutes) => ListView(
        padding: EdgeInsets.all(hPad),
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${institutes.length} Premier & Campus Institutes', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              FilledButton.icon(
                onPressed: () async {
                  final nameCtrl = TextEditingController();
                  final cityCtrl = TextEditingController();
                  String tier = 'tier_1';
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => StatefulBuilder(
                      builder: (ctx, setS) => AlertDialog(
                        title: const Text('Add Master Institute'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Institute Name')),
                            const SizedBox(height: 10),
                            TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City')),
                            const SizedBox(height: 10),
                            NaukriSelectField<String>(
                              label: 'Tier',
                              value: tier,
                              options: const [
                                NaukriSelectOption(value: 'tier_1', label: 'Tier 1 (IIT/IIM/NIT)'),
                                NaukriSelectOption(value: 'tier_2', label: 'Tier 2'),
                                NaukriSelectOption(value: 'standard', label: 'Standard Accredited'),
                              ],
                              onChanged: (v) => setS(() => tier = v ?? 'standard'),
                            ),
                          ],
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Institute')),
                        ],
                      ),
                    ),
                  );
                  if (ok == true && nameCtrl.text.trim().isNotEmpty) {
                    await ref.read(adminRepositoryProvider).addInstitute(name: nameCtrl.text, city: cityCtrl.text, tier: tier);
                    ref.invalidate(adminInstitutesProvider);
                    ref.invalidate(taxonomyProvider);
                  }
                  disposeAfterDialogTransition([nameCtrl, cityCtrl]);
                },
                icon: const Icon(LucideIcons.plus, size: 15),
                label: const Text('Add Institute'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...institutes.map((inst) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: SwitchListTile(
                title: Text(inst['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${inst['city']} · ${inst['tier'].toString().toUpperCase()}'),
                value: inst['is_active'] != false,
                onChanged: (v) async {
                  await ref.read(adminRepositoryProvider).toggleTaxonomyActive('institutes_master', (inst['id'] as num).toInt(), v);
                  ref.invalidate(adminInstitutesProvider);
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

class AdminAssessmentsCmsPage extends ConsumerStatefulWidget {
  const AdminAssessmentsCmsPage({super.key});

  @override
  ConsumerState<AdminAssessmentsCmsPage> createState() => _AdminAssessmentsCmsPageState();
}

class _AdminAssessmentsCmsPageState extends ConsumerState<AdminAssessmentsCmsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _addAssessment() async {
    final titleCtrl = TextEditingController();
    final skillCtrl = TextEditingController(text: 'Flutter');
    final descCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '15');
    final passCtrl = TextEditingController(text: '70');
    String diff = 'intermediate';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Create Proctored Skill Assessment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Assessment Title')),
                const SizedBox(height: 10),
                TextField(controller: skillCtrl, decoration: const InputDecoration(labelText: 'Target Skill Name')),
                const SizedBox(height: 10),
                NaukriSelectField<String>(
                  label: 'Difficulty',
                  value: diff,
                  options: const [
                    NaukriSelectOption(value: 'beginner', label: 'Beginner'),
                    NaukriSelectOption(value: 'intermediate', label: 'Intermediate'),
                    NaukriSelectOption(value: 'advanced', label: 'Advanced'),
                  ],
                  onChanged: (v) => setS(() => diff = v ?? 'intermediate'),
                ),
                const SizedBox(height: 10),
                TextField(controller: durCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (minutes)')),
                const SizedBox(height: 10),
                TextField(controller: passCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pass Score (%)')),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create Assessment')),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).createAssessment(
            title: titleCtrl.text,
            skillName: skillCtrl.text,
            difficulty: diff,
            durationMinutes: int.tryParse(durCtrl.text.trim()) ?? 15,
            passScorePct: int.tryParse(passCtrl.text.trim()) ?? 70,
            description: descCtrl.text,
          );
      ref.invalidate(adminAssessmentsProvider);
    }
    disposeAfterDialogTransition([titleCtrl, skillCtrl, descCtrl, durCtrl, passCtrl]);
  }

  Future<void> _addMini() async {
    String kind = 'mini_news';
    final titleCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    final tagCtrl = TextEditingController(text: 'Hiring Insight');
    final bodyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Publish CMS Mini / Campus Event'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NaukriSelectField<String>(
                  label: 'Content Kind',
                  value: kind,
                  options: const [
                    NaukriSelectOption(value: 'mini_news', label: 'Naukri 360 Mini News'),
                    NaukriSelectOption(value: 'campus_contest', label: 'Campus Hackathon / Contest'),
                    NaukriSelectOption(value: 'webinar', label: 'Career Webinar'),
                    NaukriSelectOption(value: 'career_blog', label: 'Career Guidance Blog'),
                    NaukriSelectOption(value: 'hero_banner', label: 'Homepage Hero Spotlight'),
                  ],
                  onChanged: (v) => setLocal(() => kind = v ?? 'mini_news'),
                ),
                const SizedBox(height: 10),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                const SizedBox(height: 10),
                TextField(controller: subCtrl, decoration: const InputDecoration(labelText: 'Subtitle')),
                const SizedBox(height: 10),
                TextField(controller: tagCtrl, decoration: const InputDecoration(labelText: 'Badge Tag')),
                const SizedBox(height: 10),
                TextField(controller: bodyCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Article / Summary')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish')),
          ],
        ),
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await ref.read(adminRepositoryProvider).createCmsMini(
            kind: kind,
            title: titleCtrl.text,
            subtitle: subCtrl.text,
            tag: tagCtrl.text,
            bodyMd: bodyCtrl.text,
          );
      ref.invalidate(adminCmsMinisProvider);
    }
    disposeAfterDialogTransition([titleCtrl, subCtrl, tagCtrl, bodyCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final tier = Breakpoints.of(context);
    final hPad = tier == ScreenTier.mobile ? 14.0 : 24.0;

    return Column(
      children: [
        Container(
          color: NaukriColors.card,
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: TabBar(
            controller: _tabCtrl,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'CMS Minis, Webinars & Contests'),
              Tab(text: 'Proctored Skill Assessments'),
              Tab(text: 'Homepage Layout & Ads'),
              Tab(text: 'Blog & Programmatic SEO'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabCtrl,
            children: [
              ref.watch(adminCmsMinisProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (items) => ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${items.length} CMS Entries', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            FilledButton.icon(onPressed: _addMini, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Publish Entry')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...items.map((m) {
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: SwitchListTile(
                              title: Text('${m['title']} [${m['kind']}]', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(m['subtitle']?.toString() ?? ''),
                              value: m['is_published'] == true,
                              onChanged: (v) async {
                                await ref.read(adminRepositoryProvider).toggleCmsMini((m['id'] as num).toInt(), v);
                                ref.invalidate(adminCmsMinisProvider);
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
              ref.watch(adminAssessmentsProvider).when(
                    loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
                    error: (e, _) => Center(child: Text('$e')),
                    data: (tests) => ListView(
                      padding: EdgeInsets.all(hPad),
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${tests.length} Skill Certification Tests', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            FilledButton.icon(onPressed: _addAssessment, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Add Assessment')),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...tests.map((a) {
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: SwitchListTile(
                              title: Text('${a['title']} (${a['skill_name']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('${a['difficulty'].toString().toUpperCase()} · ${a['duration_minutes']} min · Pass: ${a['pass_score_pct']}%'),
                              value: a['is_active'] == true,
                              onChanged: (v) async {
                                await ref.read(adminRepositoryProvider).toggleAssessment((a['id'] as num).toInt(), v);
                                ref.invalidate(adminAssessmentsProvider);
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
              _HomepageAdsTab(hPad: hPad),
              _BlogSeoTab(hPad: hPad),
            ],
          ),
        ),
      ],
    );
  }
}

class _SalesQuotesTab extends ConsumerWidget {
  const _SalesQuotesTab({required this.hPad});
  final double hPad;

  Future<void> _createQuote(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final clientCtrl = TextEditingController();
    final postsCtrl = TextEditingController(text: '25');
    final resdexCtrl = TextEditingController(text: '500');
    final amtCtrl = TextEditingController(text: '149999');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generate Proforma B2B Quote'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: clientCtrl, decoration: const InputDecoration(labelText: 'Enterprise Client / Account Name *')),
            const SizedBox(height: 10),
            TextField(controller: postsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Job Slots Included')),
            const SizedBox(height: 10),
            TextField(controller: resdexCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Resdex Views / Unlocks')),
            const SizedBox(height: 10),
            TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Custom Package Price (INR excl. GST)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Issue Proforma')),
        ],
      ),
    );
    if (ok == true && clientCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {
        'id': 'QT-${DateTime.now().millisecondsSinceEpoch % 100000}',
        'client': clientCtrl.text.trim(),
        'job_slots': int.tryParse(postsCtrl.text.trim()) ?? 25,
        'resdex_unlocks': int.tryParse(resdexCtrl.text.trim()) ?? 500,
        'amount_inr': num.tryParse(amtCtrl.text.trim()) ?? 149999,
        'status': 'sent',
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('sales_custom_quotes', {'items': list}, description: 'B2B Custom Deal Desk Quotes');
      ref.invalidate(adminSystemSettingProvider('sales_custom_quotes'));
    }
    disposeAfterDialogTransition([clientCtrl, postsCtrl, resdexCtrl, amtCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(adminSystemSettingProvider('sales_custom_quotes')).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (cur) {
            final quotes = List<Map<String, dynamic>>.from(
              (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
            );
            return ListView(
              padding: EdgeInsets.all(hPad),
              children: [
                AdminHeaderBanner(
                  tag: 'SALES CRM & CUSTOM QUOTES',
                  title: 'Enterprise Proforma Invoices & Deal Desk',
                  subtitle: 'Configure custom multi-branch job/Resdex bundles with GST SAC 998519 billing terms.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => _createQuote(context, ref, cur),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('New Proforma Quote'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (quotes.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No custom enterprise quotes issued yet.'))))
                else
                  ...quotes.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final q = entry.value;
                    final amt = (q['amount_inr'] as num?) ?? 0;
                    final st = q['status']?.toString() ?? 'sent';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: const CircleAvatar(backgroundColor: NaukriColors.primaryBlueTint, child: Icon(LucideIcons.fileSpreadsheet, size: 17, color: NaukriColors.primaryBlue)),
                        title: Text('${q['id']} · ${q['client']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${q['job_slots']} Jobs + ${q['resdex_unlocks']} Resdex · ${NaukriFormatters.formatSingleCtcInr(amt)} + 18% GST'),
                        trailing: OutlinedButton(
                          onPressed: () async {
                            final next = List<Map<String, dynamic>>.from(quotes);
                            next[idx] = {...q, 'status': st == 'approved' ? 'sent' : 'approved'};
                            await ref.read(adminRepositoryProvider).saveSystemSetting('sales_custom_quotes', {'items': next});
                            ref.invalidate(adminSystemSettingProvider('sales_custom_quotes'));
                          },
                          child: Text(st == 'approved' ? 'Approved' : 'Mark Approved'),
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        );
  }
}

class _TaxGeoRefundsTab extends ConsumerWidget {
  const _TaxGeoRefundsTab({required this.hPad});
  final double hPad;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: EdgeInsets.all(hPad),
      children: const [
        AdminHeaderBanner(
          tag: 'GEO-PRICING, GST & RECONCILIATION',
          title: 'Multi-Currency Pricing & Tax Compliance',
          subtitle: 'Manage India GST (18% SAC 998519), TDS deduction rules, GCC (AED/SAR) regional pricing & refund reconciliation.',
        ),
        SizedBox(height: 14),
        AdminSettingSwitchesCard(
          settingKey: 'billing_tax_config',
          title: 'Taxation & Geo-Currency Settlement Switches',
          subtitle: 'Applies automatically to checkout invoices and enterprise proformas.',
          options: [
            (key: 'gst_18_enabled', label: 'Apply 18% GST (CGST/SGST/IGST) on Domestic INR Invoices', desc: 'Mandatory tax split on corporate tax invoices under SAC 998519.'),
            (key: 'tds_credit_note_enabled', label: 'Enable Section 194J TDS Certificate Reconciliation', desc: 'Allows enterprise finance teams to upload Form 16A TDS claims.'),
            (key: 'gcc_currency_pricing', label: 'Enable AED / SAR Regional Multipliers for GCC Employers', desc: 'Applies 1.4x regional rate card for UAE & Saudi hiring portals.'),
            (key: 'auto_refund_scam_blocked', label: 'Require Dual Finance Approval for Credit Refunds >= INR 50,000', desc: 'Routes large reversals through Maker-Checker dual sign-off.'),
          ],
        ),
      ],
    );
  }
}

class _SearchWeightsTab extends ConsumerStatefulWidget {
  const _SearchWeightsTab({required this.hPad});
  final double hPad;

  @override
  ConsumerState<_SearchWeightsTab> createState() => _SearchWeightsTabState();
}

class _SearchWeightsTabState extends ConsumerState<_SearchWeightsTab> {
  double? _skillWeight;
  double? _recencyWeight;
  double? _kycBoost;
  double? _noticeWeight;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    return ref.watch(adminSystemSettingProvider('search_weights')).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (cur) {
            final skillW = _skillWeight ?? ((cur['skill_match'] as num?)?.toDouble() ?? 40);
            final recW = _recencyWeight ?? ((cur['recency_activity'] as num?)?.toDouble() ?? 25);
            final kycW = _kycBoost ?? ((cur['verified_kyc_boost'] as num?)?.toDouble() ?? 20);
            final noticeW = _noticeWeight ?? ((cur['notice_period_fit'] as num?)?.toDouble() ?? 15);

            return ListView(
              padding: EdgeInsets.all(widget.hPad),
              children: [
                const AdminHeaderBanner(
                  tag: 'SEARCH & RESDEX RELEVANCE',
                  title: 'Ranking Algorithm Weight Tunings',
                  subtitle: 'Calibrate how Jobs and Resdex search rank candidates and employer listings.',
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _WeightSlider(label: 'Skills & Synonym Match Weight', val: skillW, onChanged: (v) => setState(() => _skillWeight = v)),
                        _WeightSlider(label: 'Profile / Job Freshness Recency', val: recW, onChanged: (v) => setState(() => _recencyWeight = v)),
                        _WeightSlider(label: 'Verified KYC & Skill Badge Boost', val: kycW, onChanged: (v) => setState(() => _kycBoost = v)),
                        _WeightSlider(label: 'Notice Period / Immediate Joiner Fit', val: noticeW, onChanged: (v) => setState(() => _noticeWeight = v)),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _saving
                              ? null
                              : () async {
                                  setState(() => _saving = true);
                                  try {
                                    await ref.read(adminRepositoryProvider).saveSystemSetting(
                                          'search_weights',
                                          {
                                            'skill_match': skillW.round(),
                                            'recency_activity': recW.round(),
                                            'verified_kyc_boost': kycW.round(),
                                            'notice_period_fit': noticeW.round(),
                                          },
                                          description: 'Search Ranking Weights',
                                        );
                                    await ref.read(adminRepositoryProvider).logAdminAudit(
                                          action: 'update_search_weights',
                                          entityType: 'system_settings',
                                          entityId: 'search_weights',
                                          reason: 'Calibrated search relevance multipliers',
                                        );
                                    ref.invalidate(adminSystemSettingProvider('search_weights'));
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Search ranking weights saved.')));
                                    }
                                  } finally {
                                    if (mounted) setState(() => _saving = false);
                                  }
                                },
                          icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
                          label: Text(_saving ? 'Saving...' : 'Save Ranking Weights'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
  }
}

class _WeightSlider extends StatelessWidget {
  const _WeightSlider({required this.label, required this.val, required this.onChanged});
  final String label;
  final double val;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
            Text('${val.round()}%', style: const TextStyle(fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
          ],
        ),
        Slider(value: val.clamp(0, 100), min: 0, max: 100, divisions: 20, onChanged: onChanged),
      ],
    );
  }
}

class _ZeroResultFeedbackTab extends ConsumerWidget {
  const _ZeroResultFeedbackTab({required this.hPad});
  final double hPad;

  Future<void> _addRuleDialog(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final qCtrl = TextEditingController();
    final mapCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Search Synonym / Parser Fix'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: qCtrl, decoration: const InputDecoration(labelText: 'Zero-Result Term / Missed Resume Token *')),
            const SizedBox(height: 10),
            TextField(controller: mapCtrl, decoration: const InputDecoration(labelText: 'Mapped Canonical Skill / Synonym *')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save Synonym Fix')),
        ],
      ),
    );
    if (ok == true && qCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {'term': qCtrl.text.trim(), 'mapped_to': mapCtrl.text.trim(), 'status': 'active'});
      await ref.read(adminRepositoryProvider).saveSystemSetting('search_zero_results', {'items': list}, description: 'Zero-result query & AI parser taxonomy fixes');
      ref.invalidate(adminSystemSettingProvider('search_zero_results'));
    }
    disposeAfterDialogTransition([qCtrl, mapCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(adminSystemSettingProvider('search_zero_results')).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (cur) {
            final items = List<Map<String, dynamic>>.from(
              (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
            );
            return ListView(
              padding: EdgeInsets.all(hPad),
              children: [
                AdminHeaderBanner(
                  tag: 'AI PARSER & ZERO-RESULT LOOP',
                  title: 'Synonym Mappings & Failed Query Remediation',
                  subtitle: 'Map unindexed acronyms (e.g. "k8s" -> "Kubernetes", "GenAI" -> "Generative AI") to eliminate zero-result searches.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => _addRuleDialog(context, ref, cur),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('Add Synonym Mapping'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No zero-result synonym mappings logged yet.'))))
                else
                  ...items.map((item) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: NaukriColors.purpleTint, child: Icon(LucideIcons.sparkles, size: 16, color: NaukriColors.purple)),
                          title: Text('${item['term']} -> ${item['mapped_to']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('Resolver Status: ${item['status'] ?? 'active'}'),
                        ),
                      )),
              ],
            );
          },
        );
  }
}

class _HomepageAdsTab extends ConsumerWidget {
  const _HomepageAdsTab({required this.hPad});
  final double hPad;

  static const _defaultSections = <Map<String, dynamic>>[
    {'id': 'hero_search', 'title': 'Unified Job & Skill Search Pill', 'visible': true},
    {'id': 'minis_stories', 'title': 'Career Minis, Webinars & Contests', 'visible': true},
    {'id': 'top_hiring', 'title': 'Top Hiring Companies & Unicorns', 'visible': true},
    {'id': 'recommended_jobs', 'title': 'AI Matched Recommendations', 'visible': true},
    {'id': 'campus_spotlight', 'title': 'Naukri Campus & Pathfinder Spotlight', 'visible': true},
  ];

  Future<void> _addAdDialog(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final sponsorCtrl = TextEditingController();
    final slotCtrl = TextEditingController(text: 'Search Sidebar Banner · Top 1');
    final ctrCtrl = TextEditingController(text: '3.8% CTR');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Book Sponsored Ad Slot'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: sponsorCtrl, decoration: const InputDecoration(labelText: 'Brand / Employer Sponsor *')),
            const SizedBox(height: 10),
            TextField(controller: slotCtrl, decoration: const InputDecoration(labelText: 'Placement Slot')),
            const SizedBox(height: 10),
            TextField(controller: ctrCtrl, decoration: const InputDecoration(labelText: 'Target CTR / Pacing')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Activate Slot')),
        ],
      ),
    );
    if (ok == true && sponsorCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {'sponsor': sponsorCtrl.text.trim(), 'slot': slotCtrl.text.trim(), 'ctr': ctrCtrl.text.trim(), 'active': true});
      await ref.read(adminRepositoryProvider).saveSystemSetting('ad_slots', {'items': list}, description: 'Sponsored Employer Ad Tech Slots');
      ref.invalidate(adminSystemSettingProvider('ad_slots'));
    }
    disposeAfterDialogTransition([sponsorCtrl, slotCtrl, ctrCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layoutAsync = ref.watch(adminSystemSettingProvider('homepage_layout'));
    final adsAsync = ref.watch(adminSystemSettingProvider('ad_slots'));

    return ListView(
      padding: EdgeInsets.all(hPad),
      children: [
        const AdminHeaderBanner(
          tag: 'HOMEPAGE LAYOUT & SPONSORED ADS',
          title: 'Dynamic Portal Merchandising & Ad Tech Slots',
          subtitle: 'Reorder seeker homepage modules and track employer branding banner placements.',
        ),
        const SizedBox(height: 14),
        layoutAsync.when(
          loading: () => const NaukriListSkeleton(count: 3, padding: EdgeInsets.zero),
          error: (e, _) => Text('Error: $e'),
          data: (cur) {
            final sections = (cur['sections'] is List && (cur['sections'] as List).isNotEmpty)
                ? List<Map<String, dynamic>>.from((cur['sections'] as List).map((e) => Map<String, dynamic>.from(e as Map)))
                : List<Map<String, dynamic>>.from(_defaultSections.map((e) => Map<String, dynamic>.from(e)));
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Seeker Homepage Section Order', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 8),
                    ...sections.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final sec = entry.value;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${idx + 1}. ${sec['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: 'Move Up',
                              onPressed: idx == 0
                                  ? null
                                  : () async {
                                      final next = List<Map<String, dynamic>>.from(sections);
                                      final tmp = next[idx - 1];
                                      next[idx - 1] = next[idx];
                                      next[idx] = tmp;
                                      await ref.read(adminRepositoryProvider).saveSystemSetting('homepage_layout', {'sections': next});
                                      ref.invalidate(adminSystemSettingProvider('homepage_layout'));
                                    },
                              icon: const Icon(LucideIcons.arrowUp, size: 16),
                            ),
                            IconButton(
                              tooltip: 'Move Down',
                              onPressed: idx == sections.length - 1
                                  ? null
                                  : () async {
                                      final next = List<Map<String, dynamic>>.from(sections);
                                      final tmp = next[idx + 1];
                                      next[idx + 1] = next[idx];
                                      next[idx] = tmp;
                                      await ref.read(adminRepositoryProvider).saveSystemSetting('homepage_layout', {'sections': next});
                                      ref.invalidate(adminSystemSettingProvider('homepage_layout'));
                                    },
                              icon: const Icon(LucideIcons.arrowDown, size: 16),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        adsAsync.when(
          loading: () => const NaukriListSkeleton(count: 2, padding: EdgeInsets.zero),
          error: (e, _) => Text('Error: $e'),
          data: (cur) {
            final ads = List<Map<String, dynamic>>.from(
              (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
            );
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text('Ad-Tech Sponsored Slots', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                        FilledButton.icon(
                          onPressed: () => _addAdDialog(context, ref, cur),
                          icon: const Icon(LucideIcons.plus, size: 14),
                          label: const Text('Add Ad Slot'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (ads.isEmpty)
                      const Text('No active sponsored brand banners.', style: TextStyle(color: NaukriColors.mutedText))
                    else
                      ...ads.map((a) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(LucideIcons.megaphone, size: 17, color: NaukriColors.coralAccent),
                            title: Text('${a['sponsor']} · ${a['slot']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('Benchmark: ${a['ctr']}'),
                          )),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BlogSeoTab extends ConsumerWidget {
  const _BlogSeoTab({required this.hPad});
  final double hPad;

  Future<void> _addSeoPageDialog(BuildContext context, WidgetRef ref, Map<String, dynamic> cur) async {
    final slugCtrl = TextEditingController(text: 'flutter-jobs-in-bengaluru');
    final titleCtrl = TextEditingController(text: 'Top Flutter Developer Jobs in Bengaluru (2026) | Naukri Next');
    final descCtrl = TextEditingController(text: 'Apply directly to KYC-verified product & startup Flutter jobs in Bengaluru.');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish Programmatic SEO / Blog Entry'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: slugCtrl, decoration: const InputDecoration(labelText: 'Canonical Slug / URL Path *')),
            const SizedBox(height: 10),
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'SEO Meta Title *')),
            const SizedBox(height: 10),
            TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Meta Description & JSON-LD Summary')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Publish SEO Entry')),
        ],
      ),
    );
    if (ok == true && slugCtrl.text.trim().isNotEmpty) {
      final list = List<Map<String, dynamic>>.from(
        (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      list.insert(0, {
        'slug': slugCtrl.text.trim(),
        'title': titleCtrl.text.trim(),
        'desc': descCtrl.text.trim(),
        'json_ld': true,
      });
      await ref.read(adminRepositoryProvider).saveSystemSetting('seo_pages', {'items': list}, description: 'Programmatic SEO Landing Pages & Career Blog');
      ref.invalidate(adminSystemSettingProvider('seo_pages'));
    }
    disposeAfterDialogTransition([slugCtrl, titleCtrl, descCtrl]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(adminSystemSettingProvider('seo_pages')).when(
          loading: () => const NaukriListSkeleton(padding: EdgeInsets.all(20)),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (cur) {
            final pages = List<Map<String, dynamic>>.from(
              (cur['items'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)),
            );
            return ListView(
              padding: EdgeInsets.all(hPad),
              children: [
                AdminHeaderBanner(
                  tag: 'BLOG CMS & PROGRAMMATIC SEO',
                  title: 'Meta Tags, Sitemaps & JobPosting JSON-LD',
                  subtitle: 'Manage indexed city/skill landing pages and career advice articles for organic search.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => _addSeoPageDialog(context, ref, cur),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('Publish SEO Page'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (pages.isEmpty)
                  const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No programmatic SEO pages published yet.'))))
                else
                  ...pages.map((p) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: const CircleAvatar(backgroundColor: NaukriColors.emeraldTint, child: Icon(LucideIcons.globe, size: 16, color: NaukriColors.emerald)),
                          title: Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('/${p['slug']} · ${p['desc']}'),
                        ),
                      )),
              ],
            );
          },
        );
  }
}
