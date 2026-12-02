import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:fluent_ui/fluent_ui.dart';

part 'desktop_ultra_tiles.dart';

// Briques ULTRA+ des écrans finance, communication et super-admin de la
// console Windows : contrôles Fluent habillés (dégradés, relief) et gabarits.

Color get _clear => ArenaColors.bone.withValues(alpha: 0);

/// Texte lisible sur un aplat [c] : noir sur or, vert, cyan ; clair sinon.
Color _onColor(Color c) => c.computeLuminance() > 0.36
    ? ArenaColors.blackPure
    : ArenaColors.bone;

/// Teinte plus claire : un texte rouge ou bleu reste lisible sur fond sombre.
Color deskLight(Color c) => Color.lerp(c, ArenaColors.bone, 0.4)!;

TextStyle get deskBody => ArenaText.body.copyWith(fontSize: 14);
TextStyle get deskMuted => ArenaText.bodyMuted.copyWith(fontSize: 13);

/// Petit intitulé technique en capitales.
TextStyle get deskOverline => ArenaText.monoSmall.copyWith(
      fontSize: 11,
      letterSpacing: 0.8,
      fontWeight: FontWeight.w700,
    );

const EdgeInsets kDeskListPadding = EdgeInsets.fromLTRB(
  ArenaDesktop.pagePadding,
  0,
  ArenaDesktop.pagePadding,
  ArenaDesktop.pagePadding,
);

/// Page de la console : titre chromé puis contenu pleine largeur.
/// [orb] : visuel d'ambiance fondu, en haut à droite, derrière le contenu.
class DeskPage extends StatelessWidget {
  const DeskPage({
    required this.title,
    required this.child,
    this.actions = const [],
    this.orb,
    super.key,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final String? orb;

  @override
  Widget build(BuildContext context) {
    final page = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DesktopPageTitle(
          title,
          actions: actions,
          padding: kDesktopPageInsets.copyWith(bottom: ArenaSpacing.lg),
        ),
        Expanded(child: child),
      ],
    );
    return ScaffoldPage(
      padding: EdgeInsets.zero,
      content: orb == null
          ? SizedBox.expand(child: page)
          : Stack(
              children: [
                Positioned(
                  top: -20,
                  right: 110,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: 0.6,
                      child: ArenaOrb(asset: orb!, size: 270),
                    ),
                  ),
                ),
                Positioned.fill(child: page),
              ],
            ),
    );
  }
}

ButtonStyle _bareButton({
  required Color fg,
  required EdgeInsets padding,
  required TextStyle textStyle,
  required double radius,
}) =>
    ButtonStyle(
      padding: WidgetStatePropertyAll(padding),
      textStyle: WidgetStatePropertyAll(textStyle),
      foregroundColor: WidgetStatePropertyAll(fg),
      backgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.isPressed
            ? ArenaColors.blackPure.withValues(alpha: 0.22)
            : s.isHovered
                ? ArenaColors.bone.withValues(alpha: 0.1)
                : _clear,
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
    );

/// Bouton Fluent en relief : plein (dégradé + halo) ou verre ([solid] faux).
class DeskButton extends StatelessWidget {
  const DeskButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.color = ArenaColors.neonRed,
    this.solid = true,
    this.large = false,
    this.expand = false,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Couleur du corps (plein) ou du contour (verre).
  final Color color;
  final bool solid;
  final bool large;
  final bool expand;
  final bool loading;

  static const double _radius = 14;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final lit = solid && enabled;
    final fg = !enabled
        ? ArenaColors.silver
        : solid
            ? _onColor(color)
            : ArenaColors.bone;
    final size = large ? 22.0 : 18.0;
    final style = _bareButton(
      fg: fg,
      radius: _radius,
      textStyle: ArenaText.cta.copyWith(fontSize: size),
      padding: EdgeInsets.symmetric(
        horizontal: large ? 22 : 18,
        vertical: large ? 8 : 5,
      ),
    );
    final child = ConstrainedBox(
      constraints: BoxConstraints(minHeight: large ? 36 : 32),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            const SizedBox(
              width: 18,
              height: 18,
              child: ProgressRing(strokeWidth: 2.5),
            )
          else
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: size * 0.8, color: fg),
                      const SizedBox(width: ArenaSpacing.sm),
                    ],
                    Text(label, maxLines: 1),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    final button = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radius),
        gradient: lit ? ArenaUltra.button(color) : ArenaUltra.glass,
        boxShadow: lit ? ArenaUltra.glow(color) : null,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient:
              enabled ? ArenaUltra.edge(color) : ArenaUltra.glassEdge,
          radius: _radius,
        ),
        child: solid
            ? FilledButton(style: style, onPressed: onPressed, child: child)
            : Button(style: style, onPressed: onPressed, child: child),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Bouton carré en verre : actualiser, supprimer, joindre…
class DeskIconButton extends StatelessWidget {
  const DeskIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
    this.size = 44,
    super.key,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fg = onPressed == null
        ? ArenaColors.silverDim
        : color == null
            ? ArenaColors.bone
            : deskLight(color!);
    final button = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ArenaRadius.md),
        gradient: ArenaUltra.glass,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient:
              color == null ? ArenaUltra.glassEdge : ArenaUltra.edge(color!),
          radius: ArenaRadius.md,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Button(
            style: _bareButton(
              fg: fg,
              radius: ArenaRadius.md,
              padding: EdgeInsets.zero,
              textStyle: ArenaText.cta,
            ),
            onPressed: onPressed,
            child: Icon(icon, size: 17, color: fg, semanticLabel: tooltip),
          ),
        ),
      ),
    );
    return tooltip == null
        ? button
        : Tooltip(message: tooltip, child: button);
  }
}

/// Bouton « Actualiser » de l'en-tête.
class DeskRefresh extends StatelessWidget {
  const DeskRefresh({
    required this.onPressed,
    this.tooltip = 'Actualiser',
    super.key,
  });

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => DeskIconButton(
        icon: FluentIcons.refresh,
        tooltip: tooltip,
        onPressed: onPressed,
      );
}

/// Pilule sélectionnable ([ToggleButton] Fluent) : onglet, filtre, choix.
class DeskPill extends StatelessWidget {
  const DeskPill({
    required this.label,
    required this.selected,
    required this.onChanged,
    this.color = ArenaColors.neonRed,
    this.dense = false,
    super.key,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onChanged;
  final Color color;
  final bool dense;

  static const double _radius = 12;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? _onColor(color) : ArenaColors.silver;
    final style = _bareButton(
      fg: fg,
      radius: _radius,
      textStyle: ArenaText.h3.copyWith(fontSize: dense ? 12 : 13),
      padding: EdgeInsets.symmetric(horizontal: dense ? 12 : 16, vertical: 9),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radius),
        gradient: selected ? ArenaUltra.button(color) : ArenaUltra.glass,
        boxShadow: selected ? ArenaUltra.glow(color) : null,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: selected ? ArenaUltra.edge(color) : ArenaUltra.glassEdge,
          radius: _radius,
        ),
        child: ToggleButton(
          checked: selected,
          onChanged: onChanged,
          style: ToggleButtonThemeData(
            checkedButtonStyle: style,
            uncheckedButtonStyle: style,
          ),
          child: Text(label),
        ),
      ),
    );
  }
}

/// Pastille d'état pleine.
class DeskBadge extends StatelessWidget {
  const DeskBadge(this.label, {required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: ArenaUltra.button(color),
          borderRadius: BorderRadius.circular(ArenaRadius.round),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            maxLines: 1,
            style: ArenaText.badge.copyWith(
              fontSize: 11,
              color: _onColor(color),
            ),
          ),
        ),
      );
}

/// Étiquette discrète en verre, lisible sur un visuel.
class DeskTag extends StatelessWidget {
  const DeskTag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: ArenaColors.blackPure.withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(ArenaRadius.round),
          border: Border.all(color: ArenaColors.silverDim),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(label, style: ArenaText.h3.copyWith(fontSize: 11)),
        ),
      );
}

/// Carte sombre à contour d'accent : le contenu reste neutre, seule l'arête
/// porte la couleur. [fill] faux : fond uni, raccordé au voile d'un visuel.
class DeskCard extends StatelessWidget {
  const DeskCard({
    required this.child,
    this.accent,
    this.padding = const EdgeInsets.all(20),
    this.fill = true,
    super.key,
  });

  final Widget child;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final bool fill;

  @override
  Widget build(BuildContext context) => DesktopUltraCard(
        accent: accent,
        padding: EdgeInsets.zero,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: fill ? ArenaUltra.glass : null,
            color: fill ? null : ArenaColors.void_,
          ),
          child: SizedBox(
            width: double.infinity,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

/// Récapitulatif « libellé … valeur » dans une surface.
class DeskFacts extends StatelessWidget {
  const DeskFacts(this.rows, {this.mono = true, super.key});

  final List<(String, String)> rows;
  final bool mono;

  @override
  Widget build(BuildContext context) => ArenaRowGroup(
        padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Text(label, style: deskMuted),
                  const SizedBox(width: ArenaSpacing.md),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: (mono ? ArenaText.mono : ArenaText.h3).copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
}

/// Montant géant.
class DeskAmount extends StatelessWidget {
  const DeskAmount(
    this.text, {
    this.color = ArenaColors.signalBlue,
    this.size = 60,
    this.center = false,
    super.key,
  });

  final String text;
  final Color? color;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) => ArenaChromeText(
        text,
        color: color,
        textAlign: center ? TextAlign.center : null,
        style: ArenaText.display.copyWith(fontSize: size, height: 1.05),
        fit: true,
      );
}

/// Titre de carte chromé (Bebas).
class DeskTitle extends StatelessWidget {
  const DeskTitle(
    this.text, {
    this.size = 30,
    this.color,
    this.maxLines = 1,
    super.key,
  });

  final String text;
  final double size;
  final Color? color;
  final int maxLines;

  @override
  Widget build(BuildContext context) => ArenaChromeText(
        text,
        color: color,
        maxLines: maxLines,
        style: ArenaText.display.copyWith(fontSize: size, height: 1.1),
      );
}

/// Nom en Bebas sans dégradé : pour les cartes d'une liste longue.
class DeskName extends StatelessWidget {
  const DeskName(this.text, {this.size = 28, this.maxLines = 1, super.key});

  final String text;
  final double size;
  final int maxLines;

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: ArenaText.display.copyWith(fontSize: size, height: 1.12),
      );
}

/// État vide centré.
class DeskEmpty extends StatelessWidget {
  const DeskEmpty({
    required this.message,
    this.icon = FluentIcons.completed,
    this.color = ArenaColors.silver,
    super.key,
  });

  final String message;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ArenaIconTile(icon: icon, color: color, size: 72),
              const SizedBox(height: ArenaSpacing.lg),
              Text(message, textAlign: TextAlign.center, style: deskBody),
            ],
          ),
        ),
      );
}

/// Colonnes de largeur égale, cartes d'une même ligne à la même hauteur.
List<Widget> _gridRows(int count, int cols, IndexedWidgetBuilder at,
        BuildContext context, double gap,) =>
    [
      for (var r = 0; r * cols < count; r++)
        _gridRow(context, r, count, cols, at, gap),
    ];

Widget _gridRow(BuildContext context, int r, int count, int cols,
    IndexedWidgetBuilder at, double gap,) {
  return Padding(
    padding: EdgeInsets.only(top: r == 0 ? 0 : gap),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var c = 0; c < cols; c++) ...[
            if (c > 0) SizedBox(width: gap),
            Expanded(
              child: r * cols + c < count
                  ? at(context, r * cols + c)
                  : const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    ),
  );
}

int _colsFor(double width, double minTile, int maxCols, double gap) =>
    ((width + gap) / (minTile + gap)).floor().clamp(1, maxCols);

/// Grille non défilante (peu d'éléments).
class DeskGrid extends StatelessWidget {
  const DeskGrid({
    required this.children,
    this.minTile = 380,
    this.maxCols = 2,
    this.gap = ArenaDesktop.cardGap,
    super.key,
  });

  final List<Widget> children;
  final double minTile;
  final int maxCols;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _gridRows(
            children.length,
            _colsFor(c.maxWidth, minTile, maxCols, gap),
            (_, i) => children[i],
            context,
            gap,
          ),
        ),
      );
}

/// Grille défilante paresseuse.
class DeskGridList extends StatelessWidget {
  const DeskGridList({
    required this.itemCount,
    required this.itemBuilder,
    this.minTile = 380,
    this.maxCols = 2,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double minTile;
  final int maxCols;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) {
          const gap = ArenaDesktop.cardGap;
          final cols = _colsFor(
            c.maxWidth - 2 * ArenaDesktop.pagePadding,
            minTile,
            maxCols,
            gap,
          );
          return ListView.builder(
            padding: kDeskListPadding,
            itemCount: (itemCount + cols - 1) ~/ cols,
            itemBuilder: (context, r) =>
                _gridRow(context, r, itemCount, cols, itemBuilder, gap),
          );
        },
      );
}

/// Deux colonnes ; empilées sous [stackBelow].
class DeskSplit extends StatelessWidget {
  const DeskSplit({
    required this.left,
    required this.right,
    this.leftFlex = 1,
    this.rightFlex = 1,
    this.gap = 24,
    this.stackBelow = 720,
    super.key,
  });

  final Widget left;
  final Widget right;
  final int leftFlex;
  final int rightFlex;
  final double gap;
  final double stackBelow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Flex(
          direction:
              c.maxWidth < stackBelow ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: c.maxWidth < stackBelow
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: c.maxWidth < stackBelow
              ? [left, SizedBox(height: gap), right]
              : [
                  Expanded(flex: leftFlex, child: left),
                  SizedBox(width: gap),
                  Expanded(flex: rightFlex, child: right),
                ],
        ),
      );
}

/// Habillage des boîtes de dialogue (structure et boutons Fluent inchangés).
ContentDialogThemeData get deskDialogStyle => ContentDialogThemeData(
      decoration: BoxDecoration(
        color: ArenaColors.carbon,
        borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
        border: Border.all(color: ArenaColors.steel),
        boxShadow: ArenaUltra.relief,
      ),
      titleStyle: ArenaText.section.copyWith(fontSize: 26),
      bodyStyle: deskBody,
      actionsDecoration: const BoxDecoration(
        border: Border(top: BorderSide(color: ArenaColors.border)),
      ),
    );

/// Visuel d'un jeu.
String deskGameVisual(GameType g) => switch (g) {
      GameType.efootball => ArenaVisuals.football,
      GameType.draughts => ArenaVisuals.draughts,
      GameType.eaSportsFc => ArenaVisuals.mobileFc,
      GameType.dreamLeague => ArenaVisuals.dreamLeague,
      GameType.chess => ArenaVisuals.chess,
    };

/// Couleur d'accent d'un jeu.
Color deskGameColor(GameType g) => switch (g) {
      GameType.efootball => ArenaColors.iceCyan,
      GameType.draughts => ArenaColors.neonRed,
      GameType.eaSportsFc => ArenaColors.statusWarn,
      GameType.dreamLeague => ArenaColors.statusOk,
      GameType.chess => ArenaColors.gameChess,
    };
