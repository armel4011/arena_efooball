import 'dart:math' as math;

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

// Briques visuelles ULTRA+ propres à la salle de match et à
// l'enregistrement. Purement décoratives : aucun état, aucun provider.

/// Anneaux concentriques dont l'intensité décroît vers l'extérieur.
class MatchRingsPainter extends CustomPainter {
  const MatchRingsPainter({
    required this.color,
    required this.radii,
    this.centerY,
  });

  final Color color;
  final List<double> radii;

  /// Ordonnée du centre ; milieu de la zone si `null`.
  final double? centerY;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, centerY ?? size.height / 2);
    for (var i = 0; i < radii.length; i++) {
      // Texte placé sous le centre : anneaux ouverts vers le bas.
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radii[i]),
        centerY == null ? 0 : math.pi * 0.89,
        centerY == null ? 2 * math.pi : math.pi * 1.22,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color.withValues(alpha: 0.55 / (i + 1)),
      );
    }
  }

  @override
  bool shouldRepaint(MatchRingsPainter old) =>
      old.color != color || old.centerY != centerY;
}

/// Disque en relief entouré d'anneaux, tête d'un écran d'état.
class MatchRingIcon extends StatelessWidget {
  const MatchRingIcon({
    required this.icon,
    required this.color,
    this.size = 168,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
        child: CustomPaint(
          painter: MatchRingsPainter(
            color: color,
            radii: [size * 0.3, size * 0.39, size * 0.49],
          ),
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Container(
                width: size * 0.48,
                height: size * 0.48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: ArenaUltra.button(color),
                  boxShadow: ArenaUltra.glow(color),
                ),
                child: Icon(icon, size: size * 0.24, color: ArenaColors.bone),
              ),
            ),
          ),
        ),
      );
}

/// Cadran du compte à rebours : 60 graduations, dont [lit] allumées.
class MatchDialPainter extends CustomPainter {
  const MatchDialPainter({required this.color, required this.lit});

  final Color color;
  final int lit;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 60; i++) {
      final angle = i * math.pi / 30 - math.pi / 2;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final long = i % 5 == 0;
      canvas.drawLine(
        center + dir * (outer - (long ? 16 : 11)),
        center + dir * outer,
        paint
          ..strokeWidth = long ? 2.5 : 2
          ..color = i < lit ? color : ArenaColors.borderHi,
      );
    }
    final ring = Rect.fromCircle(center: center, radius: outer - 30);
    canvas
      ..drawOval(
        ring,
        paint
          ..strokeWidth = 5
          ..color = ArenaColors.borderHi,
      )
      ..drawArc(
        ring,
        -math.pi / 2,
        2 * math.pi * lit / 60,
        false,
        paint..color = color,
      );
  }

  @override
  bool shouldRepaint(MatchDialPainter old) =>
      old.lit != lit || old.color != color;
}

/// Titre chromé + texte d'accompagnement d'une étape.
class MatchStepTitle extends StatelessWidget {
  const MatchStepTitle({
    required this.title,
    this.description,
    this.center = true,
    super.key,
  });

  final String title;
  final String? description;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final align = center ? TextAlign.center : TextAlign.start;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaChromeText(
          title,
          style: ArenaText.display.copyWith(fontSize: 38, height: 1),
          textAlign: align,
        ),
        if (description != null) ...[
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            description!,
            textAlign: align,
            style: ArenaText.bodyMuted.copyWith(fontSize: 13),
          ),
        ],
      ],
    );
  }
}

/// Code de la room en tuiles, sélectionnable, lu d'un seul tenant.
class MatchCodeTiles extends StatelessWidget {
  const MatchCodeTiles({required this.code, required this.color, super.key});

  final String code;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: code,
        excludeSemantics: true,
        child: SelectionArea(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              // Un code se lit toujours de gauche à droite, même en arabe.
              textDirection: TextDirection.ltr,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in code.characters)
                  Container(
                    constraints: const BoxConstraints(minWidth: 40),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: ArenaSpacing.xs,
                      vertical: ArenaSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      gradient: ArenaUltra.tint(color),
                      borderRadius: BorderRadius.circular(ArenaRadius.md),
                      border: Border.all(color: color.withValues(alpha: 0.6)),
                    ),
                    child: Text(
                      c,
                      textAlign: TextAlign.center,
                      style: ArenaText.display.copyWith(
                        fontSize: 42,
                        height: 1.1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// Pastille en relief (DOMICILE, EXTÉRIEUR, nom du jeu…).
class MatchPill extends StatelessWidget {
  const MatchPill({
    required this.label,
    required this.color,
    this.filled = true,
    this.dark = false,
    this.leading,
    super.key,
  });

  final String label;
  final Color color;
  final bool filled;

  /// Texte sombre, pour les fonds clairs.
  final bool dark;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          gradient: filled ? ArenaUltra.button(color) : ArenaUltra.tint(color),
          borderRadius: ArenaRadius.pill,
          border: filled ? null : Border.all(color: color),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: ArenaSpacing.xs),
            ],
            Flexible(
              child: Text(
                label,
                style: ArenaText.badge.copyWith(
                  fontSize: 10,
                  color: dark ? ArenaColors.void_ : ArenaColors.bone,
                ),
              ),
            ),
          ],
        ),
      );
}
