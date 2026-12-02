import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

/// Branded surface container.
///
/// Use as the building block for competition cards, match cards, settings
/// rows, etc. Tappable when [onTap] is provided (ripple respects radius).
class ArenaCard extends StatelessWidget {
  const ArenaCard({
    required this.child,
    this.padding = const EdgeInsets.all(ArenaSpacing.md),
    this.color,
    this.borderColor,
    this.onTap,
    this.elevated = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  /// When `true`, uses [ArenaColors.surfaceLight] (slightly higher) instead
  /// of [ArenaColors.surface]. Useful for nested cards or modals.
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(ArenaUltra.cardRadius);
    final bg = color ?? (elevated ? ArenaColors.surfaceLight : null);
    final accent = borderColor;

    return ArenaReveal(
      child: ArenaPress(
        enabled: onTap != null,
        scale: 0.975,
        child: DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        gradient: bg == null ? ArenaUltra.glass : null,
        borderRadius: radius,
        boxShadow: ArenaUltra.relief,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: accent == null
              ? ArenaUltra.glassEdge
              : ArenaUltra.edge(accent),
          radius: ArenaUltra.cardRadius,
        ),
        // Le Material donne sa surface d'encre aux ListTile et InkWell enfants.
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? Padding(padding: padding, child: child)
              : InkWell(
                  onTap: onTap,
                  child: Padding(padding: padding, child: child),
                ),
        ),
      ),
    ),
      ),
    );
  }
}
