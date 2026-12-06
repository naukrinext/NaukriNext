import 'package:flutter/material.dart';
import '../../app/theme/naukri_colors.dart';

class NaukriSkeletonBox extends StatefulWidget {
  const NaukriSkeletonBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius = 8,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<NaukriSkeletonBox> createState() => _NaukriSkeletonBoxState();
}

class _NaukriSkeletonBoxState extends State<NaukriSkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 950))..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(_anim),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: const Color(0xFFE6EBF3),
          borderRadius: BorderRadius.circular(widget.borderRadius),
        ),
      ),
    );
  }
}

class NaukriJobListSkeleton extends StatelessWidget {
  const NaukriJobListSkeleton({super.key, this.count = 4, this.padding = EdgeInsets.zero});
  final int count;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (_, _) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  NaukriSkeletonBox(width: 40, height: 40, borderRadius: 10),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NaukriSkeletonBox(width: 210, height: 15),
                        SizedBox(height: 6),
                        NaukriSkeletonBox(width: 140, height: 12),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  NaukriSkeletonBox(width: 78, height: 12),
                  NaukriSkeletonBox(width: 88, height: 12),
                  NaukriSkeletonBox(width: 96, height: 12),
                ],
              ),
              SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NaukriSkeletonBox(width: 68, height: 24, borderRadius: 20),
                  NaukriSkeletonBox(width: 64, height: 24, borderRadius: 20),
                  NaukriSkeletonBox(width: 76, height: 24, borderRadius: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NaukriListSkeleton extends StatelessWidget {
  const NaukriListSkeleton({super.key, this.count = 4, this.padding = const EdgeInsets.all(16)});
  final int count;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: padding,
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, _) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NaukriSkeletonBox(width: 220, height: 16),
              SizedBox(height: 8),
              NaukriSkeletonBox(height: 12),
              SizedBox(height: 6),
              NaukriSkeletonBox(width: 180, height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class NaukriGridSkeleton extends StatelessWidget {
  const NaukriGridSkeleton({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: List.generate(
        count,
        (_) => const SizedBox(
          width: 210,
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NaukriSkeletonBox(width: 110, height: 12),
                  SizedBox(height: 12),
                  NaukriSkeletonBox(width: 64, height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NaukriProfileSkeleton extends StatelessWidget {
  const NaukriProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NaukriSkeletonBox(width: 82, height: 82, borderRadius: 41),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const NaukriSkeletonBox(width: 210, height: 20),
                      const SizedBox(height: 8),
                      const NaukriSkeletonBox(width: 260, height: 14),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: NaukriColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Expanded(child: NaukriSkeletonBox(height: 12)),
                            SizedBox(width: 12),
                            Expanded(child: NaukriSkeletonBox(height: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NaukriSkeletonBox(width: 160, height: 16),
                SizedBox(height: 12),
                NaukriSkeletonBox(height: 44, borderRadius: 10),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NaukriSkeletonBox(width: 140, height: 16),
                SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NaukriSkeletonBox(width: 78, height: 28, borderRadius: 20),
                    NaukriSkeletonBox(width: 90, height: 28, borderRadius: 20),
                    NaukriSkeletonBox(width: 72, height: 28, borderRadius: 20),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
