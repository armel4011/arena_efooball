import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:flutter/material.dart';

/// Teinte violette du décor de la messagerie.
const Color kStageViolet = Color(0xFF8B5CFF);

/// Décor plein écran des onglets joueur : visuel d'arène en haut, faisceaux de
/// projecteurs, halos bleu et rouge, sol en perspective lumineux en bas.
///
/// Animé par l'horloge de la page ([ArenaMotion]) et isolé dans des
/// `RepaintBoundary` : le contenu au-dessus n'est jamais repeint. Les `ArenaScreenBackground` et `ArenaAppBar` placés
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
    return ArenaMotion(
      child: ColoredBox(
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
          if (imageHeight > 0)
            Align(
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
                  child: ClipRect(
                    child: ArenaLoop(
                      builder: (_, t, child) => Transform.translate(
                        offset: Offset(
                            math.sin(t * 0.21) * 9, math.cos(t * 0.17) * 6),
                        child: Transform.scale(
                          scale: 1.09 + math.sin(t * 0.25) * 0.04,
                          child: child,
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
              ),
            ),
          RepaintBoundary(
            child: CustomPaint(
              painter: ArenaStagePainter(
                accent,
                strength: quiet ? 0.7 : 1,
                clock: ArenaMotion.of(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lumières du décor, sans visuel (utilisable seul, ex. console Windows).
///
/// Aucun flou : les bords fondus des faisceaux viennent de sommets à opacité
/// nulle, ce qui reste bon marché à repeindre en continu.
class ArenaStagePainter extends CustomPainter {
  ArenaStagePainter(this.accent, {this.strength = 1, this.clock})
      : super(repaint: clock);
  final Color accent;
  final double strength;
  final ArenaClock? clock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = clock?.value ?? 0;
    final w = size.width;
    final h = size.height;
    final full = Offset.zero & size;
    double wave(double speed, double phase) => math.sin(t * speed + phase);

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

    halo(
      Offset(
        w * (1.02 + 0.06 * wave(0.4, 0)),
        h * (0.30 + 0.03 * wave(0.5, 1)),
      ),
      w * 0.95,
      accent,
      0.30 + 0.06 * wave(0.9, 0),
    );
    halo(
      Offset(-w * 0.05, h * (0.62 + 0.05 * wave(0.35, 2))),
      w * 0.85,
      ArenaColors.signalBlue,
      0.20 + 0.05 * wave(0.7, 1.3),
    );
    halo(
      Offset(w * 1.05, h * (0.86 + 0.03 * wave(0.45, 3))),
      w * 0.80,
      ArenaColors.neonRed,
      0.20 + 0.05 * wave(0.8, 2.4),
    );

    // Faisceaux : intensité décroissante en longueur, nulle sur les bords.
    void beam(double x, double angle, double spread, Color c, double alpha) {
      final len = h * 0.85;
      final apex = Offset(x, -14);
      Offset at(double a, double k) =>
          apex + Offset(math.sin(a), math.cos(a)) * (len * k);
      final core = (alpha * strength).clamp(0.0, 1.0);
      final clear = c.withValues(alpha: 0);
      const n = 5;
      final pts = <Offset>[];
      final cols = <Color>[];
      for (var i = 0; i < n; i++) {
        final k0 = i / n;
        final k1 = (i + 1) / n;
        final c0 = c.withValues(alpha: core * (1 - k0));
        final c1 = c.withValues(alpha: core * (1 - k1));
        for (final side in [-spread, spread]) {
          pts.addAll([
            at(angle, k0), at(angle, k1), at(angle + side, k1), //
            at(angle, k0), at(angle + side, k1), at(angle + side, k0),
          ]);
          cols.addAll([c0, c1, clear, c0, clear, clear]);
        }
      }
      canvas.drawVertices(
        ui.Vertices(ui.VertexMode.triangles, pts, colors: cols),
        BlendMode.dst,
        Paint()..blendMode = BlendMode.plus,
      );
    }

    beam(
      w * 0.02,
      0.42 + 0.16 * wave(0.55, 0),
      0.15,
      ArenaColors.signalBlue,
      0.36 + 0.10 * wave(1.3, 0),
    );
    beam(
      w * 0.10,
      0.18 + 0.13 * wave(0.73, 1.1),
      0.09,
      ArenaColors.signalBlue,
      0.26 + 0.08 * wave(1.7, 1),
    );
    beam(
      w * 0.98,
      -0.40 + 0.16 * wave(0.6, 2.2),
      0.15,
      accent,
      0.36 + 0.10 * wave(1.2, 2),
    );
    beam(
      w * 0.88,
      -0.16 + 0.13 * wave(0.8, 0.6),
      0.09,
      accent,
      0.26 + 0.08 * wave(1.6, 3),
    );

    // Sol en perspective qui avance vers le joueur.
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
        colors: [accent.withValues(alpha: 0), accent.withValues(alpha: 0.40)],
      ).createShader(floor);
    for (var i = -9; i <= 9; i++) {
      canvas.drawLine(vp, Offset(w / 2 + i * w * 0.24, h), line);
    }
    final shift = (t * 0.45) % 1;
    for (var i = 0; i <= 8; i++) {
      final y = top + (h - top) * math.pow((i + shift) / 8, 2.1);
      canvas.drawLine(Offset(0, y), Offset(w, y), line);
    }
    // Onde de lumière qui parcourt le sol.
    final py = top + (h - top) * math.pow((t * 0.22) % 1, 2.1);
    final band = Rect.fromLTWH(0, py - 14, w, 28);
    canvas
      ..drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0),
              accent.withValues(alpha: 0.28 * strength),
              accent.withValues(alpha: 0),
            ],
          ).createShader(band),
      )
      ..restore();

    // Traits de vitesse : ils filent en diagonale, chacun à son rythme.
    for (final (x, y, l, speed) in const [
      (0.20, 0.30, 0.42, 0.23),
      (0.55, 0.24, 0.30, 0.31),
      (0.30, 0.48, 0.55, 0.19),
      (-0.10, 0.66, 0.26, 0.27),
      (0.50, 0.74, 0.34, 0.21),
    ]) {
      final p = (t * speed + x + y) % 1;
      final from = Offset(
        w * (x - 0.35 + p * 0.9),
        h * y - w * (p * 0.9 - 0.35) * 0.62,
      );
      final to = from + Offset(w * l, -w * l * 0.62);
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = 1.5
          ..shader = ui.Gradient.linear(from, to, [
            accent.withValues(alpha: 0),
            Color.lerp(accent, ArenaColors.bone, 0.4)!
                .withValues(alpha: 0.75 * strength * math.sin(p * math.pi)),
          ]),
      );
    }

    // Étincelles qui montent et scintillent.
    final rnd = math.Random(7);
    final dot = Paint();
    for (var i = 0; i < 54; i++) {
      final x0 = rnd.nextDouble();
      final y0 = rnd.nextDouble();
      final v = 0.012 + rnd.nextDouble() * 0.04;
      final r = 0.6 + rnd.nextDouble() * 1.7;
      final ph = rnd.nextDouble() * 6.28;
      final y = 1 - (y0 + t * v) % 1;
      final tw = 0.55 + 0.45 * math.sin(t * 2.2 + ph);
      final a = (0.2 + r * 0.22) * tw * strength * math.sin(y * math.pi);
      canvas.drawCircle(
        Offset(w * x0 + math.sin(t * 0.8 + ph) * 12, h * y),
        r,
        dot
          ..color = (i.isEven ? accent : ArenaColors.signalBlue)
              .withValues(alpha: a.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(ArenaStagePainter old) =>
      old.accent != accent || old.strength != strength || old.clock != clock;
}
