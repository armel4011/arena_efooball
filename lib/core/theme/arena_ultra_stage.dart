import 'dart:math' as math;

import 'package:arena/core/theme/arena_theme.dart';
import 'package:flutter/material.dart';

/// Teinte violette du décor de la messagerie.
const Color kStageViolet = Color(0xFF8B5CFF);

/// Décor plein écran des onglets joueur : visuel d'arène en haut, faisceaux de
/// projecteurs, halos bleu et rouge, sol en perspective lumineux en bas.
///
/// Statique et isolé dans un `RepaintBoundary` : peint une fois, il ne coûte
/// rien au défilement. Les `ArenaScreenBackground` et `ArenaAppBar` placés
/// dessous s'effacent d'eux-mêmes (voir [ArenaStage.covers]).
class ArenaStage extends StatelessWidget {
  const ArenaStage({
    required this.asset,
    required this.accent,
    required this.child,
    this.alignment = Alignment.topCenter,
    this.imageHeight = 0.56,
    this.quiet = false,
    super.key,
  });

  final String asset;
  final Color accent;
  final Alignment alignment;

  /// Part de la hauteur occupée par le visuel (réduire pour un paysage).
  final double imageHeight;

  /// Décor plus sombre, pour les pages denses en texte.
  final bool quiet;
  final Widget child;

  /// `true` si un décor est déjà peint derrière [context].
  static bool covers(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_StageScope>() != null;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: ArenaColors.void_,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: IgnorePointer(
              // Fondu enchaîné d'un onglet à l'autre.
              child: AnimatedSwitcher(
                duration: ArenaDurations.medium,
                child: _Backdrop(
                  key: ValueKey(asset),
                  asset: asset,
                  accent: accent,
                  alignment: alignment,
                  imageHeight: imageHeight,
                  quiet: quiet,
                ),
              ),
            ),
          ),
          _StageScope(child: child),
        ],
      ),
    );
  }
}

class _StageScope extends InheritedWidget {
  const _StageScope({required super.child});
  @override
  bool updateShouldNotify(_StageScope old) => false;
}

class _Backdrop extends StatelessWidget {
  const _Backdrop({
    required this.asset,
    required this.accent,
    required this.alignment,
    required this.imageHeight,
    required this.quiet,
    super.key,
  });

  final String asset;
  final Color accent;
  final Alignment alignment;
  final double imageHeight;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    Color v(double a) => ArenaColors.void_.withValues(alpha: a);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: ArenaColors.void_),
          if (imageHeight > 0) Align(
            alignment: Alignment.topCenter,
            child: FractionallySizedBox(
              heightFactor: imageHeight,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: quiet
                        ? [v(0.62), v(0.62), v(0.80), v(1)]
                        : [v(0.55), v(0.40), v(0.66), v(1)],
                    stops: const [0, 0.22, 0.6, 1],
                  ),
                ),
                child: Image.asset(
                  asset,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  alignment: alignment,
                  cacheWidth: 840,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          CustomPaint(
            painter: ArenaStagePainter(accent, strength: quiet ? 0.7 : 1),
          ),
        ],
      ),
    );
  }
}

/// Lumières du décor, sans visuel (utilisable seul, ex. console Windows).
class ArenaStagePainter extends CustomPainter {
  const ArenaStagePainter(this.accent, {this.strength = 1});
  final Color accent;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = size.width;
    final h = size.height;
    final full = Offset.zero & size;

    void halo(Offset c, double r, Color color, double alpha) {
      canvas.drawRect(
        full,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha * strength),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    halo(Offset(w * 1.02, h * 0.30), w * 0.95, accent, 0.30);
    halo(Offset(-w * 0.05, h * 0.62), w * 0.85, ArenaColors.signalBlue, 0.20);
    halo(Offset(w * 1.05, h * 0.86), w * 0.80, ArenaColors.neonRed, 0.20);

    // Faisceaux de projecteurs tombant des coins.
    void beam(double x, double angle, double spread, Color c, double alpha) {
      final len = h * 0.8;
      Offset end(double a) =>
          Offset(x + math.sin(a) * len, math.cos(a) * len);
      final l = end(angle - spread);
      final r = end(angle + spread);
      canvas.drawPath(
        Path()
          ..moveTo(x, -12)
          ..lineTo(l.dx, l.dy)
          ..lineTo(r.dx, r.dy)
          ..close(),
        Paint()
          ..blendMode = BlendMode.plus
          // Bords fondus : de la lumière, pas un triangle.
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              c.withValues(alpha: alpha * strength),
              c.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(0, 0, w, len)),
      );
    }

    beam(w * 0.02, 0.48, 0.09, ArenaColors.signalBlue, 0.30);
    beam(w * 0.10, 0.20, 0.05, ArenaColors.signalBlue, 0.20);
    beam(w * 0.98, -0.44, 0.09, accent, 0.30);
    beam(w * 0.88, -0.18, 0.05, accent, 0.18);

    // Sol en perspective.
    final top = h * 0.70;
    final vp = Offset(w / 2, top - h * 0.06);
    final floor = Rect.fromLTRB(0, top, w, h);
    canvas
      ..save()
      ..clipRect(floor);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.34)],
      ).createShader(floor);
    for (var i = -9; i <= 9; i++) {
      canvas.drawLine(vp, Offset(w / 2 + i * w * 0.24, h), line);
    }
    for (var i = 1; i <= 8; i++) {
      final y = top + (h - top) * math.pow(i / 8, 2.1);
      canvas.drawLine(Offset(0, y), Offset(w, y), line);
    }
    canvas.restore();

    // Traits de vitesse en haut à droite, signature du logo.
    final speed = Paint()
      ..strokeWidth = 1.4
      ..shader = LinearGradient(
        colors: [
          ArenaColors.bone.withValues(alpha: 0),
          accent.withValues(alpha: 0.65 * strength),
        ],
      ).createShader(full);
    for (final (x, y, l) in const [
      (0.70, 0.13, 0.42),
      (0.82, 0.16, 0.30),
      (0.58, 0.30, 0.55),
      (0.05, 0.50, 0.26),
      (0.74, 0.56, 0.34),
    ]) {
      canvas.drawLine(
        Offset(w * x, h * y),
        Offset(w * (x + l), h * y - w * l * 0.62),
        speed,
      );
    }

    // Particules (tirage fixe : même décor à chaque peinture).
    final rnd = math.Random(7);
    for (var i = 0; i < 46; i++) {
      final c = i.isEven ? accent : ArenaColors.signalBlue;
      canvas.drawCircle(
        Offset(rnd.nextDouble() * w, rnd.nextDouble() * h * 0.9),
        0.6 + rnd.nextDouble() * 1.5,
        Paint()..color = c.withValues(
            alpha: (0.18 + rnd.nextDouble() * 0.4) * strength,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(ArenaStagePainter old) =>
      old.accent != accent || old.strength != strength;
}
