import 'dart:math' as math;

import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:flutter/material.dart';

/// Branded top bar (height 56, transparent void background, optional 1px
/// bottom border). Maps to `.app-bar` in `arena_v2.html`.
///
/// Title renders in Bebas Neue (`ArenaText.appBarTitle`). Leading defaults to
/// a circular back chevron when `Navigator.canPop` and [showBack] is true.
class ArenaAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ArenaAppBar({
    required this.title,
    this.showBack = true,
    this.onBack,
    this.actions = const [],
    this.bordered = false,
    super.key,
  });

  final String title;
  final bool showBack;

  /// Optional override for the back-button tap. When `null` (default) the
  /// bar calls `Navigator.maybePop(context)` — fine for normal stack
  /// navigation. Provide a custom callback for multi-step flows where
  /// "back" should walk an internal index instead of popping the route.
  final VoidCallback? onBack;
  final List<Widget> actions;
  final bool bordered;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.canPop(context);
    final topInset = MediaQuery.of(context).padding.top;
    return Container(
      height: 64 + topInset,
      padding: EdgeInsets.only(
        top: topInset,
        left: ArenaSpacing.lg,
        right: ArenaSpacing.lg,
      ),
      decoration: BoxDecoration(
        color: ArenaStage.covers(context) ? null : ArenaColors.void_,
        border: bordered
            ? const Border(bottom: BorderSide(color: ArenaColors.border))
            : null,
      ),
      child: Row(
        children: [
          if (showBack && (canPop || onBack != null)) ...[
            _CircleIconButton(
              icon: Icons.arrow_back,
              onTap: onBack ?? () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: ArenaChromeText(
                    title.toUpperCase(),
                    style: ArenaText.appBarTitle,
                    fit: true,
                  ),
                ),
                if (title.isNotEmpty)
                  _AccentBar(color: Theme.of(context).colorScheme.primary),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// Soulignement sous le titre (traits de vitesse du logo).
class _AccentBar extends StatelessWidget {
  const _AccentBar({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (w, a) in const [(26.0, 1.0), (8.0, 0.6), (3.0, 0.35)])
            ArenaLoop(
              builder: (_, t, child) => Transform.translate(
                offset: Offset(
                  w > 20 ? 0 : 5 * math.max<double>(0, math.sin(t * 2.4 - 1 / w)),
                  0,
                ),
                child: child,
              ),
              child: Container(
              width: w,
              height: 3,
              margin: const EdgeInsets.only(right: 3),
              decoration: BoxDecoration(
                color: color.withValues(alpha: a),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ),
        ],
      );
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: SizedBox.square(
        dimension: 42,
        child: CustomPaint(
          foregroundPainter: const ArenaEdgePainter(
            gradient: ArenaUltra.glassEdge,
            radius: 14,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: ArenaUltra.glass,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 18, color: ArenaColors.bone),
          ),
        ),
      ),
    );
  }
}
