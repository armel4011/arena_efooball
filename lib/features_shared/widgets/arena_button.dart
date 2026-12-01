import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

enum ArenaButtonVariant { primary, secondary, danger, ghost, success }

enum ArenaButtonSize { regular, large }

/// ARENA's primary call-to-action.
///
/// Variants map to brand intents (see [ArenaButtonVariant]):
/// - primary   → main CTA (bleu user / rouge admin via theme)
/// - secondary → outlined neutral
/// - danger    → destructive action (delete account, ban, etc.)
/// - ghost     → tertiary, no background
/// - success   → confirmation positive (paiement validé, KYC OK)
class ArenaButton extends StatelessWidget {
  const ArenaButton({
    required this.label,
    required this.onPressed,
    this.variant = ArenaButtonVariant.primary,
    this.size = ArenaButtonSize.regular,
    this.icon,
    this.isLoading = false,
    this.fullWidth = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final ArenaButtonVariant variant;
  final ArenaButtonSize size;
  final IconData? icon;
  final bool isLoading;
  final bool fullWidth;

  bool get _disabled => isLoading || onPressed == null;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = _backgroundColor(scheme);
    final fg = _foregroundColor(scheme);

    final padding = EdgeInsets.symmetric(
      horizontal: size == ArenaButtonSize.large
          ? ArenaSpacing.xl
          : ArenaSpacing.lg,
      vertical:
          size == ArenaButtonSize.large ? ArenaSpacing.md : ArenaSpacing.sm + 4,
    );

    final child = isLoading
        ? SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation(fg),
            ),
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: ArenaSpacing.sm),
              ],
              Text(
                label,
                style: (size == ArenaButtonSize.large
                        ? ArenaText.ctaLarge
                        : ArenaText.cta)
                    .copyWith(color: fg),
              ),
            ],
            ),
          );

    final radius = BorderRadius.circular(ArenaUltra.buttonRadius);
    final solid = _solidColor(scheme);
    final edge = _edge(scheme);
    final wrapped = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: solid == null ? bg : null,
        gradient: solid != null
            ? ArenaUltra.button(solid)
            : variant == ArenaButtonVariant.secondary
                ? ArenaUltra.glass
                : null,
        boxShadow: solid == null ? null : ArenaUltra.glow(solid),
      ),
      child: CustomPaint(
        foregroundPainter: edge == null
            ? null
            : ArenaEdgePainter(
                gradient: edge,
                radius: ArenaUltra.buttonRadius,
              ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: _disabled ? null : onPressed,
            borderRadius: radius,
            child: Padding(padding: padding, child: Center(child: child)),
          ),
        ),
      ),
    );

    final clock = solid == null ? null : ArenaMotion.of(context);
    final pressable = ArenaPress(
      enabled: !_disabled,
      child: clock == null
          ? wrapped
          : CustomPaint(
              foregroundPainter: ArenaShinePainter(
                clock,
                radius: ArenaUltra.buttonRadius,
              ),
              child: RepaintBoundary(child: wrapped),
            ),
    );
    if (fullWidth) {
      return SizedBox(width: double.infinity, child: pressable);
    }
    return pressable;
  }

  /// Couleur pleine du bouton ; `null` si désactivé ou sans remplissage.
  Color? _solidColor(ColorScheme scheme) {
    if (_disabled) return null;
    return switch (variant) {
      ArenaButtonVariant.primary => scheme.primary,
      ArenaButtonVariant.danger => ArenaColors.danger,
      ArenaButtonVariant.success => ArenaColors.statusOk,
      ArenaButtonVariant.secondary || ArenaButtonVariant.ghost => null,
    };
  }

  Gradient? _edge(ColorScheme scheme) {
    if (variant == ArenaButtonVariant.ghost) return null;
    final solid = _solidColor(scheme);
    return solid == null ? ArenaUltra.glassEdge : ArenaUltra.edge(solid);
  }

  Color _backgroundColor(ColorScheme scheme) {
    if (_disabled) {
      return switch (variant) {
        ArenaButtonVariant.primary ||
        ArenaButtonVariant.danger ||
        ArenaButtonVariant.success =>
          ArenaColors.surfaceLight,
        ArenaButtonVariant.secondary || ArenaButtonVariant.ghost =>
          Colors.transparent,
      };
    }
    return switch (variant) {
      ArenaButtonVariant.primary => scheme.primary,
      ArenaButtonVariant.danger => ArenaColors.danger,
      ArenaButtonVariant.success => ArenaColors.statusOk,
      ArenaButtonVariant.secondary || ArenaButtonVariant.ghost =>
        Colors.transparent,
    };
  }

  Color _foregroundColor(ColorScheme scheme) {
    if (_disabled) return ArenaColors.textFaint;
    return switch (variant) {
      ArenaButtonVariant.primary ||
      ArenaButtonVariant.danger =>
        Colors.white,
      // Success = vert vif → texte foncé (void_) pour le contraste WCAG.
      ArenaButtonVariant.success => ArenaColors.void_,
      ArenaButtonVariant.secondary => ArenaColors.text,
      ArenaButtonVariant.ghost => scheme.primary,
    };
  }
}
