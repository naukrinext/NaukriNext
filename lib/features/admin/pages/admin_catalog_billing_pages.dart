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
    _tabCtrl = TabController(length: 3, vsync: this);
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
    codeCtrl.dispose();
    nameCtrl.dispose();
    priceCtrl.dispose();
    daysCtrl.dispose();
    featsCtrl.dispose();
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
    priceCtrl.dispose();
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
    codeCtrl.dispose();
    pctCtrl.dispose();
    usesCtrl.dispose();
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
            isScrollable: tier == ScreenTier.mobile,
            tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
            tabs: const [
              Tab(text: 'Subscription Plans'),
              Tab(text: 'Promo Codes'),
              Tab(text: 'Global Credit Ledger'),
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
    _tabCtrl = TabController(length: 6, vsync: this);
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
    nameCtrl.dispose();
    catCtrl.dispose();
    aliasCtrl.dispose();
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
    cityCtrl.dispose();
    stateCtrl.dispose();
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
                  ctrl.dispose();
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
                  ctrl.dispose();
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
                  nameCtrl.dispose();
                  cityCtrl.dispose();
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
    _tabCtrl = TabController(length: 2, vsync: this);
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
    titleCtrl.dispose();
    skillCtrl.dispose();
    descCtrl.dispose();
    durCtrl.dispose();
    passCtrl.dispose();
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
    titleCtrl.dispose();
    subCtrl.dispose();
    tagCtrl.dispose();
    bodyCtrl.dispose();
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
            isScrollable: tier == ScreenTier.mobile,
            tabAlignment: tier == ScreenTier.mobile ? TabAlignment.start : TabAlignment.fill,
            tabs: const [
              Tab(text: 'CMS Minis, Webinars & Contests'),
              Tab(text: 'Proctored Skill Assessments'),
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
            ],
          ),
        ),
      ],
    );
  }
}
