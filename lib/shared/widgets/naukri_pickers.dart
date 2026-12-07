import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../app/theme/breakpoints.dart';
import '../../app/theme/naukri_colors.dart';
import '../../core/ui/app_messenger.dart';
import 'naukri_motion.dart';

class NaukriSelectOption<T> {
  const NaukriSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
}

/// Crisp, crash-proof Naukri Selector Field (never throws Dropdown AssertionError on unknown DB values,
/// adapts cleanly between searchable popover/dialog on desktop/tablet and smooth bottom sheet on mobile).
class NaukriSelectField<T> extends StatefulWidget {
  const NaukriSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'Select an option',
    this.prefixIcon,
    this.searchable = false,
    this.allowClear = false,
    this.allowCustom = false,
    this.customBuilder,
    this.fallbackLabel,
    this.enabled = true,
    this.showFloatingLabel = true,
  });

  final String label;
  final T? value;
  final List<NaukriSelectOption<T>> options;
  final ValueChanged<T?> onChanged;
  final String hint;
  final IconData? prefixIcon;
  final bool searchable;
  final bool allowClear;
  final bool allowCustom;
  final T Function(String raw)? customBuilder;
  final String? fallbackLabel;
  final bool enabled;
  final bool showFloatingLabel;

  @override
  State<NaukriSelectField<T>> createState() => _NaukriSelectFieldState<T>();
}

class _NaukriSelectFieldState<T> extends State<NaukriSelectField<T>> {
  bool _hovered = false;
  bool _isOpen = false;

  String? _displayLabel() {
    if (widget.value == null) return null;
    for (final o in widget.options) {
      if (o.value == widget.value) return o.label;
    }
    return widget.fallbackLabel ?? widget.value.toString();
  }

  Future<void> _openPicker() async {
    if (!widget.enabled) return;
    final showSearch = widget.searchable || widget.options.length > 7 || widget.allowCustom;
    final mobile = Breakpoints.isMobile(context);

    Widget buildPickerBody(BuildContext ctx, ScrollController? scrollCtrl) {
      String query = '';
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          final q = query.trim().toLowerCase();
          final filtered = q.isEmpty
              ? widget.options
              : widget.options
                  .where((o) => o.label.toLowerCase().contains(q) || (o.subtitle?.toLowerCase().contains(q) ?? false))
                  .toList();
          final canUseCustom = widget.allowCustom &&
              widget.customBuilder != null &&
              query.trim().isNotEmpty &&
              !filtered.any((o) => o.label.toLowerCase() == q);

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                child: Row(
                  children: [
                    if (widget.prefixIcon != null) ...[
                      Icon(widget.prefixIcon, size: 18, color: NaukriColors.primaryBlue),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        widget.label,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.navyInk),
                      ),
                    ),
                    if (widget.allowClear && widget.value != null)
                      TextButton(
                        onPressed: () {
                          widget.onChanged(null);
                          Navigator.pop(ctx);
                        },
                        child: const Text('Clear'),
                      ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18, color: NaukriColors.mutedText),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              if (showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TextField(
                    autofocus: !mobile,
                    onChanged: (v) => setLocal(() => query = v),
                    decoration: InputDecoration(
                      hintText: widget.allowCustom ? 'Search or type custom...' : 'Search ${widget.label.toLowerCase()}...',
                      prefixIcon: const Icon(LucideIcons.search, size: 16),
                      isDense: true,
                    ),
                  ),
                ),
              const Divider(height: 1),
              Flexible(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: mobile ? 360 : 380),
                  child: ListView(
                    controller: scrollCtrl,
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                    children: [
                      if (canUseCustom)
                        ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          leading: const Icon(LucideIcons.plus, size: 17, color: NaukriColors.primaryBlue),
                          title: Text('Use "${query.trim()}"', style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                          onTap: () {
                            widget.onChanged(widget.customBuilder!(query.trim()));
                            Navigator.pop(ctx);
                          },
                        ),
                      if (filtered.isEmpty && !canUseCustom)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(
                            child: Text('No matching options', style: TextStyle(color: NaukriColors.mutedText)),
                          ),
                        )
                      else
                        ...filtered.map((o) {
                          final selected = o.value == widget.value;
                          return ListTile(
                            selected: selected,
                            selectedTileColor: NaukriColors.primaryBlueTint,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            leading: o.icon != null
                                ? Icon(o.icon, size: 17, color: selected ? NaukriColors.primaryBlue : NaukriColors.slateText)
                                : null,
                            title: Text(
                              o.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: selected ? NaukriColors.primaryBlue : NaukriColors.navyInk,
                              ),
                            ),
                            subtitle: o.subtitle != null
                                ? Text(o.subtitle!, style: const TextStyle(fontSize: 11.5, color: NaukriColors.mutedText))
                                : null,
                            trailing: selected ? const Icon(LucideIcons.check, size: 17, color: NaukriColors.primaryBlue) : null,
                            onTap: () {
                              widget.onChanged(o.value);
                              Navigator.pop(ctx);
                            },
                          );
                        }),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    if (mounted) setState(() => _isOpen = true);
    try {
      if (mobile) {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (ctx) => Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom + 8),
            child: SafeArea(child: buildPickerBody(ctx, null)),
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: buildPickerBody(ctx, null),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = _displayLabel();
    final hasValue = text != null && text.isNotEmpty;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: InkWell(
        onTap: widget.enabled ? _openPicker : null,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: widget.showFloatingLabel ? widget.label : null,
            floatingLabelBehavior: widget.showFloatingLabel ? FloatingLabelBehavior.auto : FloatingLabelBehavior.never,
            filled: true,
            fillColor: widget.showFloatingLabel ? NaukriColors.card : const Color(0xFFF9FAFD),
            hoverColor: Colors.transparent,
            focusColor: Colors.transparent,
            enabled: widget.enabled,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            prefixIcon: widget.prefixIcon != null ? Icon(widget.prefixIcon, size: 17, color: NaukriColors.slateText) : null,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: _hovered && widget.enabled ? NaukriColors.primaryBlue.withValues(alpha: 0.65) : NaukriColors.hairline,
              ),
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.allowClear && hasValue && widget.enabled)
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 15, color: NaukriColors.mutedText),
                    tooltip: 'Clear',
                    onPressed: () => widget.onChanged(null),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: AnimatedRotation(
                    turns: _isOpen ? 0.5 : 0.0,
                    duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                    curve: NaukriMotion.curve,
                    child: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: NaukriColors.slateText),
                  ),
                ),
              ],
            ),
          ),
          child: Text(
            hasValue ? text : widget.hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: hasValue ? NaukriColors.navyInk : NaukriColors.mutedText,
              fontWeight: hasValue ? FontWeight.w500 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact inline dropdown trigger backed by a crisp white Naukri PopupMenu (great for toolbars & pill filters).
class NaukriCompactDropdown<T> extends StatelessWidget {
  const NaukriCompactDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'Select',
    this.leadingIcon,
  });

  final T? value;
  final List<NaukriSelectOption<T>> options;
  final ValueChanged<T> onChanged;
  final String hint;
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final activeOpt = options.where((o) => o.value == value).firstOrNull;
    return PopupMenuButton<T>(
      initialValue: activeOpt?.value,
      onSelected: onChanged,
      tooltip: hint,
      itemBuilder: (_) => options.map((o) {
        final selected = o.value == value;
        return PopupMenuItem<T>(
          value: o.value,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  o.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? NaukriColors.primaryBlue : NaukriColors.navyInk,
                  ),
                ),
              ),
              if (selected) const Icon(LucideIcons.check, size: 15, color: NaukriColors.primaryBlue),
            ],
          ),
        );
      }).toList(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingIcon != null) ...[
              Icon(leadingIcon, size: 15, color: NaukriColors.mutedText),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                activeOpt?.label ?? hint,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: activeOpt != null ? FontWeight.w600 : FontWeight.w400,
                  color: activeOpt != null ? NaukriColors.navyInk : NaukriColors.mutedText,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: NaukriColors.mutedText),
          ],
        ),
      ),
    );
  }
}

/// Multi-select searchable picker for Skills, Cities, Education, Languages, Perks & Hiring Domains.
class NaukriMultiSelectField extends StatelessWidget {
  const NaukriMultiSelectField({
    super.key,
    required this.label,
    required this.selectedValues,
    required this.options,
    required this.onChanged,
    this.hint = 'Tap to select',
    this.prefixIcon,
    this.allowCustom = true,
    this.maxSelections,
  });

  final String label;
  final List<String> selectedValues;
  final List<String> options;
  final ValueChanged<List<String>> onChanged;
  final String hint;
  final IconData? prefixIcon;
  final bool allowCustom;
  final int? maxSelections;

  Future<void> _openMultiPicker(BuildContext context) async {
    final mobile = Breakpoints.isMobile(context);
    final chosen = List<String>.from(selectedValues);
    String query = '';

    Widget buildBody(BuildContext ctx) => StatefulBuilder(
          builder: (ctx, setLocal) {
            final q = query.trim().toLowerCase();
            final combined = <String>{...options, ...chosen}.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
            final filtered = q.isEmpty ? combined : combined.where((e) => e.toLowerCase().contains(q)).toList();
            final canAddCustom = allowCustom &&
                query.trim().isNotEmpty &&
                !combined.any((e) => e.toLowerCase() == q);

            void toggle(String val) {
              setLocal(() {
                final existingIdx = chosen.indexWhere((e) => e.toLowerCase() == val.toLowerCase());
                if (existingIdx >= 0) {
                  chosen.removeAt(existingIdx);
                } else {
                  if (maxSelections != null && chosen.length >= maxSelections!) {
                    showAppSnackBar('Maximum $maxSelections items allowed', fallbackContext: ctx);
                    return;
                  }
                  chosen.add(val);
                }
              });
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          maxSelections != null ? '$label (${chosen.length}/$maxSelections)' : '$label (${chosen.length})',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (chosen.isNotEmpty)
                        TextButton(
                          onPressed: () => setLocal(chosen.clear),
                          child: const Text('Clear all'),
                        ),
                      IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TextField(
                    autofocus: !mobile,
                    onChanged: (v) => setLocal(() => query = v),
                    decoration: InputDecoration(
                      hintText: allowCustom ? 'Filter options or type to add new...' : 'Search options...',
                      prefixIcon: const Icon(LucideIcons.search, size: 16),
                      isDense: true,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: mobile ? 340 : 360),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                      children: [
                        if (canAddCustom)
                          ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            leading: const Icon(LucideIcons.plusCircle, size: 18, color: NaukriColors.primaryBlue),
                            title: Text('Add "${query.trim()}"', style: const TextStyle(fontWeight: FontWeight.w700, color: NaukriColors.primaryBlue)),
                            onTap: () {
                              toggle(query.trim());
                              setLocal(() => query = '');
                            },
                          ),
                        ...filtered.map((item) {
                          final checked = chosen.any((e) => e.toLowerCase() == item.toLowerCase());
                          return CheckboxListTile(
                            value: checked,
                            dense: true,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            title: Text(item, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                            controlAffinity: ListTileControlAffinity.leading,
                            onChanged: (_) => toggle(item),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          onChanged(chosen);
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(LucideIcons.check, size: 15),
                        label: Text('Apply (${chosen.length})'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );

    if (mobile) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SafeArea(child: buildBody(ctx)),
        ),
      );
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: buildBody(ctx),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _openMultiPicker(context),
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 17, color: NaukriColors.slateText) : null,
          suffixIcon: const Icon(LucideIcons.listPlus, size: 18, color: NaukriColors.primaryBlue),
        ),
        child: selectedValues.isEmpty
            ? Text(hint, style: const TextStyle(fontSize: 13.5, color: NaukriColors.mutedText))
            : Wrap(
                spacing: 6,
                runSpacing: 6,
                children: selectedValues.map((v) {
                  return InputChip(
                    label: Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    backgroundColor: NaukriColors.primaryBlueTint,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                    onDeleted: () {
                      final next = List<String>.from(selectedValues)..removeWhere((e) => e == v);
                      onChanged(next);
                    },
                  );
                }).toList(),
              ),
      ),
    );
  }
}

/// Interactive Calendar Date Picker Field formatted cleanly as dd MMM yyyy.
class NaukriDatePickerField extends StatelessWidget {
  const NaukriDatePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
    this.lastDate,
    this.hint = 'Pick a date',
    this.allowClear = true,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String hint;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    final first = firstDate ?? DateTime(1955, 1, 1);
    final last = lastDate ?? DateTime(2040, 12, 31);
    final safeInitial = (value ?? DateTime.now()).isBefore(first)
        ? first
        : ((value ?? DateTime.now()).isAfter(last) ? last : (value ?? DateTime.now()));

    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: safeInitial,
          firstDate: first,
          lastDate: last,
        );
        if (picked != null) onChanged(picked);
      },
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(LucideIcons.calendar, size: 17, color: NaukriColors.primaryBlue),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (allowClear && value != null)
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 15, color: NaukriColors.mutedText),
                  onPressed: () => onChanged(null),
                ),
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: NaukriColors.slateText),
              ),
            ],
          ),
        ),
        child: Text(
          value != null ? DateFormat('dd MMM yyyy').format(value!) : hint,
          style: TextStyle(
            fontSize: 13.5,
            color: value != null ? NaukriColors.navyInk : NaukriColors.mutedText,
            fontWeight: value != null ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Interactive Naukri Month + Year Selector for Work History, Projects & Certifications.
class NaukriMonthYearField extends StatelessWidget {
  const NaukriMonthYearField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.minYear = 1975,
    this.maxYear = 2035,
    this.hint = 'Select Month & Year',
    this.allowClear = true,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final int minYear;
  final int maxYear;
  final String hint;
  final bool allowClear;

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  Future<void> _pickMonthYear(BuildContext context) async {
    int yr = (value?.year ?? DateTime.now().year).clamp(minYear, maxYear);
    int mo = value?.month ?? DateTime.now().month;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text(label)),
              IconButton(
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
                onPressed: yr > minYear ? () => setS(() => yr--) : null,
              ),
              Text('$yr', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: NaukriColors.primaryBlue)),
              IconButton(
                icon: const Icon(LucideIcons.chevronRight, size: 18),
                onPressed: yr < maxYear ? () => setS(() => yr++) : null,
              ),
            ],
          ),
          content: SizedBox(
            width: 310,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(12, (idx) {
                    final mNum = idx + 1;
                    final sel = mNum == mo;
                    return InkWell(
                      onTap: () {
                        onChanged(DateTime(yr, mNum, 1));
                        Navigator.pop(ctx);
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 68,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: sel ? NaukriColors.primaryBlue : NaukriColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: sel ? NaukriColors.primaryBlue : NaukriColors.hairline),
                        ),
                        child: Text(
                          _months[idx],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: sel ? Colors.white : NaukriColors.navyInk,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          actions: [
            if (allowClear)
              TextButton(
                onPressed: () {
                  onChanged(null);
                  Navigator.pop(ctx);
                },
                child: const Text('Clear'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _pickMonthYear(context),
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(LucideIcons.calendarDays, size: 17, color: NaukriColors.primaryBlue),
          suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: NaukriColors.slateText),
        ),
        child: Text(
          value != null ? DateFormat('MMM yyyy').format(value!) : hint,
          style: TextStyle(
            fontSize: 13.5,
            color: value != null ? NaukriColors.navyInk : NaukriColors.mutedText,
            fontWeight: value != null ? FontWeight.w500 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Standardized crisp Naukri modal frame handling responsive width, loading,
/// safe focus teardown, and lifecycle-coupled controller disposal.
class NaukriFormDialog extends StatefulWidget {
  const NaukriFormDialog({
    super.key,
    required this.title,
    required this.child,
    required this.primaryLabel,
    required this.onSave,
    this.subtitle,
    this.saving = false,
    this.maxWidth = 540,
    this.managedDisposables = const [],
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final String primaryLabel;
  final VoidCallback? onSave;
  final bool saving;
  final double maxWidth;
  final List<ChangeNotifier> managedDisposables;

  @override
  State<NaukriFormDialog> createState() => _NaukriFormDialogState();
}

class _NaukriFormDialogState extends State<NaukriFormDialog> {
  @override
  void dispose() {
    for (final d in widget.managedDisposables) {
      d.dispose();
    }
    super.dispose();
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth, maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: NaukriColors.navyInk)),
                        if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(widget.subtitle!, style: const TextStyle(fontSize: 12, color: NaukriColors.mutedText)),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18, color: NaukriColors.mutedText),
                    onPressed: widget.saving ? null : _close,
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: widget.child,
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: widget.saving ? null : _close,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: widget.saving ? null : widget.onSave,
                    child: widget.saving
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(widget.primaryLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Defers disposal of dialog-scoped controllers until after the modal route
/// finishes its exit transition so closing animations never touch disposed
/// `TextEditingController`s or `FocusNode`s.
void disposeAfterDialogTransition(Iterable<ChangeNotifier> disposables) {
  final items = disposables.toList(growable: false);
  if (items.isEmpty) return;
  Future<void>.delayed(const Duration(milliseconds: 350), () {
    for (final item in items) {
      item.dispose();
    }
  });
}
