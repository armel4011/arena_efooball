import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:flutter/material.dart';

// Briques ULTRA+ propres aux écrans super-admin (mobile).

/// Couleur de texte lisible sur un aplat [c].
Color superOn(Color c) =>
    ThemeData.estimateBrightnessForColor(c) == Brightness.dark
        ? ArenaColors.bone
        : ArenaColors.void_;

/// Visuel associé à un jeu.
String superGameVisual(GameType g) => switch (g) {
      GameType.efootball => ArenaVisuals.football,
      GameType.draughts => ArenaVisuals.draughts,
      GameType.eaSportsFc => ArenaVisuals.mobileFc,
      GameType.dreamLeague => ArenaVisuals.dreamLeague,
      GameType.chess => ArenaVisuals.chess,
    };

/// Couleur associée à un jeu.
Color superGameColor(GameType g) => switch (g) {
      GameType.efootball => ArenaColors.gameEfoot,
      GameType.draughts => ArenaColors.gameDraughts,
      GameType.eaSportsFc => ArenaColors.gameFc,
      GameType.dreamLeague => ArenaColors.gameDream,
      GameType.chess => ArenaColors.gameChess,
    };

/// Nom en capitales condensées (sans dégradé : utilisable en liste).
class SuperName extends StatelessWidget {
  const SuperName(this.text, {this.size = 26, this.maxLines = 2, super.key});

  final String text;
  final double size;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
        text,
        // Titre déjà grand : borné pour ne pas couper les mots.
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
        style: ArenaText.h1.copyWith(fontSize: size, height: 1.05),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
}

/// En-tête de carte : avatar, lignes, étiquette (sous les lignes quand le
/// texte est agrandi, pour laisser la largeur au nom).
class SuperHead extends StatelessWidget {
  const SuperHead({
    required this.avatar,
    required this.children,
    this.tag,
    super.key,
  });

  final Widget avatar;
  final List<Widget> children;
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        avatar,
        const SizedBox(width: ArenaSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ...children,
              if (large && tag != null) ...[
                const SizedBox(height: ArenaSpacing.xs),
                tag!,
              ],
            ],
          ),
        ),
        if (!large && tag != null) ...[
          const SizedBox(width: ArenaSpacing.sm),
          tag!,
        ],
      ],
    );
  }
}

/// Texte d'aide sous un champ (jamais tronqué).
class SuperHelp extends StatelessWidget {
  const SuperHelp(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, left: ArenaSpacing.xs),
        child: Text(text, style: ArenaText.bodyMuted),
      );
}

/// Étiquette d'état pleine.
class SuperTag extends StatelessWidget {
  const SuperTag(this.label, {required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fg = superOn(color);
    // Aplat assombri sous un texte clair, pour rester lisible en petit.
    final bg = fg == ArenaColors.bone
        ? Color.lerp(color, ArenaColors.void_, 0.22)!
        : color;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: ArenaRadius.pill,
        border: Border.all(color: color),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: ArenaText.badge.copyWith(fontSize: 10, color: fg),
        ),
      ),
    );
  }
}

/// Bouton plein dans une couleur libre ; mêmes cotes qu'`ArenaButton`.
class SuperSolidButton extends StatelessWidget {
  const SuperSolidButton({
    required this.label,
    required this.color,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.large = false,
    super.key,
  });

  final String label;
  final Color color;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final on = !isLoading && onPressed != null;
    final fg = on ? superOn(color) : ArenaColors.silverDim;
    final br = BorderRadius.circular(ArenaUltra.buttonRadius);
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          gradient: on ? ArenaUltra.button(color) : ArenaUltra.glass,
          boxShadow: on ? ArenaUltra.glow(color) : null,
        ),
        child: CustomPaint(
          foregroundPainter: ArenaEdgePainter(
            gradient: on ? ArenaUltra.edge(color) : ArenaUltra.glassEdge,
            radius: ArenaUltra.buttonRadius,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: on ? onPressed : null,
              borderRadius: br,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: large ? 54 : 46),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                    vertical: ArenaSpacing.sm,
                  ),
                  child: Center(
                    heightFactor: 1,
                    child: isLoading
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: fg,
                            ),
                          )
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                if (icon != null) ...[
                                  Icon(icon, size: 20, color: fg),
                                  const SizedBox(width: ArenaSpacing.sm),
                                ],
                                Text(
                                  label,
                                  style: (large
                                          ? ArenaText.ctaLarge
                                          : ArenaText.cta)
                                      .copyWith(color: fg),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pastille de choix : pleine si sélectionnée, verre sinon.
class SuperPill extends StatelessWidget {
  const SuperPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color = ArenaColors.neonRed,
    this.big = false,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color color;

  /// Grande pastille (capitales condensées, pleine largeur).
  final bool big;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? superOn(color) : ArenaColors.bone;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      style: big
          ? ArenaText.cta.copyWith(color: fg)
          : ArenaText.body.copyWith(color: fg, fontWeight: FontWeight.w600),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: ArenaRadius.pill,
          gradient: selected ? ArenaUltra.button(color) : ArenaUltra.glass,
          border: Border.all(color: selected ? color : ArenaColors.borderHi),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: ArenaRadius.pill,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: big ? ArenaSpacing.sm : ArenaSpacing.md,
                  vertical: ArenaSpacing.sm,
                ),
                child: Center(
                  widthFactor: big ? null : 1,
                  heightFactor: 1,
                  child: big
                      ? FittedBox(fit: BoxFit.scaleDown, child: text)
                      : text,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Anneau de progression avec une valeur au centre.
class SuperRing extends StatelessWidget {
  const SuperRing({
    required this.ratio,
    required this.value,
    required this.color,
    this.size = 84,
    super.key,
  });

  /// `null` pendant un chargement (anneau vide, sans animation).
  final double? ratio;
  final String value;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.all(size * 0.05),
                child: CircularProgressIndicator(
                  value: (ratio ?? 0).clamp(0, 1).toDouble(),
                  strokeWidth: size * 0.1,
                  strokeCap: StrokeCap.round,
                  color: color,
                  backgroundColor: ArenaColors.steel,
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.all(size * 0.2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: ArenaText.h1.copyWith(fontSize: size * 0.3),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Barre de progression arrondie.
class SuperBar extends StatelessWidget {
  const SuperBar({required this.value, required this.color, super.key});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: ArenaRadius.pill,
        child: LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(),
          minHeight: 8,
          color: color,
          backgroundColor: ArenaColors.steel,
        ),
      );
}

/// Filet pointillé (ticket) ou contour pointillé arrondi.
class SuperDashPainter extends CustomPainter {
  const SuperDashPainter({required this.color, this.radius});

  final Color color;

  /// Rayon du contour ; `null` = simple filet horizontal.
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final r = radius;
    final path = Path();
    if (r == null) {
      path
        ..moveTo(0, size.height / 2)
        ..lineTo(size.width, size.height / 2);
    } else {
      path.addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          Radius.circular(r),
        ),
      );
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(SuperDashPainter old) =>
      old.color != color || old.radius != radius;
}

/// Filet pointillé horizontal.
class SuperDashLine extends StatelessWidget {
  const SuperDashLine({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
        height: 21,
        width: double.infinity,
        child: CustomPaint(
          painter: SuperDashPainter(color: ArenaColors.steel),
        ),
      );
}

/// Zone de dépôt d'image (contour pointillé).
class SuperDropZone extends StatelessWidget {
  const SuperDropZone({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: const SuperDashPainter(
          color: ArenaColors.signalBlue,
          radius: ArenaUltra.cardRadius,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: ArenaUltra.tint(ArenaColors.signalBlue),
            borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
              child: Padding(
                padding: const EdgeInsets.all(ArenaSpacing.xl),
                child: Column(
                  children: [
                    const Icon(
                      Icons.add_photo_alternate,
                      size: 44,
                      color: ArenaColors.bone,
                    ),
                    const SizedBox(height: ArenaSpacing.sm),
                    Text(
                      label,
                      style: ArenaText.body,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

/// État vide : emoji + phrase en grand.
class SuperEmpty extends StatelessWidget {
  const SuperEmpty({required this.emoji, required this.label, super.key});

  final String emoji;
  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(ArenaSpacing.xl),
          child: Column(
            children: [
              Text(emoji, style: ArenaText.h1.copyWith(fontSize: 56)),
              const SizedBox(height: ArenaSpacing.md),
              ArenaChromeText(
                label,
                style: ArenaText.h1.copyWith(fontSize: 28),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

/// Onglets : pilule de la couleur de l'écran, libellés condensés.
class SuperTabBar extends StatelessWidget {
  const SuperTabBar({
    required this.labels,
    this.color,
    this.scrollable = false,
    super.key,
  });

  final List<String> labels;
  final Color? color;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.lg,
        vertical: ArenaSpacing.xs,
      ),
      child: TabBar(
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.center : null,
        labelStyle: ArenaText.cta.copyWith(fontSize: 17),
        unselectedLabelStyle: ArenaText.cta.copyWith(fontSize: 17),
        labelColor: c == null ? null : superOn(c),
        indicator: c == null
            ? null
            : BoxDecoration(
                borderRadius: BorderRadius.circular(ArenaRadius.lg),
                gradient: ArenaUltra.button(c),
              ),
        tabs: [for (final l in labels) Tab(text: l)],
      ),
    );
  }
}

/// Barre de saisie d'un fil : champ (image en suffixe) + envoi rond.
class SuperComposer extends StatelessWidget {
  const SuperComposer({
    required this.field,
    required this.sendLabel,
    required this.busy,
    required this.onSend,
    super.key,
  });

  final Widget field;

  /// Libellé d'envoi : bulle d'aide et lecteurs d'écran.
  final String sendLabel;
  final bool busy;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            ArenaSpacing.lg,
            ArenaSpacing.sm,
            ArenaSpacing.md,
            ArenaSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(child: field),
              const SizedBox(width: ArenaSpacing.sm),
              DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: busy
                      ? ArenaUltra.glass
                      : ArenaUltra.button(ArenaColors.neonRed),
                  boxShadow: busy ? null : ArenaUltra.glow(ArenaColors.neonRed),
                ),
                child: IconButton(
                  constraints:
                      const BoxConstraints.tightFor(width: 52, height: 52),
                  tooltip: sendLabel,
                  onPressed: busy ? null : onSend,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send, color: ArenaColors.bone),
                ),
              ),
            ],
          ),
        ),
      );
}
