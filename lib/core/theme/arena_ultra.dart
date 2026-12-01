// ============================================================================
// ARENA — Langage visuel ULTRA+
// ============================================================================
// Verre sombre, contours lumineux, titres chromés, boutons en relief.
//
// Choix de performance (téléphones modestes) : aucun `BackdropFilter`, le
// « verre » est un simple dégradé ; les halos sont des `BoxShadow`.
// Les `ShaderMask` sont réservés aux titres et aux visuels fixes.
// ============================================================================

import 'dart:math' as math;

import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:flutter/material.dart';

/// Visuels embarqués (voir `assets/images/ultra/`).
class ArenaVisuals {
  ArenaVisuals._();
  static const String _base = 'assets/images/ultra';
  static const String hero = '$_base/hero.jpg';
  static const String trophy = '$_base/trophy.jpg';
  static const String football = '$_base/football.jpg';
  static const String draughts = '$_base/draughts.jpg';
  static const String mobileFc = '$_base/mobile_fc.jpg';
  static const String dreamLeague = '$_base/dream_league.jpg';
  static const String winnings = '$_base/winnings.jpg';
  static const String shield = '$_base/shield.jpg';
  static const String duel = '$_base/duel.jpg';
  static const String live = '$_base/live.jpg';
  static const String podium = '$_base/podium.jpg';
}

/// Dégradés dérivés d'une couleur d'accent.
class ArenaUltra {
  ArenaUltra._();

  static const double cardRadius = 20;
  static const double buttonRadius = 24;

  static Color _light(Color c) => Color.lerp(c, Colors.white, 0.35)!;
  static Color _dark(Color c) => Color.lerp(c, Colors.black, 0.32)!;

  /// Surface « verre » neutre.
  static const LinearGradient glass = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xF01F1F2A), Color(0xE014141C), Color(0xD00D0D13)],
    stops: [0, 0.55, 1],
  );

  /// Surface verre teintée par un accent.
  static LinearGradient tint(Color c) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(c.withValues(alpha: 0.26), ArenaColors.carbon),
          Color.alphaBlend(c.withValues(alpha: 0.07), ArenaColors.carbon),
        ],
      );

  /// Corps d'un bouton plein : reflet clair en haut, base plus sombre.
  static LinearGradient button(Color c) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_light(c), c, _dark(c)],
        stops: const [0, 0.28, 1],
      );

  /// Contour lumineux d'un accent.
  static LinearGradient edge(Color c) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _light(c).withValues(alpha: 0.9),
          c.withValues(alpha: 0.22),
          c.withValues(alpha: 0.6),
        ],
        stops: const [0, 0.5, 1],
      );

  /// Contour neutre du verre.
  static const LinearGradient glassEdge = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0x57FFFFFF), Color(0x0FFFFFFF), Color(0x524C7AFF)],
    stops: [0, 0.45, 1],
  );

  static const LinearGradient chrome = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Colors.white, ArenaColors.bone, ArenaColors.silver],
    stops: [0, 0.45, 1],
  );

  static LinearGradient text(Color c) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_light(c), c],
      );

  static List<BoxShadow> glow(Color c) => [
        BoxShadow(
          color: c.withValues(alpha: 0.38),
          blurRadius: 24,
          offset: const Offset(0, 8),
        ),
      ];

  static const List<BoxShadow> relief = [
    BoxShadow(
      color: Color(0x66000000),
      blurRadius: 18,
      offset: Offset(0, 8),
    ),
  ];
}

/// Peint un contour dégradé arrondi (Flutter ne gère pas les bordures en
/// dégradé dans [BoxDecoration]).
class ArenaEdgePainter extends CustomPainter {
  const ArenaEdgePainter({
    required this.gradient,
    required this.radius,
    this.width = 1,
  });

  final Gradient gradient;
  final double radius;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = (Offset.zero & size).deflate(width / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius - width / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = gradient.createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(ArenaEdgePainter old) =>
      old.gradient != gradient || old.radius != radius || old.width != width;
}

/// Surface ULTRA+ : verre neutre, ou teinté si [accent] est fourni.
class ArenaSurface extends StatelessWidget {
  const ArenaSurface({
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.all(ArenaSpacing.lg),
    this.radius = ArenaUltra.cardRadius,
    this.edgeWidth = 1,
    this.image,
    this.glow = false,
    this.onTap,
    super.key,
  });

  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double edgeWidth;

  /// Visuel de fond (assombri pour garder le texte lisible).
  final String? image;
  final bool glow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = accent;
    final br = BorderRadius.circular(radius);
    final content = Padding(padding: padding, child: child);
    final clock = glow && c != null ? ArenaMotion.of(context) : null;
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        gradient:
            c == null || image != null ? ArenaUltra.glass : ArenaUltra.tint(c),
        boxShadow: glow && c != null ? ArenaUltra.glow(c) : ArenaUltra.relief,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: c == null ? ArenaUltra.glassEdge : ArenaUltra.edge(c),
          radius: radius,
          width: edgeWidth,
        ),
        child: ClipRRect(
          borderRadius: br,
          child: Stack(
            children: [
              if (image != null)
                Positioned.fill(
                  child: ArenaVisual(asset: image!, veil: ArenaVeil.left),
                ),
              Material(
                color: Colors.transparent,
                child: onTap == null
                    ? content
                    : InkWell(onTap: onTap, child: content),
              ),
            ],
          ),
        ),
      ),
    );
    return ArenaReveal(
      child: ArenaPress(
        enabled: onTap != null,
        scale: 0.975,
        child: clock == null
            ? card
            : CustomPaint(
                foregroundPainter: ArenaRunnerPainter(
                  clock,
                  color: c!,
                  radius: radius,
                ),
                child: RepaintBoundary(child: card),
              ),
      ),
    );
  }
}

/// Assombrissement appliqué sur un visuel pour la lisibilité.
/// `screen` : visuel d'ambiance derrière des champs et du texte.
enum ArenaVeil { none, left, bottom, screen, full }

/// Visuel décoratif : ignoré par les lecteurs d'écran, décodé à la taille
/// utile, silencieux si l'asset manque (tests, builds partiels).
class ArenaVisual extends StatelessWidget {
  const ArenaVisual({
    required this.asset,
    this.veil = ArenaVeil.none,
    this.alignment = Alignment.center,
    this.opaque = false,
    super.key,
  });

  final String asset;
  final ArenaVeil veil;

  /// Garde le fondu au noir même sur un décor (vignette dans une carte).
  final bool opaque;
  final Alignment alignment;

  static Gradient? _veilGradient(ArenaVeil veil) {
    Color v(double a) => ArenaColors.void_.withValues(alpha: a);
    return switch (veil) {
      ArenaVeil.none => null,
      ArenaVeil.left => LinearGradient(
          colors: [v(0.94), v(0.72), v(0.30)],
          stops: const [0, 0.55, 1],
        ),
      ArenaVeil.bottom => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [v(0.15), v(0.35), v(1)],
          stops: const [0, 0.45, 1],
        ),
      ArenaVeil.screen => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [v(0.5), v(0.74), v(1)],
          stops: const [0, 0.45, 1],
        ),
      ArenaVeil.full => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [v(0.72), v(0.9)],
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Sur un décor, un visuel « bas » s'efface au lieu de finir en noir.
    final melt =
        (veil == ArenaVeil.bottom || veil == ArenaVeil.screen) && !opaque &&
            ArenaStage.covers(context);
    final image = Image.asset(
      asset,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      alignment: alignment,
      cacheWidth: 720,
      excludeFromSemantics: true,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: melt
            ? ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    for (final a in veil == ArenaVeil.bottom
                        ? const [0.0, 0.85, 0.65, 0.0]
                        : const [0.0, 0.5, 0.26, 0.0])
                      ArenaColors.void_.withValues(alpha: a),
                  ],
                  stops: const [0, 0.14, 0.5, 1],
                ).createShader(r),
                child: image,
              )
            : DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(gradient: _veilGradient(veil)),
                child: image,
              ),
      ),
    );
  }
}

/// Objet 3D sur fond noir, fondu en cercle dans l'écran.
class ArenaOrb extends StatelessWidget {
  const ArenaOrb({required this.asset, this.size = 260, super.key});

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ArenaFloat(
      child: RepaintBoundary(
      child: ExcludeSemantics(
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => const RadialGradient(
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, 0.68, 1],
          ).createShader(r),
          // La luminosité devient l'opacité : le noir du visuel s'efface sur
          // le décor au lieu de former un disque.
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              1, 0, 0, 0, 0, //
              0, 1, 0, 0, 0, //
              0, 0, 1, 0, 0, //
              2.2, 2.2, 2.2, 0, -14,
            ]),
            child: Image.asset(
              asset,
              width: size,
              height: size,
              fit: BoxFit.cover,
              cacheWidth: 560,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => SizedBox.square(dimension: size),
            ),
          ),
        ),
      ),
    ),
    );
  }
}

/// Texte en dégradé : chrome par défaut, ou teinté par [color].
class ArenaChromeText extends StatelessWidget {
  const ArenaChromeText(
    this.text, {
    required this.style,
    this.color,
    this.textAlign,
    this.maxLines,
    this.fit = false,
    super.key,
  });

  final String text;
  final TextStyle style;
  final Color? color;
  final TextAlign? textAlign;
  final int? maxLines;

  /// Réduit le texte pour tenir sur une ligne au lieu de le couper.
  final bool fit;

  @override
  Widget build(BuildContext context) {
    final c = color;
    // `modulate` sur texte blanc = le dégradé, tout en laissant aux emoji
    // leurs couleurs (`srcIn` les réduirait à une silhouette grise).
    // Seuls les grands titres brillent : un masque de plus par image.
    final clock =
        (style.fontSize ?? 0) >= 40 ? ArenaMotion.of(context) : null;
    final label = ShaderMask(
      blendMode: BlendMode.modulate,
      shaderCallback: (r) =>
          (c == null ? ArenaUltra.chrome : ArenaUltra.text(c)).createShader(r),
      child: Text(
        text,
        style: style.copyWith(color: Colors.white),
        textAlign: textAlign,
        maxLines: fit ? 1 : maxLines,
        overflow: maxLines == null || fit ? null : TextOverflow.ellipsis,
      ),
    );
    final shown =
        clock == null ? label : ArenaGlint(clock: clock, child: label);
    if (!fit) return shown;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: textAlign == TextAlign.center
          ? Alignment.center
          : Alignment.centerLeft,
      child: shown,
    );
  }
}

/// Chevrons du logo, signature des titres de section.
class ArenaChevrons extends StatelessWidget {
  const ArenaChevrons({required this.color, this.size = 11, super.key});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ArenaLoop(
        builder: (_, t, child) => Transform.translate(
          offset: Offset(math.max<double>(0, math.sin(t * 3.2)) * 3, 0),
          child: child,
        ),
        child: CustomPaint(
        size: Size(size * 1.15, size),
        painter: _ChevronPainter(color),
      ),
      );
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    for (var i = 0; i < 2; i++) {
      final x = h * 0.08 + i * h * 0.5;
      canvas.drawPath(
        Path()
          ..moveTo(x, h * 0.08)
          ..lineTo(x + h * 0.42, h / 2)
          ..lineTo(x, h * 0.92),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.16
          ..color = color.withValues(alpha: i == 0 ? 1 : 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_ChevronPainter old) => old.color != color;
}

/// Titre de section ULTRA+ : chevrons + Bebas Neue chromé.
class ArenaSectionTitle extends StatelessWidget {
  const ArenaSectionTitle(
    this.label, {
    this.color = ArenaColors.signalBlue,
    this.leading,
    this.trailing,
    super.key,
  });

  final String label;
  final Color color;

  /// Remplace les chevrons (ex. point LIVE animé).
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          leading ?? ArenaChevrons(color: color),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: ArenaChromeText(label, style: ArenaText.section, fit: true),
          ),
          if (trailing != null) trailing!,
        ],
      );
}
