import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_stage.dart';
import 'package:fluent_ui/fluent_ui.dart';

// Briques ULTRA+ propres à la console Windows (Fluent UI).

/// Titre de page : Bebas Neue chromé, sous-titre optionnel, actions à droite.
///
/// Sous [stackBelow] px, les actions passent sous le titre. [leading] accueille
/// par exemple un bouton retour.
class DesktopPageTitle extends StatelessWidget {
  const DesktopPageTitle(
    this.title, {
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.padding = EdgeInsets.zero,
    this.stackBelow = 620,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final EdgeInsetsGeometry padding;
  final double stackBelow;

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      children: [
        if (leading != null) ...[
          leading!,
          const SizedBox(width: ArenaSpacing.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: ArenaChromeText(
                  title,
                  style: ArenaText.display.copyWith(fontSize: 44, height: 1.1),
                  fit: true,
                ),
              ),
              if (subtitle != null)
                Text(subtitle!, style: ArenaText.bodyMuted),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: padding,
      child: actions.isEmpty
          ? heading
          : LayoutBuilder(
              builder: (context, constraints) {
                final bar = Wrap(
                  spacing: ArenaSpacing.sm,
                  runSpacing: ArenaSpacing.sm,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                );
                if (constraints.maxWidth < stackBelow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      heading,
                      const SizedBox(height: ArenaSpacing.sm),
                      bar,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: ArenaSpacing.lg),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.62,
                      ),
                      child: bar,
                    ),
                  ],
                );
              },
            ),
    );
  }
}

/// Surface ULTRA+ pour contenu Fluent.
///
/// [ArenaSurface] pose un `Material` qui impose le style de texte Material :
/// on rétablit ici celui de Fluent pour les `Text` et icônes sans style.
class DesktopUltraCard extends StatelessWidget {
  const DesktopUltraCard({
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.all(20),
    this.radius = ArenaUltra.cardRadius,
    this.image,
    this.glow = false,
    super.key,
  });

  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final double radius;
  final String? image;
  final bool glow;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: accent,
        padding: padding,
        radius: radius,
        image: image,
        glow: glow,
        child: DefaultTextStyle(
          style: FluentTheme.of(context).typography.body ?? ArenaText.body,
          child: IconTheme(
            data: FluentTheme.of(context).iconTheme,
            child: child,
          ),
        ),
      );
}

/// Fond d'écran : noir profond, lueur rouge en haut à droite.
class DesktopUltraBackground extends StatelessWidget {
  const DesktopUltraBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ArenaMotion(child: Builder(builder: _paint));

  Widget _paint(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(color: ArenaColors.blackPure),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topRight,
              radius: 1.1,
              colors: [
                FluentTheme.of(context).accentColor.normal.withValues(
                      alpha: 0.2,
                    ),
                FluentTheme.of(context).accentColor.normal.withValues(
                      alpha: 0,
                    ),
              ],
            ),
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: ArenaStagePainter(
                FluentTheme.of(context).accentColor.normal,
                strength: 0.32,
                clock: ArenaMotion.of(context),
              ),
              child: RepaintBoundary(child: child),
            ),
          ),
        ),
      );
}

/// Marges standard d'une page de la console.
const EdgeInsets kDesktopPageInsets = EdgeInsets.fromLTRB(
  ArenaDesktop.pagePadding,
  ArenaSpacing.sm,
  ArenaDesktop.pagePadding,
  ArenaDesktop.pagePadding,
);

/// Couleur transparente (fonds neutralisés des contrôles Fluent).
final Color kDesktopClear = ArenaColors.blackPure.withValues(alpha: 0);

const BorderRadius _kFieldRadius = BorderRadius.all(Radius.circular(12));

/// Marge interne des champs ULTRA+ (`TextBox` / `PasswordBox`).
const EdgeInsetsGeometry kDesktopFieldPadding =
    EdgeInsetsDirectional.fromSTEB(12, 11, 12, 11);

/// Fond et contour des champs : à passer en `decoration`.
final WidgetStateProperty<BoxDecoration> kDesktopFieldDecoration =
    WidgetStateProperty.resolveWith(
  (states) => BoxDecoration(
    color: ArenaColors.blackPure.withValues(
      alpha: states.isDisabled ? 0.25 : 0.55,
    ),
    borderRadius: _kFieldRadius,
  ),
);

/// Contour des champs (bleu au focus) : à passer en `foregroundDecoration`.
final WidgetStateProperty<BoxDecoration> kDesktopFieldBorder =
    WidgetStateProperty.resolveWith(
  (states) => BoxDecoration(
    borderRadius: _kFieldRadius,
    border: Border.all(
      color: states.isFocused
          ? ArenaColors.signalBlue
          : states.isHovered
              ? ArenaColors.silverDim
              : ArenaColors.borderHi,
      width: states.isFocused ? 1.6 : 1,
    ),
  ),
);

/// Icône en tête d'un champ.
class DesktopFieldIcon extends StatelessWidget {
  const DesktopFieldIcon(this.icon, {super.key});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 14),
        child: Icon(icon, size: 15, color: ArenaColors.silver),
      );
}

/// Bouton principal ULTRA+ : un `FilledButton` Fluent (focus, curseur et
/// clavier d'origine) posé sur un dégradé en relief.
class DesktopCta extends StatelessWidget {
  const DesktopCta({
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = ArenaColors.neonRed,
    this.busy = false,
    this.large = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;

  /// Remplace le libellé par un indicateur de progression.
  final bool busy;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(large ? 14 : 12);
    final ink = !enabled
        ? ArenaColors.silverDim
        : color.computeLuminance() > 0.3
            ? ArenaColors.blackPure
            : ArenaColors.bone;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: enabled ? ArenaUltra.button(color) : ArenaUltra.glass,
        borderRadius: radius,
        boxShadow: enabled ? ArenaUltra.glow(color) : null,
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: ButtonStyle(
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20, vertical: large ? 14 : 9),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: radius),
          ),
          foregroundColor: WidgetStatePropertyAll(ink),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.isPressed
                ? ArenaColors.blackPure.withValues(alpha: 0.18)
                : states.isHovered
                    ? ArenaColors.bone.withValues(alpha: 0.14)
                    : kDesktopClear,
          ),
        ),
        child: busy
            ? SizedBox(
                height: large ? 26 : 20,
                width: large ? 26 : 20,
                child: const ProgressRing(strokeWidth: 2.5),
              )
            : _ButtonLabel(
                label: label,
                icon: icon,
                color: ink,
                style: large ? ArenaText.ctaLarge : ArenaText.cta,
              ),
      ),
    );
  }
}

/// Bouton secondaire : `Button` Fluent en verre, libellé Bebas.
class DesktopGhostButton extends StatelessWidget {
  const DesktopGhostButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.large = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Teinte du libellé, de l'icône et du contour.
  final Color? color;
  final bool large;

  @override
  Widget build(BuildContext context) => Button(
        onPressed: onPressed,
        style: _glassStyle(
          EdgeInsets.symmetric(horizontal: 16, vertical: large ? 13 : 8),
          edge: color,
        ),
        child: _ButtonLabel(
          label: label,
          icon: icon,
          color: onPressed == null
              ? ArenaColors.silverDim
              : color ?? ArenaColors.bone,
          style: large
              ? ArenaText.cta
              : ArenaText.cta.copyWith(fontSize: 16, letterSpacing: 0.6),
        ),
      );
}

class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({
    required this.label,
    required this.color,
    required this.style,
    this.icon,
  });

  final String label;
  final Color color;
  final TextStyle style;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: ArenaSpacing.sm),
          ],
          Flexible(
            child: Text(
              label,
              style: style.copyWith(color: color),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      );
}

ButtonStyle _glassStyle(EdgeInsets padding, {Color? edge}) => ButtonStyle(
      padding: WidgetStatePropertyAll(padding),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.isPressed
            ? ArenaColors.blackPure
            : states.isHovered
                ? ArenaColors.carbon2
                : ArenaColors.carbon.withValues(alpha: 0.75),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: edge?.withValues(alpha: 0.55) ?? ArenaColors.borderHi,
          ),
        ),
      ),
    );

/// Bouton carré à icône, avec infobulle.
class DesktopIconAction extends StatelessWidget {
  const DesktopIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
    this.size = 40,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: SizedBox.square(
          dimension: size,
          child: Button(
            onPressed: onPressed,
            style: _glassStyle(EdgeInsets.zero, edge: color),
            child: Center(
              child: Icon(
                icon,
                size: size * 0.36,
                color: color ?? ArenaColors.bone,
              ),
            ),
          ),
        ),
      );
}

/// Pastille ronde à initiale.
class DesktopAvatar extends StatelessWidget {
  const DesktopAvatar({
    required this.name,
    this.color = ArenaColors.signalBlue,
    this.size = 32,
    super.key,
  });

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: ArenaUltra.button(color),
          ),
          child: Text(
            name.trim().isEmpty
                ? '?'
                : String.fromCharCode(name.trim().runes.first).toUpperCase(),
            style: ArenaText.section.copyWith(
              fontSize: size * 0.5,
              height: 1,
              letterSpacing: 0,
              color: color.computeLuminance() > 0.3
                  ? ArenaColors.blackPure
                  : ArenaColors.bone,
            ),
          ),
        ),
      );
}

/// Colonne d'un [DesktopTable] : proportionnelle ([flex]) ou fixe ([width]).
class DesktopColumn {
  const DesktopColumn(this.label, {this.flex = 1, this.width});

  final String label;
  final int flex;
  final double? width;

  Widget wrap(Widget child) => width == null
      ? Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: ArenaSpacing.sm),
            child: child,
          ),
        )
      : SizedBox(width: width, child: child);
}

/// Tableau ULTRA+ : en-têtes mono et lignes dans une même surface.
class DesktopTable extends StatelessWidget {
  const DesktopTable({required this.columns, required this.rows, super.key});

  final List<DesktopColumn> columns;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => DesktopUltraCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  for (final c in columns)
                    c.wrap(
                      Text(
                        c.label,
                        style: ArenaText.monoSmall.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            for (final row in rows) ...[const _TableRule(), row],
            const SizedBox(height: ArenaSpacing.sm),
          ],
        ),
      );
}

class _TableRule extends StatelessWidget {
  const _TableRule();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          height: 1,
          child: ColoredBox(color: ArenaColors.border),
        ),
      );
}

/// Ligne d'un [DesktopTable] : liseré d'accent à gauche, survol si cliquable.
class DesktopTableRow extends StatelessWidget {
  const DesktopTableRow({
    required this.columns,
    required this.cells,
    this.accent,
    this.onPressed,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    super.key,
  });

  final List<DesktopColumn> columns;
  final List<Widget> cells;
  final Color? accent;
  final VoidCallback? onPressed;
  final EdgeInsetsGeometry padding;

  Widget _content({required bool hovered}) => DecoratedBox(
        decoration: BoxDecoration(
          color: hovered ? ArenaColors.bone.withValues(alpha: 0.05) : null,
        ),
        child: Stack(
          children: [
            Padding(
              padding: padding,
              child: Row(
                children: [
                  for (var i = 0; i < cells.length; i++)
                    columns[i].wrap(cells[i]),
                ],
              ),
            ),
            if (accent != null)
              Positioned(
                left: 0,
                top: 9,
                bottom: 9,
                width: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: ArenaUltra.button(accent!),
                  ),
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => onPressed == null
      ? _content(hovered: false)
      : HoverButton(
          onPressed: onPressed,
          builder: (context, states) => FocusBorder(
            focused: states.isFocused,
            renderOutside: false,
            child: _content(hovered: states.isHovered || states.isPressed),
          ),
        );
}

/// Marque « >> ARENA ADMIN » (barre latérale, écrans d'authentification).
class DesktopBrand extends StatelessWidget {
  const DesktopBrand({this.size = 28, super.key});

  final double size;

  @override
  Widget build(BuildContext context) {
    final style = ArenaText.display.copyWith(
      fontSize: size,
      height: 1.1,
      letterSpacing: 1.2,
    );
    final accent = FluentTheme.of(context).accentColor.normal;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ArenaChevrons(color: accent, size: size * 0.75),
        SizedBox(width: size * 0.35),
        ArenaChromeText('ARENA', style: style),
        SizedBox(width: size * 0.28),
        ArenaChromeText('ADMIN', style: style, color: accent),
      ],
    );
  }
}
