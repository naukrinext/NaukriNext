import 'package:flutter/material.dart';
import '../../app/theme/naukri_colors.dart';

/// Shared subtle motion tokens & micro-interaction primitives for Naukri Next.
/// All transitions settle finitely within <= 360ms and honor disableAnimationsOf(context).
class NaukriMotion {
  const NaukriMotion._();

  static const Duration quick = Duration(milliseconds: 110);
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration smooth = Duration(milliseconds: 280);
  static const Duration counter = Duration(milliseconds: 360);

  static const Curve curve = Curves.easeOutCubic;
  static const Curve popCurve = Curves.easeOutBack;

  static Duration durationOf(BuildContext context, Duration base) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : base;
  }
}

/// Crisp, restrained page route transition (subtle fade + gentle upward glide)
/// used across desktop, web, Android, and Linux portals.
class NaukriSoftPageTransitionsBuilder extends PageTransitionsBuilder {
  const NaukriSoftPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(parent: animation, curve: NaukriMotion.curve, reverseCurve: Curves.easeIn);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Finite one-shot fade + micro slide entrance for cards, sections, and dialogs.
/// Safely settles within 280ms so widget tests & Screen Readers remain deterministic.
class NaukriReveal extends StatelessWidget {
  const NaukriReveal({
    super.key,
    required this.child,
    this.offsetY = 10,
    this.duration = NaukriMotion.smooth,
  });

  final Widget child;
  final double offsetY;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final d = NaukriMotion.durationOf(context, duration);
    if (d == Duration.zero) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: d,
      curve: NaukriMotion.curve,
      builder: (_, t, w) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, offsetY * (1 - t)),
          child: w,
        ),
      ),
      child: child,
    );
  }
}

/// Tactile pure-white clickable card surface with crisp border hover illumination,
/// elevated soft shadow, click pointer cursor, and subtle press-down scale feedback.
class NaukriHoverSurface extends StatefulWidget {
  const NaukriHoverSurface({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 16,
    this.isSelected = false,
    this.backgroundColor = NaukriColors.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool isSelected;
  final Color backgroundColor;

  @override
  State<NaukriHoverSurface> createState() => _NaukriHoverSurfaceState();
}

class _NaukriHoverSurfaceState extends State<NaukriHoverSurface> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final fast = NaukriMotion.durationOf(context, NaukriMotion.fast);
    final quick = NaukriMotion.durationOf(context, NaukriMotion.quick);
    final activeBorder = widget.isSelected || _hovered;

    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: widget.onTap != null ? () => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: _pressed ? 0.986 : 1.0,
          duration: quick,
          curve: NaukriMotion.curve,
          child: AnimatedContainer(
            duration: fast,
            curve: NaukriMotion.curve,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: widget.isSelected ? const Color(0xFFF6F9FF) : widget.backgroundColor,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: activeBorder
                    ? NaukriColors.primaryBlue.withValues(alpha: widget.isSelected ? 0.75 : 0.45)
                    : NaukriColors.hairline,
                width: widget.isSelected ? 1.5 : 1,
              ),
              boxShadow: _hovered
                  ? const [BoxShadow(color: Color(0x0E121224), blurRadius: 18, offset: Offset(0, 6))]
                  : const [BoxShadow(color: Color(0x04121224), blurRadius: 8, offset: Offset(0, 2))],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Tactile press-scale wrapper for compact pills, chips, and icon actions.
class NaukriPressableScale extends StatefulWidget {
  const NaukriPressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  @override
  State<NaukriPressableScale> createState() => _NaukriPressableScaleState();
}

class _NaukriPressableScaleState extends State<NaukriPressableScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final quick = NaukriMotion.durationOf(context, NaukriMotion.quick);
    return MouseRegion(
      cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: widget.onTap != null ? () => setState(() => _pressed = false) : null,
        child: AnimatedScale(
          scale: _pressed ? widget.pressedScale : 1.0,
          duration: quick,
          curve: NaukriMotion.curve,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Smoothly animates integer metric values whenever KPIs change (e.g. tax calculator, stats).
class NaukriAnimatedCounter extends StatelessWidget {
  const NaukriAnimatedCounter({
    super.key,
    required this.value,
    required this.builder,
    this.duration = NaukriMotion.counter,
  });

  final int value;
  final Widget Function(BuildContext context, int animatedValue) builder;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final d = NaukriMotion.durationOf(context, duration);
    if (d == Duration.zero) return builder(context, value);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value.toDouble()),
      duration: d,
      curve: NaukriMotion.curve,
      builder: (ctx, val, _) => builder(ctx, val.round()),
    );
  }
}

/// Smooth horizontal progress bar with rounded pill cap and finite easeOutCubic transition.
class NaukriAnimatedProgressBar extends StatelessWidget {
  const NaukriAnimatedProgressBar({
    super.key,
    required this.progress,
    this.color = NaukriColors.primaryBlue,
    this.trackColor = NaukriColors.hairline,
    this.height = 7,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final target = progress.clamp(0.0, 1.0);
    final d = NaukriMotion.durationOf(context, NaukriMotion.smooth);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: target),
          duration: d,
          curve: NaukriMotion.curve,
          builder: (_, val, _) => Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: trackColor),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: val,
                child: AnimatedContainer(
                  duration: NaukriMotion.durationOf(context, NaukriMotion.fast),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Finite pop-in badge when notification or queue counts update.
class NaukriCountBadge extends StatelessWidget {
  const NaukriCountBadge({
    super.key,
    required this.count,
    this.backgroundColor = NaukriColors.coralAccent,
    this.foregroundColor = Colors.white,
  });

  final int count;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final d = NaukriMotion.durationOf(context, NaukriMotion.fast);
    return AnimatedSwitcher(
      duration: d,
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: FadeTransition(opacity: anim, child: child)),
      child: count <= 0
          ? const SizedBox.shrink(key: ValueKey('empty'))
          : Container(
              key: ValueKey(count),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$count',
                style: TextStyle(color: foregroundColor, fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
    );
  }
}
