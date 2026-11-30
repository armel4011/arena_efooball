import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

/// Frosted-glass card with an optional colored halo.
///
/// Renders a [BackdropFilter] over a translucent surface tint plus a
/// hairline border. Needs colored content behind it (e.g. a gradient
/// backdrop) — over a flat dark scaffold the blur has nothing to refract.
class ArenaGlassCard extends StatelessWidget {
  const ArenaGlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(ArenaSpacing.md),
    this.glowColor,
    this.onTap,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? glowColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final glow = glowColor;

    return ArenaSurface(
      padding: padding,
      accent: glow,
      glow: glow != null,
      onTap: onTap,
      child: child,
    );
  }
}
