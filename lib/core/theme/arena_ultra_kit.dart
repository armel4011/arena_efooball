import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:flutter/material.dart';

// Briques de composition ULTRA+ partagées par les écrans mobile ET Windows
// (aucune ne suppose un `Scaffold` ni un thème Material au-dessus d'elle).

/// Pastille d'icône teintée (tête de ligne de réglage, de notification…).
class ArenaIconTile extends StatelessWidget {
  const ArenaIconTile({
    required this.icon,
    this.color = ArenaColors.signalBlue,
    this.size = 36,
    super.key,
  });

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: ArenaUltra.tint(color),
          borderRadius: BorderRadius.circular(size * 0.3),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Icon(icon, size: size * 0.5, color: color),
      );
}

/// Groupe de lignes dans une même surface, séparées par un filet.
class ArenaRowGroup extends StatelessWidget {
  const ArenaRowGroup({
    required this.children,
    this.accent,
    this.padding = const EdgeInsets.symmetric(
      horizontal: ArenaSpacing.md,
      vertical: ArenaSpacing.xs,
    ),
    this.indent = 0,
    super.key,
  });

  final List<Widget> children;
  final Color? accent;
  final EdgeInsetsGeometry padding;

  /// Retrait du filet (largeur de la pastille d'icône en tête de ligne).
  final double indent;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: accent,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0)
                Padding(
                  padding: EdgeInsets.only(left: indent),
                  child: const SizedBox(
                    height: 1,
                    child: ColoredBox(color: ArenaColors.border),
                  ),
                ),
              children[i],
            ],
          ],
        ),
      );
}

/// Ligne « pastille + titre + sous-titre + fin ».
class ArenaListRow extends StatelessWidget {
  const ArenaListRow({
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.color = ArenaColors.signalBlue,
    this.titleColor,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String title;
  final String? subtitle;

  /// Icône de la pastille ; ignorée si [leading] est fourni.
  final IconData? icon;
  final Widget? leading;
  final Color color;
  final Color? titleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final lead =
        leading ?? (icon == null ? null : ArenaIconTile(icon: icon!, color: color));
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
      child: Row(
        children: [
          if (lead != null) ...[lead, const SizedBox(width: ArenaSpacing.md)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ArenaText.h3.copyWith(
                    fontSize: 14,
                    color: titleColor ?? ArenaColors.bone,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: ArenaText.bodyMuted),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: ArenaSpacing.sm),
            trailing!,
          ] else if (onTap != null)
            const Icon(
              Icons.chevron_right,
              size: 20,
              color: ArenaColors.silver,
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ArenaRadius.md),
        child: row,
      ),
    );
  }
}

/// Ligne « libellé … valeur » d'un récapitulatif.
class ArenaFactRow extends StatelessWidget {
  const ArenaFactRow({
    required this.label,
    required this.value,
    this.valueColor = ArenaColors.bone,
    this.mono = true,
    super.key,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool mono;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              flex: 2,
              fit: FlexFit.tight,
              child: Text(label, style: ArenaText.bodyMuted),
            ),
            const SizedBox(width: ArenaSpacing.md),
            Flexible(
              flex: 3,
              fit: FlexFit.tight,
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: (mono ? ArenaText.mono : ArenaText.h3).copyWith(
                  color: valueColor,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Très grand nombre (montant, score, compteur) en dégradé.
class ArenaBigValue extends StatelessWidget {
  const ArenaBigValue(
    this.value, {
    this.color = ArenaColors.signalBlue,
    this.unit,
    this.size = 64,
    this.center = false,
    super.key,
  });

  final String value;
  final Color? color;
  final String? unit;
  final double size;
  final bool center;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: center ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment:
            center ? MainAxisAlignment.center : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: ArenaChromeText(
              value,
              style: ArenaText.display.copyWith(fontSize: size),
              color: color,
              fit: true,
            ),
          ),
          if (unit != null) ...[
            const SizedBox(width: ArenaSpacing.sm),
            Padding(
              padding: EdgeInsets.only(bottom: size * 0.12),
              child: Text(
                unit!,
                style: ArenaText.mono.copyWith(
                  color: color ?? ArenaColors.silver,
                ),
              ),
            ),
          ],
        ],
      );
}

/// Tuile chiffre-clé d'un tableau de bord.
class ArenaKpiTile extends StatelessWidget {
  const ArenaKpiTile({
    required this.label,
    required this.value,
    this.icon,
    this.color = ArenaColors.signalBlue,
    this.onTap,
    super.key,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: color,
        padding: const EdgeInsets.all(ArenaSpacing.md),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              ArenaIconTile(icon: icon!, color: color, size: 32),
              const SizedBox(height: ArenaSpacing.sm),
            ],
            ArenaChromeText(
              value,
              style: ArenaText.bigNumber,
              color: color,
              fit: true,
            ),
            const SizedBox(height: 2),
            Text(label, style: ArenaText.bodyMuted),
          ],
        ),
      );
}

/// Message d'alerte ou de succès : icône, titre chromé, texte.
class ArenaNotice extends StatelessWidget {
  const ArenaNotice({
    required this.color,
    this.icon,
    this.title,
    this.message,
    this.child,
    super.key,
  });

  final Color color;
  final IconData? icon;
  final String? title;
  final String? message;
  final Widget? child;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: color,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Icon(icon, color: color, size: 24),
              const SizedBox(width: ArenaSpacing.md),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null)
                    Text(title!, style: ArenaText.section),
                  if (title != null && (message != null || child != null))
                    const SizedBox(height: ArenaSpacing.xs),
                  if (message != null) Text(message!, style: ArenaText.body),
                  if (child != null) child!,
                ],
              ),
            ),
          ],
        ),
      );
}

/// Tête d'écran à fort impact : visuel fondu, titre géant, sous-titre.
class ArenaHero extends StatelessWidget {
  const ArenaHero({
    required this.title,
    this.subtitle,
    this.asset,
    this.color,
    this.height = 220,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? asset;

  /// Teinte du titre ; chromé si `null`.
  final Color? color;

  /// Hauteur minimale : le bloc grandit si le texte est agrandi.
  final double height;

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          if (asset != null)
            Positioned.fill(
              child: ArenaVisual(asset: asset!, veil: ArenaVeil.bottom),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ArenaChromeText(
                    title,
                    style: ArenaText.display.copyWith(fontSize: 52),
                    color: color,
                    textAlign: TextAlign.center,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: ArenaSpacing.sm),
                    Text(
                      subtitle!,
                      style: ArenaText.body.copyWith(fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
}
