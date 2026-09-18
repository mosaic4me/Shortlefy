import 'package:flutter/material.dart';
import 'colors.dart';

// Skeleton placeholders (loading details): grey content-shaped boxes that fill
// the layout while the network resolves — honest loading state, never mocked
// listings. Palette: mist boxes on canvas, pulse kept subtle.
class SkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;
  const SkeletonBox({super.key, this.width, required this.height, this.radius = 12});

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() { _ctl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(CurvedAnimation(parent: _ctl, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(color: ShortlefyColors.mist, borderRadius: BorderRadius.circular(widget.radius)),
      ),
    );
  }
}

/// Discover-shaped skeleton: hero card + rail cards + list card.
class DiscoverSkeleton extends StatelessWidget {
  const DiscoverSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(
        height: 300,
        decoration: BoxDecoration(color: ShortlefyColors.mist, borderRadius: BorderRadius.circular(26)),
        padding: const EdgeInsets.all(14),
        child: const Column(children: [
          Row(children: [SkeletonBox(width: 110, height: 34, radius: 18), Spacer(), SkeletonBox(width: 44, height: 44, radius: 22)]),
          Spacer(),
          SkeletonBox(height: 64, radius: 20),
        ]),
      ),
      const SizedBox(height: 18),
      Row(children: const [
        SkeletonBox(width: 140, height: 20, radius: 6),
        Spacer(),
        SkeletonBox(width: 60, height: 16, radius: 6),
      ]),
      const SizedBox(height: 10),
      SizedBox(height: 150, child: ListView(scrollDirection: Axis.horizontal, children: const [
        SkeletonBox(width: 250, height: 150, radius: 22),
        SizedBox(width: 12),
        SkeletonBox(width: 250, height: 150, radius: 22),
      ])),
    ]);
  }
}
