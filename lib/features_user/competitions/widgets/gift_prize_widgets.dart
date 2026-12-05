import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Widgets joueur ULTRA+ des compétitions récompensées par un **lot
/// physique** : écrin photo (contour or, halo, reflet qui balaie), nom du
/// lot en chromé or, description discrète à côté, pastilles de verre pour
/// les autres places et médaillon sponsor « offert par ».

String _money(double v) =>
    NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');

const Color _gold = ArenaColors.tierGoldWarm;

/// Écrin d'un lot : photo (ou 🎁 flottant), contour dégradé or, halo, reflet
/// périodique et, si [rank] est fourni, médaille du rang en bas à gauche.
class GiftPhoto extends StatelessWidget {
  const GiftPhoto({
    required this.url,
    required this.size,
    this.rank,
    this.aspectRatio = 1,
    super.key,
  });

  final String? url;

  /// Largeur de l'écrin (la hauteur suit [aspectRatio]).
  final double size;
  final int? rank;
  final double aspectRatio;

  static const double _radius = 18;

  @override
  Widget build(BuildContext context) {
    final clock = ArenaMotion.visibleOf(context);
    final br = BorderRadius.circular(_radius);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(gradient: ArenaUltra.tint(_gold)),
      child: Center(
        child: ArenaFloat(
          amplitude: 4,
          child: Text('🎁', style: TextStyle(fontSize: size * 0.4)),
        ),
      ),
    );
    final image = url == null
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url!,
            fit: BoxFit.cover,
            placeholder: (_, __) => placeholder,
            errorWidget: (_, __, ___) => placeholder,
          );
    return SizedBox(
      width: size,
      height: size / aspectRatio,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: br,
                boxShadow: ArenaUltra.glow(_gold),
              ),
              child: CustomPaint(
                foregroundPainter: ArenaEdgePainter(
                  gradient: ArenaUltra.edge(_gold),
                  radius: _radius,
                  width: 1.5,
                ),
                child: ClipRRect(
                  borderRadius: br,
                  child: CustomPaint(
                    foregroundPainter: clock == null
                        ? null
                        : ArenaShinePainter(clock, radius: _radius),
                    child: SizedBox.expand(child: image),
                  ),
                ),
              ),
            ),
          ),
          if (rank != null)
            Positioned(
              left: -6,
              bottom: -6,
              child: _Medal(rank: rank!),
            ),
        ],
      ),
    );
  }
}

/// Médaille ronde du rang (verre or + emoji).
class _Medal extends StatelessWidget {
  const _Medal({required this.rank});
  final int rank;

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: ArenaUltra.button(ArenaColors.carbon2),
          border: Border.all(color: _gold.withValues(alpha: 0.8), width: 1.5),
          boxShadow: ArenaUltra.relief,
        ),
        child: Text(
          prizeRankEmoji(rank - 1),
          style: const TextStyle(fontSize: 17),
        ),
      );
}

/// Pastille de verre teintée (bandeau, autres places, équivalent argent).
class _GlassPill extends StatelessWidget {
  const _GlassPill({
    required this.label,
    required this.color,
    this.bold = false,
    this.maxLines = 1,
  });

  final String label;
  final Color color;
  final bool bold;
  final int maxLines;

  static const double _radius = 14;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: ArenaUltra.edge(color),
          radius: _radius,
          width: 1,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            gradient: ArenaUltra.tint(color),
            borderRadius: BorderRadius.circular(_radius),
          ),
          child: Text(
            label,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: ArenaText.monoSmall.copyWith(
              color: ArenaColors.bone,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              letterSpacing: 0.4,
            ),
          ),
        ),
      );
}

/// Bandeau « 🎁 LOT À GAGNER » : corps de bouton plein + reflet qui balaie.
class _GiftRibbon extends StatelessWidget {
  const _GiftRibbon({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clock = ArenaMotion.visibleOf(context);
    return CustomPaint(
      foregroundPainter:
          clock == null ? null : ArenaShinePainter(clock, radius: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          gradient: ArenaUltra.button(color),
          borderRadius: BorderRadius.circular(10),
          boxShadow: ArenaUltra.glow(color),
        ),
        child: Text(
          label,
          style: ArenaText.section.copyWith(
            fontSize: 15,
            color: ArenaColors.void_,
            letterSpacing: 1.2,
          ),
        ),
      ),
    );
  }
}

/// Nom du lot en chromé or, avec l'éclat métallique des grands titres.
class _GiftTitle extends StatelessWidget {
  const _GiftTitle(this.title, {this.size = 30, this.maxLines = 2});
  final String title;
  final double size;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final text = ArenaChromeText(
      title.toUpperCase(),
      style: ArenaText.display.copyWith(fontSize: size, height: 1),
      color: _gold,
      maxLines: maxLines,
    );
    // ArenaChromeText fait déjà briller les titres ≥ 40 px.
    if (size >= 40) return text;
    return ArenaGlint(clock: ArenaMotion.visibleOf(context), child: text);
  }
}

/// Médaillon sponsor : « OFFERT PAR », logo dans un disque de verre à
/// contour lumineux, nom en chromé (rien si aucun sponsor).
class SponsorLine extends StatelessWidget {
  const SponsorLine({required this.competition, super.key});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final name = competition.sponsorName;
    final logo = competition.sponsorLogoUrl;
    final hasName = name != null && name.isNotEmpty;
    if (!hasName && logo == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.giftOfferedBy.toUpperCase(),
          style: ArenaText.monoSmall.copyWith(
            color: ArenaColors.silver,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(width: ArenaSpacing.sm),
        if (logo != null) ...[
          CustomPaint(
            foregroundPainter: const ArenaEdgePainter(
              gradient: ArenaUltra.glassEdge,
              radius: 18,
              width: 1,
            ),
            child: Container(
              width: 36,
              height: 36,
              padding: const EdgeInsets.all(5),
              decoration: const BoxDecoration(
                gradient: ArenaUltra.glass,
                borderRadius: BorderRadius.all(Radius.circular(18)),
              ),
              child: ClipOval(
                child: CachedNetworkImage(
                  imageUrl: logo,
                  fit: BoxFit.contain,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
        ],
        if (hasName)
          Flexible(
            child: ArenaChromeText(
              name.toUpperCase(),
              style: ArenaText.section.copyWith(fontSize: 18),
              maxLines: 1,
            ),
          ),
      ],
    );
  }
}

/// Bloc récompense de la carte de liste quand la compétition offre un lot :
/// écrin photo du lot principal + nom chromé et description discrète à côté,
/// puis les autres récompenses (pastilles de verre) et le sponsor.
class GiftRewardBlock extends StatelessWidget {
  const GiftRewardBlock({
    required this.competition,
    required this.accent,
    super.key,
  });

  final Competition competition;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final main = c.mainGift!;
    final currency = c.prizePoolCurrency ?? c.registrationCurrency;
    final others = [
      for (final g in c.prizeGifts)
        if (g.rank != main.rank) g,
    ]..sort((a, b) => a.rank.compareTo(b.rank));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GiftPhoto(url: main.photoUrl, size: 116, rank: main.rank),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ArenaChevrons(color: accent, size: 10),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n
                              .giftPrizeForRank(
                                prizeRankLabel(main.rank - 1),
                              )
                              .toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ArenaText.monoSmall.copyWith(
                            color: accent,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _GiftTitle(main.title),
                  if (main.description != null &&
                      main.description!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      main.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ArenaTypography.bodySmall.copyWith(
                        color: ArenaColors.pearl,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (main.allowsCashAlternative) ...[
                    const SizedBox(height: 6),
                    _GlassPill(
                      label: l10n.giftCashAlternative(
                        '${_money(main.cashAlternative!)} $currency',
                      ),
                      color: ArenaColors.statusOk,
                      maxLines: 2,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (others.isNotEmpty || c.prizePoolLocal > 0) ...[
          const SizedBox(height: ArenaSpacing.md),
          Wrap(
            spacing: ArenaSpacing.xs,
            runSpacing: ArenaSpacing.xs,
            children: [
              for (final g in others)
                _GlassPill(
                  label: '${prizeRankEmoji(g.rank - 1)} ${g.title}',
                  color: _gold,
                ),
              if (c.prizePoolLocal > 0)
                _GlassPill(
                  label: '💰 ${l10n.giftPlusCash(
                    '${_money(c.prizePoolLocal)} $currency',
                  )}',
                  color: ArenaColors.statusOk,
                  bold: true,
                ),
            ],
          ),
        ],
        if (c.sponsorName != null || c.sponsorLogoUrl != null) ...[
          const SizedBox(height: ArenaSpacing.md),
          SponsorLine(competition: c),
        ],
      ],
    );
  }
}

/// Onglet Infos du détail : grand écrin du lot principal (bandeau, nom
/// chromé posé sur un voile), puis chaque lot en ligne de verre et le
/// médaillon sponsor.
class GiftPrizesPanel extends StatelessWidget {
  const GiftPrizesPanel({required this.competition, super.key});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final main = c.mainGift!;
    final currency = c.prizePoolCurrency ?? c.registrationCurrency;
    final gifts = [...c.prizeGifts]..sort((a, b) => a.rank.compareTo(b.rank));
    return ArenaSurface(
      accent: _gold,
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaSectionTitle(l10n.giftPrizesTitle, color: _gold),
          const SizedBox(height: ArenaSpacing.md),
          LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                GiftPhoto(
                  url: main.photoUrl,
                  size: box.maxWidth,
                  aspectRatio: 4 / 3,
                ),
                // Voile bas pour poser le nom du lot sur la photo.
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              ArenaColors.void_.withValues(alpha: 0),
                              ArenaColors.void_.withValues(alpha: 0),
                              ArenaColors.void_.withValues(alpha: 0.85),
                            ],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: _GiftRibbon(
                    label: '${prizeRankEmoji(main.rank - 1)} '
                        '${l10n.giftPrizeForRank(prizeRankLabel(main.rank - 1)).toUpperCase()}',
                    color: ArenaColors.hotCoral,
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: _GiftTitle(main.title, size: 40, maxLines: 2),
                ),
              ],
            ),
          ),
          // Lot principal : description et équivalent sous l'écrin (le nom
          // est déjà posé sur la photo).
          if (main.description != null && main.description!.isNotEmpty) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              main.description!,
              style: ArenaTypography.bodySmall.copyWith(
                color: ArenaColors.pearl,
                height: 1.35,
              ),
            ),
          ],
          if (main.allowsCashAlternative) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: _GlassPill(
                label: l10n.giftCashAlternative(
                  '${_money(main.cashAlternative!)} $currency',
                ),
                color: ArenaColors.statusOk,
                maxLines: 2,
              ),
            ),
          ],
          for (final g in gifts)
            if (g.rank != main.rank) ...[
              const SizedBox(height: ArenaSpacing.sm),
              _GiftLine(gift: g, currency: currency),
            ],
          if (c.sponsorName != null || c.sponsorLogoUrl != null) ...[
            const SizedBox(height: ArenaSpacing.md),
            SponsorLine(competition: c),
          ],
        ],
      ),
    );
  }
}

/// Ligne de verre d'un lot secondaire : petit écrin, rang, nom chromé,
/// description et équivalent argent.
class _GiftLine extends StatelessWidget {
  const _GiftLine({required this.gift, required this.currency});

  final CompetitionGift gift;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final g = gift;
    return ArenaSurface(
      padding: const EdgeInsets.all(ArenaSpacing.md),
      radius: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GiftPhoto(url: g.photoUrl, size: 60, rank: g.rank),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${prizeRankEmoji(g.rank - 1)} '
                  '${l10n.giftPrizeForRank(prizeRankLabel(g.rank - 1)).toUpperCase()}',
                  style: ArenaText.monoSmall.copyWith(
                    color: _gold,
                    letterSpacing: 0.8,
                  ),
                ),
                ArenaChromeText(
                  g.title.toUpperCase(),
                  style: ArenaText.section.copyWith(fontSize: 20),
                  maxLines: 2,
                ),
                if (g.description != null && g.description!.isNotEmpty)
                  Text(
                    g.description!,
                    style: ArenaTypography.bodySmall
                        .copyWith(color: ArenaColors.pearl),
                  ),
                if (g.allowsCashAlternative) ...[
                  const SizedBox(height: 6),
                  _GlassPill(
                    label: l10n.giftCashAlternative(
                      '${_money(g.cashAlternative!)} $currency',
                    ),
                    color: ArenaColors.statusOk,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
