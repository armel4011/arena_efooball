import 'dart:math' as math;

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

// Briques ULTRA+ propres aux écrans « compte » (auth, profil, notifications).

/// Titre géant chromé dont le mot le plus long tient toujours sur une ligne.
class UltraTitle extends StatelessWidget {
  const UltraTitle(
    this.text, {
    this.size = 56,
    this.color,
    this.textAlign,
    this.margin = ArenaSpacing.lg * 2,
    super.key,
  });

  final String text;
  final double size;
  final Color? color;
  final TextAlign? textAlign;

  /// Largeur d'écran non disponible pour le titre (marges latérales).
  final double margin;

  @override
  Widget build(BuildContext context) {
    final style = ArenaText.display.copyWith(fontSize: size, height: 1);
    final scaler = MediaQuery.textScalerOf(context);
    final room = math.max(80, MediaQuery.sizeOf(context).width - margin);
    var widest = 0.0;
    for (final word in text.split(RegExp(r'\s+'))) {
      final p = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, p.width);
      p.dispose();
    }
    return ArenaChromeText(
      text,
      style: widest <= room
          ? style
          : style.copyWith(fontSize: size * room / widest * 0.98),
      color: color,
      textAlign: textAlign,
    );
  }
}

/// Contenu défilant qui occupe au moins toute la hauteur : un `Spacer` y
/// pousse le bouton principal en bas, sans débordement si le texte grandit.
class UltraFillScroll extends StatelessWidget {
  const UltraFillScroll({
    required this.children,
    this.padding = const EdgeInsets.all(ArenaSpacing.lg),
    super.key,
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      );
}

/// Disque lumineux entouré d'anneaux, avec une icône en son centre.
class UltraPulse extends StatelessWidget {
  const UltraPulse({
    required this.icon,
    this.color,
    this.size = 196,
    super.key,
  });

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    Widget ring(double k, double alpha, Widget child) => Container(
          width: size * k,
          height: size * k,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.withValues(alpha: alpha), width: 1.5),
          ),
          child: child,
        );
    return Center(
      child: ExcludeSemantics(
        child: ring(
          1,
          0.22,
          ring(
            0.8,
            0.38,
            ring(
              0.62,
              0.6,
              UltraDisc(
                color: c,
                size: size * 0.44,
                child: Icon(icon, size: size * 0.2, color: UltraDisc.on(c)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Disque en relief : photo si disponible, sinon initiale sur la couleur.
class UltraDisc extends StatelessWidget {
  const UltraDisc({
    required this.color,
    this.name = '',
    this.photoUrl,
    this.size = 52,
    this.child,
    super.key,
  });

  final Color color;
  final String name;
  final String? photoUrl;
  final double size;

  /// Remplace l'initiale.
  final Widget? child;

  /// Couleur lisible posée sur [c].
  static Color on(Color c) => c.computeLuminance() > 0.32
      ? ArenaColors.void_
      : ArenaText.h1.color!;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl;
    final hasPhoto = url != null && url.isNotEmpty;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: hasPhoto ? null : ArenaUltra.button(color),
        boxShadow: size < 80 ? null : ArenaUltra.glow(color),
        image: hasPhoto
            ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
            : null,
      ),
      child: child ??
          (hasPhoto
              ? null
              : Text(
                  name.isEmpty ? '?' : name[0].toUpperCase(),
                  textScaler: TextScaler.noScaling,
                  style: ArenaText.h1.copyWith(
                    fontSize: size * 0.5,
                    height: 1,
                    color: on(color),
                  ),
                )),
    );
  }
}

/// Bouton d'action carré de la barre du haut (zone tactile 44).
class UltraBarButton extends StatelessWidget {
  const UltraBarButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    super.key,
  });

  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: const ArenaEdgePainter(
          gradient: ArenaUltra.glassEdge,
          radius: 14,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: ArenaUltra.glass,
            borderRadius: BorderRadius.circular(14),
          ),
          child: IconButton(
            icon: Icon(icon, size: 20),
            color: ArenaText.h1.color,
            tooltip: tooltip,
            constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            padding: EdgeInsets.zero,
            onPressed: onPressed,
          ),
        ),
      );
}

/// Pastille de filtre ; pleine quand elle est sélectionnée.
class UltraPill extends StatelessWidget {
  const UltraPill({
    required this.label,
    required this.active,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    const radius = 22.0;
    return Semantics(
      selected: active,
      button: true,
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: active ? ArenaUltra.edge(primary) : ArenaUltra.glassEdge,
          radius: radius,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: active ? ArenaUltra.button(primary) : ArenaUltra.glass,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                    vertical: ArenaSpacing.sm,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      style: ArenaText.h3
                          .copyWith(color: active ? null : ArenaColors.pearl),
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

/// Lettre de résultat (V / D / N) dans une tuile teintée.
class UltraLetter extends StatelessWidget {
  const UltraLetter(this.label, {required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: ArenaUltra.tint(color),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(
          label,
          textScaler: TextScaler.noScaling,
          style: ArenaText.section.copyWith(color: color),
        ),
      );
}

/// Surface sombre cernée d'un contour lumineux : le texte coloré posé dessus
/// reste lisible (contrairement à une surface teintée de la même couleur).
class UltraEdgeCard extends StatelessWidget {
  const UltraEdgeCard({
    required this.accent,
    required this.child,
    this.onTap,
    super.key,
  });

  final Color accent;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: ArenaUltra.edge(accent),
          radius: ArenaUltra.cardRadius,
          width: 1.5,
        ),
        child: ArenaSurface(
          onTap: onTap,
          padding: const EdgeInsets.all(ArenaSpacing.md),
          child: child,
        ),
      );
}

/// Ligne de match récent : résultat, libellé, score géant.
class UltraMatchRow extends StatelessWidget {
  const UltraMatchRow({
    required this.letter,
    required this.color,
    required this.label,
    required this.score,
    required this.onTap,
    super.key,
  });

  final String letter;
  final Color color;
  final String label;
  final String score;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(
          vertical: ArenaSpacing.sm,
          horizontal: ArenaSpacing.md,
        ),
        child: Row(
          children: [
            UltraLetter(letter, color: color),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Text(
                label,
                style: ArenaText.h3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Text(
              score,
              style: ArenaText.bigNumber.copyWith(fontSize: 28, color: color),
            ),
          ],
        ),
      );
}

/// Chiffre-clé centré : grand nombre + libellé.
class UltraStat extends StatelessWidget {
  const UltraStat({
    required this.value,
    required this.label,
    required this.color,
    this.size = 44,
    super.key,
  });

  final String value;
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: ArenaChromeText(
              value,
              style: ArenaText.display.copyWith(fontSize: size, height: 1),
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: ArenaText.h3.copyWith(color: ArenaColors.pearl),
            ),
          ),
        ],
      );
}

/// Consentement : case + texte dans une surface entièrement cliquable.
class UltraConsentTile extends StatelessWidget {
  const UltraConsentTile({
    required this.title,
    required this.value,
    required this.onChanged,
    this.mandatory = false,
    super.key,
  });

  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Ajoute l'astérisque des consentements obligatoires.
  final bool mandatory;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ArenaSurface(
      accent: value ? scheme.primary : null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.sm,
        vertical: ArenaSpacing.xs,
      ),
      child: Row(
        children: [
          Checkbox(
            value: value,
            onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(width: ArenaSpacing.xs),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.sm),
              child: Text.rich(
                TextSpan(
                  text: title,
                  children: [
                    if (mandatory)
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: scheme.error),
                      ),
                  ],
                ),
                style: ArenaText.body.copyWith(fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
