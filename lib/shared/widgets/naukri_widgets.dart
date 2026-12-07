import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../app/theme/breakpoints.dart';
import '../../app/theme/naukri_colors.dart';
import '../../core/providers/supabase_providers.dart';
import '../../core/ui/app_messenger.dart';
import '../../core/utils/formatters.dart';
import '../../shared/models/job_models.dart';
import '../../shared/models/user_models.dart';
import 'naukri_motion.dart';
import 'naukri_pickers.dart';

class NaukriBrandLogo extends StatelessWidget {
  const NaukriBrandLogo({
    super.key,
    this.portalLabel,
    this.compact = false,
    this.onDark = false,
  });

  final String? portalLabel;
  final bool compact;
  final bool onDark;

  static const Color _brandNavy = Color(0xFF002677);
  static const Color _brandOrange = Color(0xFFFF6B00);
  static const Color _brandOrangeOnDark = Color(0xFFFF8C24);

  @override
  Widget build(BuildContext context) {
    final fontSize = compact ? 22.0 : 26.0;
    final darkShadows = onDark
        ? const [Shadow(color: Color(0x45051A47), blurRadius: 8, offset: Offset(0, 2))]
        : null;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Naukri',
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w900,
                    color: onDark ? Colors.white : _brandNavy,
                    letterSpacing: -0.7,
                    height: 1.05,
                    shadows: darkShadows,
                  ),
                ),
                TextSpan(
                  text: 'Next',
                  style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w900,
                    color: onDark ? _brandOrangeOnDark : _brandOrange,
                    letterSpacing: -0.7,
                    height: 1.05,
                    shadows: darkShadows,
                  ),
                ),
              ],
            ),
            maxLines: 1,
          ),
          if (portalLabel != null) ...[
            const SizedBox(height: 2),
            Text(
              portalLabel!,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: onDark ? Colors.white.withValues(alpha: 0.90) : NaukriColors.mutedText,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Clean pastel icon square inside a crisp `#FFFFFF` hairline rounded tile matching mobile Home grid.
class NaukriQuickActionTile extends StatelessWidget {
  const NaukriQuickActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.iconBgColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color iconColor;
  final Color iconBgColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return NaukriHoverSurface(
      onTap: onTap,
      borderRadius: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 19, color: iconColor),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: NaukriColors.navyInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Iconic Naukri 3-Slot Pill Search Bar (Skills/Companies | Experience | Location + Search CTA)
class NaukriPillSearchBar extends StatefulWidget {
  const NaukriPillSearchBar({
    super.key,
    this.initialQuery = '',
    this.initialCity = '',
    this.initialExpYears,
    required this.onSearch,
  });

  final String initialQuery;
  final String initialCity;
  final int? initialExpYears;
  final void Function(String query, int? expYears, String city) onSearch;

  @override
  State<NaukriPillSearchBar> createState() => _NaukriPillSearchBarState();
}

class _NaukriPillSearchBarState extends State<NaukriPillSearchBar> {
  late final TextEditingController _queryCtrl;
  late final TextEditingController _cityCtrl;
  final FocusNode _queryFocus = FocusNode();
  final FocusNode _cityFocus = FocusNode();
  bool _focused = false;
  bool _hovered = false;
  int? _expYears;

  @override
  void initState() {
    super.initState();
    _queryCtrl = TextEditingController(text: widget.initialQuery);
    _cityCtrl = TextEditingController(text: widget.initialCity);
    _expYears = widget.initialExpYears;
    _queryFocus.addListener(_syncFocus);
    _cityFocus.addListener(_syncFocus);
  }

  @override
  void didUpdateWidget(covariant NaukriPillSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialQuery != oldWidget.initialQuery &&
        widget.initialQuery != _queryCtrl.text) {
      _queryCtrl.value = TextEditingValue(
        text: widget.initialQuery,
        selection: TextSelection.collapsed(offset: widget.initialQuery.length),
      );
    }
    if (widget.initialCity != oldWidget.initialCity &&
        widget.initialCity != _cityCtrl.text) {
      _cityCtrl.value = TextEditingValue(
        text: widget.initialCity,
        selection: TextSelection.collapsed(offset: widget.initialCity.length),
      );
    }
    if (widget.initialExpYears != oldWidget.initialExpYears) {
      setState(() => _expYears = widget.initialExpYears);
    }
  }

  void _syncFocus() {
    final next = _queryFocus.hasFocus || _cityFocus.hasFocus;
    if (next != _focused && mounted) {
      setState(() => _focused = next);
    }
  }

  @override
  void dispose() {
    _queryFocus.removeListener(_syncFocus);
    _cityFocus.removeListener(_syncFocus);
    _queryFocus.dispose();
    _cityFocus.dispose();
    _queryCtrl.dispose();
    _cityCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fast = NaukriMotion.durationOf(context, NaukriMotion.fast);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth.isFinite
            ? constraints.maxWidth < Breakpoints.tabletMin
            : Breakpoints.isMobile(context);
        if (isNarrow) {
          return AnimatedContainer(
            duration: fast,
            curve: NaukriMotion.curve,
            decoration: BoxDecoration(
              color: NaukriColors.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _focused ? NaukriColors.primaryBlue : NaukriColors.hairline,
                width: _focused ? 1.4 : 1,
              ),
              boxShadow: _focused
                  ? const [BoxShadow(color: Color(0x16275DF5), blurRadius: 16, offset: Offset(0, 4))]
                  : const [BoxShadow(color: Color(0x06121224), blurRadius: 10, offset: Offset(0, 2))],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(LucideIcons.search, size: 18, color: NaukriColors.primaryBlue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _queryCtrl,
                      focusNode: _queryFocus,
                      style: const TextStyle(fontSize: 14.5, color: NaukriColors.navyInk),
                      onSubmitted: (_) => widget.onSearch(_queryCtrl.text, _expYears, _cityCtrl.text),
                      decoration: const InputDecoration(
                        hintText: 'Skills, designations, companies',
                        hintStyle: TextStyle(fontSize: 14, color: NaukriColors.mutedText),
                        filled: false,
                        fillColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        focusColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  NaukriPressableScale(
                    child: FilledButton(
                      onPressed: () => widget.onSearch(_queryCtrl.text, _expYears, _cityCtrl.text),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        minimumSize: const Size(64, 34),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Search'),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedContainer(
            duration: fast,
            curve: NaukriMotion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            decoration: BoxDecoration(
              color: NaukriColors.card,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _focused
                    ? NaukriColors.primaryBlue
                    : (_hovered ? NaukriColors.primaryBlue.withValues(alpha: 0.45) : NaukriColors.hairline),
                width: _focused ? 1.4 : 1,
              ),
              boxShadow: _focused
                  ? const [BoxShadow(color: Color(0x18275DF5), blurRadius: 22, offset: Offset(0, 6))]
                  : (_hovered
                      ? const [BoxShadow(color: Color(0x10121224), blurRadius: 20, offset: Offset(0, 6))]
                      : const [BoxShadow(color: Color(0x0B121224), blurRadius: 18, offset: Offset(0, 4))]),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.search, size: 19, color: NaukriColors.primaryBlue),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _queryCtrl,
                    focusNode: _queryFocus,
                    style: const TextStyle(fontSize: 14.5, color: NaukriColors.navyInk),
                    onSubmitted: (_) => widget.onSearch(_queryCtrl.text, _expYears, _cityCtrl.text),
                    decoration: const InputDecoration(
                      hintText: 'Enter skills / designations / companies',
                      hintStyle: TextStyle(fontSize: 14, color: NaukriColors.mutedText),
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                    ),
                  ),
                ),
                Container(width: 1, height: 26, color: NaukriColors.hairline),
                const SizedBox(width: 10),
                SizedBox(
                  width: 148,
                  child: NaukriCompactDropdown<int?>(
                    value: _expYears,
                    hint: 'Experience',
                    leadingIcon: LucideIcons.briefcase,
                    options: [
                      const NaukriSelectOption<int?>(value: null, label: 'Any Exp'),
                      const NaukriSelectOption<int?>(value: 0, label: 'Fresher (0 Yr)'),
                      ...List.generate(
                        20,
                        (i) => NaukriSelectOption<int?>(
                          value: i + 1,
                          label: '${i + 1} ${i == 0 ? 'Year' : 'Years'}',
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _expYears = v),
                  ),
                ),
                Container(width: 1, height: 26, color: NaukriColors.hairline),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _cityCtrl,
                    focusNode: _cityFocus,
                    style: const TextStyle(fontSize: 14.5, color: NaukriColors.navyInk),
                    onSubmitted: (_) => widget.onSearch(_queryCtrl.text, _expYears, _cityCtrl.text),
                    decoration: const InputDecoration(
                      hintText: 'Enter location',
                      hintStyle: TextStyle(fontSize: 14, color: NaukriColors.mutedText),
                      prefixIcon: Icon(LucideIcons.mapPin, size: 16, color: NaukriColors.mutedText),
                      filled: false,
                      fillColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                NaukriPressableScale(
                  child: FilledButton(
                    onPressed: () => widget.onSearch(_queryCtrl.text, _expYears, _cityCtrl.text),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('Search'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Naukri-exact Job Card with Company Tile, Rating, Hiring Pulse, Skills, and Bookmark/Apply
class NaukriJobCard extends StatefulWidget {
  const NaukriJobCard({
    super.key,
    required this.job,
    required this.onTap,
    this.onSaveToggle,
    this.onQuickApply,
    this.isSelected = false,
  });

  final JobPosting job;
  final VoidCallback onTap;
  final VoidCallback? onSaveToggle;
  final VoidCallback? onQuickApply;
  final bool isSelected;

  @override
  State<NaukriJobCard> createState() => _NaukriJobCardState();
}

class _NaukriJobCardState extends State<NaukriJobCard> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    final fast = NaukriMotion.durationOf(context, NaukriMotion.fast);
    final quick = NaukriMotion.durationOf(context, NaukriMotion.quick);
    final salaryStr = NaukriFormatters.formatSalaryRange(
      minAmount: j.salaryMin,
      maxAmount: j.salaryMax,
      currency: j.salaryCurrency,
      hideSalary: j.hideSalary,
    );
    final expStr = NaukriFormatters.formatExperienceMonths(j.expMinMonths, j.expMaxMonths);
    final cityStr = j.cityNames.isEmpty ? 'Pan India' : j.cityNames.take(2).join(', ');
    final modeLabel = j.workMode == 'wfh'
        ? 'Remote'
        : j.workMode == 'hybrid'
            ? 'Hybrid'
            : 'On-site';
    final empLabel = j.employmentType == 'internship'
        ? 'Internship'
        : j.employmentType == 'contract'
            ? 'Contract'
            : j.employmentType == 'part_time'
                ? 'Part Time'
                : 'Full Time';

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.988 : 1.0,
          duration: quick,
          curve: NaukriMotion.curve,
          child: AnimatedContainer(
            duration: fast,
            curve: NaukriMotion.curve,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: widget.isSelected ? const Color(0xFFF5F8FF) : NaukriColors.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: widget.isSelected || _hovered
                    ? NaukriColors.primaryBlue.withValues(alpha: 0.65)
                    : NaukriColors.hairline,
                width: widget.isSelected ? 1.5 : 1,
              ),
              boxShadow: _hovered
                  ? const [BoxShadow(color: Color(0x120A367E), blurRadius: 18, offset: Offset(0, 6))]
                  : const [BoxShadow(color: Color(0x070F172A), blurRadius: 12, offset: Offset(0, 3))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Company + Job Title + Location (Zero overflow on 320px/2.0x)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: NaukriColors.primaryBlueTint,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: NaukriColors.hairline),
                      ),
                      alignment: Alignment.center,
                      clipBehavior: Clip.antiAlias,
                      child: (j.companyLogoUrl != null && j.companyLogoUrl!.isNotEmpty)
                          ? CachedNetworkImage(
                              imageUrl: j.companyLogoUrl!,
                              width: 48,
                              height: 48,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Text(
                                j.displayCompanyName.isNotEmpty ? j.displayCompanyName[0].toUpperCase() : 'N',
                                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                              ),
                            )
                          : Text(
                              j.displayCompanyName.isNotEmpty ? j.displayCompanyName[0].toUpperCase() : 'N',
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            j.displayCompanyName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: NaukriColors.slateText),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            j.title,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 15.5, color: NaukriColors.navyInk),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(LucideIcons.mapPin, size: 13, color: NaukriColors.mutedText),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  cityStr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: NaukriColors.mutedText),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Salary + Verified Badge + Save Pill (Cleanly wraps under extreme 2.0x text zoom)
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        salaryStr,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (j.isVerifiedOrg)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: NaukriColors.emeraldTint,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.circleCheck, size: 12, color: NaukriColors.emerald),
                                  SizedBox(width: 4),
                                  Text('Verified', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: NaukriColors.emerald)),
                                ],
                              ),
                            ),
                          if (widget.onSaveToggle != null)
                            NaukriPressableScale(
                              onTap: widget.onSaveToggle,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: j.isSaved ? NaukriColors.primaryBlueTint : NaukriColors.surfaceSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AnimatedSwitcher(
                                      duration: fast,
                                      switchInCurve: NaukriMotion.popCurve,
                                      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                                      child: Icon(
                                        j.isSaved ? Icons.bookmark_rounded : LucideIcons.bookmark,
                                        key: ValueKey(j.isSaved),
                                        size: 14,
                                        color: j.isSaved ? NaukriColors.primaryBlue : NaukriColors.mutedText,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      j.isSaved ? 'Saved' : 'Save',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: j.isSaved ? NaukriColors.primaryBlue : NaukriColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SoftGrayTag(label: empLabel),
                    _SoftGrayTag(label: modeLabel),
                    _SoftGrayTag(label: expStr),
                    if (j.jobType == 'hot_vacancy')
                      const _TagPill(icon: LucideIcons.flame, label: 'Hot Vacancy', bg: NaukriColors.coralTint, fg: NaukriColors.coralAccent),
                    if (j.jobType == 'walk_in')
                      const _TagPill(icon: LucideIcons.qrCode, label: 'Walk-In', bg: NaukriColors.purpleTint, fg: NaukriColors.purple),
                    if (j.buyoutSupported)
                      const _TagPill(icon: LucideIcons.sparkles, label: 'Buyout OK', bg: NaukriColors.primaryBlueTint, fg: NaukriColors.primaryBlue),
                  ],
                ),
                if (j.mustHaveSkills.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    j.mustHaveSkills.take(4).join('  ·  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText, fontWeight: FontWeight.w500),
                  ),
                ],
                if (widget.onQuickApply != null) ...[
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: fast,
                    transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
                    child: j.hasApplied
                        ? Container(
                            key: const ValueKey('applied'),
                            width: double.infinity,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: NaukriColors.emeraldTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.circleCheck, size: 15, color: NaukriColors.emerald),
                                SizedBox(width: 6),
                                Text('Applied', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: NaukriColors.emerald)),
                              ],
                            ),
                          )
                        : SizedBox(
                            key: const ValueKey('apply'),
                            width: double.infinity,
                            height: 44,
                            child: FilledButton(
                              onPressed: widget.onQuickApply,
                              style: FilledButton.styleFrom(
                                backgroundColor: NaukriColors.primaryBlue,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                              child: const Text('Apply Now'),
                            ),
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftGrayTag extends StatelessWidget {
  const _SoftGrayTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: NaukriColors.surfaceSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: NaukriColors.slateText),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.icon, required this.label, required this.bg, required this.fg});
  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular Naukri Profile Completeness Progress Ring
class ProfileCompletenessRing extends StatelessWidget {
  const ProfileCompletenessRing({
    super.key,
    required this.percentage,
    required this.initials,
    this.avatarUrl,
    this.size = 72,
  });

  final int percentage;
  final String initials;
  final String? avatarUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final pct = percentage.clamp(0, 100);
    final ringColor = pct >= 80
        ? NaukriColors.emerald
        : pct >= 50
            ? NaukriColors.primaryBlue
            : NaukriColors.coralAccent;
    final dur = NaukriMotion.durationOf(context, NaukriMotion.counter);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: pct / 100.0),
            duration: dur,
            curve: NaukriMotion.curve,
            builder: (_, val, _) => CustomPaint(
              size: Size(size, size),
              painter: _RingPainter(progress: val, color: ringColor),
            ),
          ),
          CircleAvatar(
            radius: (size - 14) / 2,
            backgroundColor: NaukriColors.primaryBlueTint,
            backgroundImage: (avatarUrl != null && avatarUrl!.isNotEmpty) ? CachedNetworkImageProvider(avatarUrl!) : null,
            child: (avatarUrl != null && avatarUrl!.isNotEmpty)
                ? null
                : Text(
                    initials,
                    style: TextStyle(
                      fontSize: size * 0.28,
                      fontWeight: FontWeight.w800,
                      color: NaukriColors.primaryBlue,
                    ),
                  ),
          ),
          Positioned(
            bottom: 0,
            child: AnimatedContainer(
              duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: ringColor,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: NaukriAnimatedCounter(
                value: pct,
                builder: (_, animPct) => Text(
                  '$animPct%',
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 4.5;
    final rect = Offset(stroke / 2, stroke / 2) & Size(size.width - stroke, size.height - stroke);
    final bgPaint = Paint()
      ..color = NaukriColors.hairline
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, fgPaint);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.color != color;
}

class AdaptiveNavDestination {
  const AdaptiveNavDestination({
    required this.label,
    required this.icon,
    required this.route,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final String route;
  final int badgeCount;
}

/// 3-Tier Adaptive Navigation Shell (Mobile BottomNav / Tablet NavigationRail / Desktop Naukri Mega-Header)
class AdaptivePortalShell extends ConsumerWidget {
  const AdaptivePortalShell({
    super.key,
    required this.portalName,
    required this.destinations,
    required this.currentRoute,
    required this.child,
    this.showHeaderSearch = false,
  });

  final String portalName;
  final List<AdaptiveNavDestination> destinations;
  final String currentRoute;
  final Widget child;
  final bool showHeaderSearch;

  int get _selectedIndex {
    final uri = Uri.tryParse(currentRoute);
    final path = uri?.path ?? currentRoute;
    for (int i = 0; i < destinations.length; i++) {
      if (currentRoute == destinations[i].route) return i;
    }
    int bestIndex = 0;
    int bestLen = -1;
    for (int i = 0; i < destinations.length; i++) {
      final r = Uri.tryParse(destinations[i].route)?.path ?? destinations[i].route;
      if (path == r || path.startsWith('$r/')) {
        if (r.length > bestLen) {
          bestLen = r.length;
          bestIndex = i;
        }
      }
    }
    return bestIndex;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tier = Breakpoints.of(context);
    final auth = ref.watch(authControllerProvider);
    final notifications = ref.watch(unreadNotificationsProvider).value ?? const [];
    final unreadCount = notifications.where((n) => !n.isRead).length;

    if (tier == ScreenTier.mobile) {
      final path = Uri.tryParse(currentRoute)?.path ?? currentRoute;
      final isSeekerHomeHero = path == '/seeker';
      final isJobDetailRoute = path.startsWith('/seeker/jobs/');
      final hideShellBars = isSeekerHomeHero || isJobDetailRoute;
      final bottomItems = destinations.take(5).toList();
      final overflowItems = destinations.length > 5 ? destinations.sublist(5) : const <AdaptiveNavDestination>[];
      final idx = _selectedIndex.clamp(0, math.max(0, bottomItems.length - 1)).toInt();
      return Scaffold(
        backgroundColor: NaukriColors.canvas,
        appBar: hideShellBars
            ? null
            : AppBar(
                titleSpacing: 12,
                title: const NaukriBrandLogo(compact: true),
                actions: [
                  if (overflowItems.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: 'More Portal Sections',
                      icon: const Icon(LucideIcons.layers, size: 20, color: NaukriColors.slateText),
                      onSelected: (route) => context.go(route),
                      itemBuilder: (_) => overflowItems
                          .map((d) => PopupMenuItem<String>(
                                value: d.route,
                                child: ListTile(
                                  leading: Icon(d.icon, size: 18, color: NaukriColors.primaryBlue),
                                  title: Text(d.label),
                                  dense: true,
                                ),
                              ))
                          .toList(),
                    ),
                  if (auth.isSignedIn)
                    _NotificationBellButton(unreadCount: unreadCount, onTap: () => _showNotificationsSheet(context, ref, notifications)),
                  _AccountMenuButton(auth: auth),
                ],
              ),
        body: _AdaptiveAnnouncementHost(child: child),
        bottomNavigationBar: isJobDetailRoute
            ? null
            : NavigationBar(
                selectedIndex: idx,
                backgroundColor: NaukriColors.card,
                indicatorColor: NaukriColors.primaryBlueTint,
                onDestinationSelected: (i) => context.go(bottomItems[i].route),
                destinations: bottomItems.map((d) {
                  return NavigationDestination(
                    icon: Badge(
                      isLabelVisible: d.badgeCount > 0,
                      label: Text('${d.badgeCount}'),
                      child: Icon(d.icon, size: 20),
                    ),
                    label: d.label,
                  );
                }).toList(),
              ),
      );
    }

    if (tier == ScreenTier.tablet) {
      return Scaffold(
        appBar: AppBar(
          title: NaukriBrandLogo(portalLabel: portalName, compact: true),
          actions: [
            if (showHeaderSearch)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: OutlinedButton.icon(
                  onPressed: () => context.go('/seeker/search'),
                  icon: const Icon(LucideIcons.search, size: 15),
                  label: const Text('Search Jobs'),
                ),
              ),
            const SizedBox(width: 8),
            _NotificationBellButton(unreadCount: unreadCount, onTap: () => _showNotificationsSheet(context, ref, notifications)),
            _AccountMenuButton(auth: auth),
            const SizedBox(width: 8),
          ],
        ),
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _selectedIndex,
              backgroundColor: NaukriColors.card,
              indicatorColor: NaukriColors.primaryBlueTint,
              labelType: NavigationRailLabelType.all,
              onDestinationSelected: (i) => context.go(destinations[i].route),
              destinations: destinations
                  .map((d) => NavigationRailDestination(
                        icon: Badge(
                          isLabelVisible: d.badgeCount > 0,
                          label: Text('${d.badgeCount}'),
                          child: Icon(d.icon, size: 20),
                        ),
                        label: Text(d.label, style: const TextStyle(fontSize: 11)),
                      ))
                  .toList(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: _AdaptiveAnnouncementHost(child: child)),
          ],
        ),
      );
    }

    // Desktop (>= 1024px) — Authentic Naukri Crisp White Mega-Header with Underline Nav
    return Scaffold(
      body: Column(
        children: [
          Container(
            height: 70,
            decoration: const BoxDecoration(
              color: NaukriColors.card,
              border: Border(bottom: BorderSide(color: NaukriColors.hairline)),
              boxShadow: [
                BoxShadow(color: Color(0x06121224), blurRadius: 8, offset: Offset(0, 2)),
              ],
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => context.go(destinations.first.route),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                      child: NaukriBrandLogo(portalLabel: portalName),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ...destinations.take(6).indexed.map((entry) {
                            final i = entry.$1;
                            final d = entry.$2;
                            final active = i == _selectedIndex;
                            return InkWell(
                              onTap: () => context.go(d.route),
                              borderRadius: BorderRadius.circular(8),
                              hoverColor: NaukriColors.primaryBlueTint.withValues(alpha: 0.45),
                              child: AnimatedContainer(
                                duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                                curve: NaukriMotion.curve,
                                height: 68,
                                padding: const EdgeInsets.symmetric(horizontal: 13),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: active ? NaukriColors.primaryBlue : Colors.transparent,
                                      width: active ? 2.5 : 0.01,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Badge(
                                      isLabelVisible: d.badgeCount > 0,
                                      backgroundColor: NaukriColors.coralAccent,
                                      label: Text('${d.badgeCount}'),
                                      child: Icon(
                                        d.icon,
                                        size: 17,
                                        color: active ? NaukriColors.primaryBlue : NaukriColors.slateText,
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    AnimatedDefaultTextStyle(
                                      duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                        color: active ? NaukriColors.primaryBlue : NaukriColors.slateText,
                                      ),
                                      child: Text(d.label),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          if (destinations.length > 6)
                            PopupMenuButton<String>(
                              tooltip: 'More Sections',
                              onSelected: (route) => context.go(route),
                              itemBuilder: (_) => destinations
                                  .skip(6)
                                  .map((d) => PopupMenuItem<String>(
                                        value: d.route,
                                        child: ListTile(
                                          leading: Icon(d.icon, size: 17, color: NaukriColors.primaryBlue),
                                          title: Text(d.label),
                                          dense: true,
                                        ),
                                      ))
                                  .toList(),
                              child: Container(
                                height: 64,
                                padding: const EdgeInsets.symmetric(horizontal: 11),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: _selectedIndex >= 6 ? NaukriColors.primaryBlue : Colors.transparent,
                                      width: 2.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _selectedIndex >= 6 ? destinations[_selectedIndex].label : 'More',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: _selectedIndex >= 6 ? FontWeight.w700 : FontWeight.w500,
                                        color: _selectedIndex >= 6 ? NaukriColors.primaryBlue : NaukriColors.slateText,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.keyboard_arrow_down_rounded,
                                      size: 16,
                                      color: _selectedIndex >= 6 ? NaukriColors.primaryBlue : NaukriColors.slateText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (showHeaderSearch) ...[
                    OutlinedButton.icon(
                      onPressed: () => context.go('/seeker/search'),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: NaukriColors.hairline),
                        foregroundColor: NaukriColors.slateText,
                        backgroundColor: NaukriColors.canvas,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      icon: const Icon(LucideIcons.search, size: 15, color: NaukriColors.primaryBlue),
                      label: const Text('Search jobs'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  _NotificationBellButton(unreadCount: unreadCount, onTap: () => _showNotificationsSheet(context, ref, notifications)),
                  const SizedBox(width: 6),
                  _AccountMenuButton(auth: auth),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
                child: _AdaptiveAnnouncementHost(child: child),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context, WidgetRef ref, List<NotificationItem> items) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text('Notifications & Alerts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (items.any((e) => !e.isRead))
                    TextButton(
                      onPressed: () async {
                        final uid = ref.read(authControllerProvider).profile?.id;
                        if (uid != null) {
                          await ref.read(supabaseClientProvider).from('notifications').update({'is_read': true}).eq('user_id', uid);
                        }
                      },
                      child: const Text('Mark all read'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: items.isEmpty
                    ? const NaukriEmptyState(
                        icon: LucideIcons.bell,
                        title: 'You’re All Caught Up',
                        subtitle: 'Job alerts, recruiter pings, and application updates will appear here.',
                      )
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (_, i) {
                          final n = items[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: n.isRead ? NaukriColors.canvas : NaukriColors.primaryBlueTint,
                              child: Icon(LucideIcons.bell, size: 16, color: n.isRead ? NaukriColors.mutedText : NaukriColors.primaryBlue),
                            ),
                            title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700, fontSize: 13.5)),
                            subtitle: Text('${n.body} · ${NaukriFormatters.formatRelativeTime(n.createdAt)}', style: const TextStyle(fontSize: 12)),
                            onTap: () async {
                              await ref.read(supabaseClientProvider).from('notifications').update({'is_read': true}).eq('id', n.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (n.actionRoute != null && context.mounted) {
                                context.go(n.actionRoute!);
                              }
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NotificationBellButton extends StatelessWidget {
  const _NotificationBellButton({
    required this.unreadCount,
    required this.onTap,
    this.onDark = false,
  });

  final int unreadCount;
  final VoidCallback onTap;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: onTap,
      icon: Badge(
        isLabelVisible: unreadCount > 0,
        backgroundColor: NaukriColors.coralAccent,
        label: Text('$unreadCount'),
        child: Icon(
          LucideIcons.bell,
          size: 20,
          color: onDark ? Colors.white : NaukriColors.slateText,
        ),
      ),
    );
  }
}

class _AccountMenuButton extends ConsumerWidget {
  const _AccountMenuButton({required this.auth, this.onDark = false});
  final AuthSessionState auth;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!auth.isSignedIn) {
      final w = MediaQuery.sizeOf(context).width;
      final isCompactAuth = w < 420 || MediaQuery.textScalerOf(context).scale(1) > 1.3;
      return Padding(
        padding: EdgeInsets.only(right: isCompactAuth ? 4 : 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: w < 460 ? w * 0.48 : 300),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton(
                onPressed: () => context.go('/auth'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: onDark ? Colors.white : null,
                  side: onDark ? BorderSide(color: Colors.white.withValues(alpha: 0.45)) : null,
                  padding: EdgeInsets.symmetric(horizontal: isCompactAuth ? 10 : 14, vertical: 6),
                  minimumSize: Size(isCompactAuth ? 44 : 56, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text('Login', style: TextStyle(fontSize: isCompactAuth ? 12 : 13)),
              ),
              SizedBox(width: isCompactAuth ? 4 : 8),
              FilledButton(
                onPressed: () => context.go('/auth?mode=register'),
                style: FilledButton.styleFrom(
                  backgroundColor: onDark ? Colors.white : NaukriColors.coralAccent,
                  foregroundColor: onDark ? NaukriColors.primaryBlue : Colors.white,
                  padding: EdgeInsets.symmetric(horizontal: isCompactAuth ? 10 : 14, vertical: 6),
                  minimumSize: Size(isCompactAuth ? 44 : 64, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(isCompactAuth ? 'Join' : 'Register', style: TextStyle(fontSize: isCompactAuth ? 12 : 13)),
              ),
            ],
          ),
        ),
        ),
      );
    }

    final prof = auth.profile!;
    final isAdmin = prof.isAdmin || auth.activeRole == 'admin';
    final isRecruiter = !isAdmin && (prof.isRecruiter || auth.activeRole == 'recruiter');
    final roleBadge = isAdmin ? 'ADMIN' : (isRecruiter ? 'RECRUITER' : 'JOB SEEKER');
    final initials = prof.fullName.trim().isEmpty
        ? 'U'
        : prof.fullName.trim().split(' ').take(2).map((e) => e.isEmpty ? '' : e[0].toUpperCase()).join();

    return PopupMenuButton<String>(
      tooltip: 'Account Menu',
      offset: const Offset(0, 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: NaukriColors.primaryBlueTint,
              backgroundImage: (prof.avatarUrl != null && prof.avatarUrl!.isNotEmpty) ? CachedNetworkImageProvider(prof.avatarUrl!) : null,
              child: (prof.avatarUrl != null && prof.avatarUrl!.isNotEmpty)
                  ? null
                  : Text(initials, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
            ),
            if (Breakpoints.isDesktop(context)) ...[
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(prof.fullName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: NaukriColors.navyInk)),
                  Text(roleBadge, style: const TextStyle(fontSize: 10, color: NaukriColors.primaryBlue, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: NaukriColors.mutedText),
            ],
          ],
        ),
      ),
      onSelected: (val) async {
        if (val == 'sign_out') {
          final confirmed = await showNaukriConfirmDialog(
            context,
            title: 'Sign Out?',
            message: 'You will be signed out of your current Naukri Next session.',
            confirmLabel: 'Sign Out',
            destructive: true,
            icon: LucideIcons.logOut,
          );
          if (!confirmed) return;
          await ref.read(authControllerProvider.notifier).signOut();
          if (context.mounted) context.go('/auth');
        } else if (val == 'delete_account') {
          final confirmed = await showNaukriConfirmDialog(
            context,
            title: 'Permanently Delete Account?',
            message:
                'This permanently erases your account, resumes, profile details, and personal data. This cannot be undone.',
            confirmLabel: 'Delete Account',
            destructive: true,
            icon: LucideIcons.userX,
          );
          if (!confirmed) return;
          try {
            final resp = await ref.read(supabaseClientProvider).functions.invoke('delete-my-account', body: {'confirm': true});
            if (resp.status >= 400) {
              throw Exception((resp.data is Map ? resp.data['error'] : null) ?? 'Account deletion failed');
            }
            await ref.read(authControllerProvider.notifier).signOut();
            showAppSnackBar('Your account has been permanently deleted.');
            if (context.mounted) context.go('/auth');
          } catch (e) {
            showAppSnackBar('Could not delete account: $e', isError: true);
          }
        } else if (val.startsWith('/')) {
          context.go(val);
        }
      },
      itemBuilder: (_) => [
        if (isAdmin) ...[
          const PopupMenuItem(value: '/admin', child: ListTile(leading: Icon(LucideIcons.shieldCheck, size: 18), title: Text('Admin Command Center'), dense: true)),
          const PopupMenuItem(value: '/admin/kyc-jobs', child: ListTile(leading: Icon(LucideIcons.briefcase, size: 18), title: Text('KYC & Jobs Queue'), dense: true)),
          const PopupMenuItem(value: '/admin/users', child: ListTile(leading: Icon(LucideIcons.users, size: 18), title: Text('Users RBAC'), dense: true)),
        ] else if (isRecruiter) ...[
          const PopupMenuItem(value: '/recruiter', child: ListTile(leading: Icon(LucideIcons.layoutDashboard, size: 18), title: Text('Workspace Home'), dense: true)),
          const PopupMenuItem(value: '/recruiter/post-job', child: ListTile(leading: Icon(LucideIcons.plus, size: 18), title: Text('Post New Job'), dense: true)),
          const PopupMenuItem(value: '/recruiter/ats', child: ListTile(leading: Icon(LucideIcons.columns3, size: 18), title: Text('ATS Pipeline'), dense: true)),
          const PopupMenuItem(value: '/recruiter/inbox', child: ListTile(leading: Icon(LucideIcons.messagesSquare, size: 18), title: Text('Candidate Chat & Offers'), dense: true)),
          const PopupMenuItem(value: '/recruiter/billing', child: ListTile(leading: Icon(LucideIcons.barChart3, size: 18), title: Text('Analytics & Plans'), dense: true)),
        ] else ...[
          const PopupMenuItem(value: '/seeker/profile', child: ListTile(leading: Icon(LucideIcons.user, size: 18), title: Text('My Naukri Profile'), dense: true)),
          const PopupMenuItem(value: '/seeker/applications', child: ListTile(leading: Icon(LucideIcons.fileText, size: 18), title: Text('My Applications'), dense: true)),
          const PopupMenuItem(value: '/seeker/applications?tab=1', child: ListTile(leading: Icon(LucideIcons.bookmark, size: 18), title: Text('Saved Jobs'), dense: true)),
          const PopupMenuItem(value: '/seeker/inbox', child: ListTile(leading: Icon(LucideIcons.mailCheck, size: 18), title: Text('Inbox & Following'), dense: true)),
        ],
        const PopupMenuDivider(),
        if (!isAdmin)
          const PopupMenuItem(value: 'delete_account', child: ListTile(leading: Icon(LucideIcons.userX, size: 18, color: NaukriColors.rose), title: Text('Delete Account', style: TextStyle(color: NaukriColors.rose)), dense: true)),
        const PopupMenuItem(value: 'sign_out', child: ListTile(leading: Icon(LucideIcons.logOut, size: 18, color: NaukriColors.rose), title: Text('Sign Out', style: TextStyle(color: NaukriColors.rose)), dense: true)),
      ],
    );
  }
}

class NaukriEmptyState extends StatelessWidget {
  const NaukriEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: NaukriReveal(
          offsetY: 8,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: NaukriColors.primaryBlueTint,
                child: Icon(icon, size: 30, color: NaukriColors.primaryBlue),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  subtitle,
                  style: const TextStyle(color: NaukriColors.slateText, fontSize: 14, height: 1.5),
                  textAlign: TextAlign.center,
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 18),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class NaukriAnnouncementHost extends StatelessWidget {
  const NaukriAnnouncementHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => _AdaptiveAnnouncementHost(child: child);
}

class NaukriAccountMenuButton extends StatelessWidget {
  const NaukriAccountMenuButton({super.key, required this.auth, this.onDark = false});
  final AuthSessionState auth;
  final bool onDark;

  @override
  Widget build(BuildContext context) => _AccountMenuButton(auth: auth, onDark: onDark);
}

class NaukriNotificationsBellButton extends ConsumerWidget {
  const NaukriNotificationsBellButton({super.key, this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifications = ref.watch(unreadNotificationsProvider).value ?? const <NotificationItem>[];
    final unreadCount = notifications.where((n) => !n.isRead).length;
    return _NotificationBellButton(
      unreadCount: unreadCount,
      onDark: onDark,
      onTap: () => showNaukriNotificationsSheet(context, ref, notifications),
    );
  }
}

void showNaukriNotificationsSheet(BuildContext context, WidgetRef ref, List<NotificationItem> items) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Notifications & Alerts', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const Spacer(),
                if (items.any((e) => !e.isRead))
                  TextButton(
                    onPressed: () async {
                      final uid = ref.read(authControllerProvider).profile?.id;
                      if (uid != null) {
                        await ref.read(supabaseClientProvider).from('notifications').update({'is_read': true}).eq('user_id', uid);
                      }
                    },
                    child: const Text('Mark all read'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? const NaukriEmptyState(
                      icon: LucideIcons.bell,
                      title: 'You’re All Caught Up',
                      subtitle: 'Job alerts, recruiter pings, and application updates will appear here.',
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, i) {
                        final n = items[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: n.isRead ? NaukriColors.canvas : NaukriColors.primaryBlueTint,
                            child: Icon(LucideIcons.bell, size: 16, color: n.isRead ? NaukriColors.mutedText : NaukriColors.primaryBlue),
                          ),
                          title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text('${n.body} · ${NaukriFormatters.formatRelativeTime(n.createdAt)}', style: const TextStyle(fontSize: 12)),
                          onTap: () async {
                            await ref.read(supabaseClientProvider).from('notifications').update({'is_read': true}).eq('id', n.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (n.actionRoute != null && context.mounted) {
                              context.go(n.actionRoute!);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    },
  );
}

class _AdaptiveAnnouncementHost extends ConsumerStatefulWidget {
  const _AdaptiveAnnouncementHost({required this.child});
  final Widget child;

  @override
  ConsumerState<_AdaptiveAnnouncementHost> createState() => _AdaptiveAnnouncementHostState();
}

class _AdaptiveAnnouncementHostState extends ConsumerState<_AdaptiveAnnouncementHost> {
  bool _dismissed = false;

  @override
  Widget build(BuildContext context) {
    final ann = ref.watch(platformAnnouncementProvider).value ?? const {};
    final maint = ref.watch(platformMaintenanceProvider).value ?? const {};
    final readOnlyMaint = maint['read_only_mode'] == true;
    final enabled = ann['enabled'] == true;
    final title = ann['title']?.toString().trim() ?? '';
    final message = ann['message']?.toString().trim() ?? '';
    final showBanner = readOnlyMaint || (!_dismissed && enabled && (title.isNotEmpty || message.isNotEmpty));

    if (!showBanner) return widget.child;

    final bannerText = readOnlyMaint
        ? 'Maintenance Read-Only Mode Active · Profile & job updates are temporarily paused while upgrades complete.'
        : [if (title.isNotEmpty) title, if (message.isNotEmpty) message].join(' · ');

    return Column(
      children: [
        NaukriReveal(
          offsetY: -8,
          duration: NaukriMotion.fast,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: readOnlyMaint ? NaukriColors.roseTint : NaukriColors.primaryBlueTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (readOnlyMaint ? NaukriColors.rose : NaukriColors.primaryBlue).withValues(alpha: 0.28),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  readOnlyMaint ? LucideIcons.shieldAlert : LucideIcons.megaphone,
                  size: 17,
                  color: readOnlyMaint ? NaukriColors.rose : NaukriColors.primaryBlue,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    bannerText,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NaukriColors.navyInk),
                  ),
                ),
                if (!readOnlyMaint)
                  IconButton(
                    tooltip: 'Dismiss notice',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _dismissed = true),
                    icon: const Icon(LucideIcons.x, size: 16, color: NaukriColors.slateText),
                  ),
              ],
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}

/// Pure-white crisp confirmation dialog for irreversible, destructive, or status-changing user actions.
Future<bool> showNaukriConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  IconData? icon,
}) async {
  final res = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: NaukriColors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: NaukriColors.hairline),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: destructive ? NaukriColors.roseTint : NaukriColors.primaryBlueTint,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon ?? (destructive ? LucideIcons.alertTriangle : LucideIcons.helpCircle),
              size: 18,
              color: destructive ? NaukriColors.rose : NaukriColors.primaryBlue,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: const TextStyle(fontSize: 13.5, color: NaukriColors.slateText, height: 1.45),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: destructive ? FilledButton.styleFrom(backgroundColor: NaukriColors.rose) : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return res == true;
}
