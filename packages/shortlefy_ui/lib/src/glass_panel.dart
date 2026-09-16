import 'dart:ui';
import 'package:flutter/material.dart';
import 'colors.dart';

/// GlassPanel — the ONLY frosted surface in the system (§9.4). Temporary overlaid
/// surfaces only (filter sheets, price-breakdown drawer, map callouts). Never for
/// primary navigation or persistent chrome.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  const GlassPanel({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.radius = 20});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: ShortlefyColors.ivory.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 1),
          ),
          child: child,
        ),
      ),
    );
  }
}
