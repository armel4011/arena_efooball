import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Widgets joueur des compétitions récompensées par un **lot physique** :
/// photo du lot principal mise en avant, description discrète à côté,
/// autres places en pastilles, sponsor « offert par ».

String _money(double v) =>
    NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');

/// Photo d'un lot (ou pictogramme cadeau si l'admin n'en a pas mis).
class GiftPhoto extends StatelessWidget {
  const GiftPhoto({required this.url, required this.size, super.key});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Center(
      child: Text('🎁', style: TextStyle(fontSize: size * 0.42)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(ArenaRadius.lg),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: ArenaColors.graphite,
          border: Border.all(
            color: ArenaColors.tierGoldWarm.withValues(alpha: 0.5),
          ),
          borderRadius: BorderRadius.circular(ArenaRadius.lg),
        ),
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

/// « Offert par » + logo + nom du sponsor (rien si aucun sponsor).
class SponsorLine extends StatelessWidget {
  const SponsorLine({required this.competition, super.key});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final name = competition.sponsorName;
    final logo = competition.sponsorLogoUrl;
    if ((name == null || name.isEmpty) && logo == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.giftOfferedBy,
          style: ArenaText.monoSmall.copyWith(color: ArenaColors.silver),
        ),
        const SizedBox(width: 6),
        if (logo != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(ArenaRadius.sm),
            child: CachedNetworkImage(
              imageUrl: logo,
              height: 22,
              fit: BoxFit.contain,
              errorWidget: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (name != null && name.isNotEmpty)
          Flexible(
            child: Text(
              name,
              overflow: TextOverflow.ellipsis,
              style: ArenaText.monoSmall.copyWith(
                color: ArenaColors.bone,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}

/// Bloc récompense de la carte de liste quand la compétition offre un lot :
/// photo du lot principal + nom et description discrète à côté, puis les
/// autres récompenses (lots / argent) et le sponsor.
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
            GiftPhoto(url: main.photoUrl, size: 104),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${prizeRankEmoji(main.rank - 1)} '
                    '${l10n.giftPrizeForRank(prizeRankLabel(main.rank - 1))}',
                    style: ArenaText.monoSmall.copyWith(
                      color: accent,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    main.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: ArenaText.h2.copyWith(color: ArenaColors.bone),
                  ),
                  if (main.description != null &&
                      main.description!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      main.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ArenaTypography.bodySmall
                          .copyWith(color: ArenaColors.silver),
                    ),
                  ],
                  if (main.allowsCashAlternative) ...[
                    const SizedBox(height: 4),
                    Text(
                      l10n.giftCashAlternative(
                        '${_money(main.cashAlternative!)} $currency',
                      ),
                      style: ArenaText.monoSmall
                          .copyWith(color: ArenaColors.silver),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (others.isNotEmpty || c.prizePoolLocal > 0) ...[
          const SizedBox(height: ArenaSpacing.sm),
          Wrap(
            spacing: ArenaSpacing.xs,
            runSpacing: ArenaSpacing.xs,
            children: [
              for (final g in others)
                _Pill('${prizeRankEmoji(g.rank - 1)} ${g.title}', accent),
              if (c.prizePoolLocal > 0)
                _Pill(
                  '💰 ${l10n.giftPlusCash('${_money(c.prizePoolLocal)} $currency')}',
                  ArenaColors.statusOk,
                ),
            ],
          ),
        ],
        if (c.sponsorName != null || c.sponsorLogoUrl != null) ...[
          const SizedBox(height: ArenaSpacing.sm),
          SponsorLine(competition: c),
        ],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ArenaText.monoSmall.copyWith(color: ArenaColors.bone),
      ),
    );
  }
}

/// Onglet Infos du détail : grande photo du lot principal, puis chaque lot
/// (rang, nom, description, équivalent argent éventuel) et le sponsor.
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
      accent: ArenaColors.tierGoldWarm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('🎁 ${l10n.giftPrizesTitle}', style: ArenaText.section),
          const SizedBox(height: ArenaSpacing.sm),
          if (main.photoUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(ArenaRadius.lg),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: CachedNetworkImage(
                  imageUrl: main.photoUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          for (final g in gifts) ...[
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

class _GiftLine extends StatelessWidget {
  const _GiftLine({required this.gift, required this.currency});

  final CompetitionGift gift;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final g = gift;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (g.rank != 1 && g.photoUrl != null) ...[
          GiftPhoto(url: g.photoUrl, size: 56),
          const SizedBox(width: ArenaSpacing.sm),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${prizeRankEmoji(g.rank - 1)} '
                '${l10n.giftPrizeForRank(prizeRankLabel(g.rank - 1))}',
                style: ArenaText.monoSmall
                    .copyWith(color: ArenaColors.tierGoldWarm),
              ),
              Text(g.title, style: ArenaText.h3),
              if (g.description != null && g.description!.isNotEmpty)
                Text(
                  g.description!,
                  style: ArenaTypography.bodySmall
                      .copyWith(color: ArenaColors.silver),
                ),
              if (g.allowsCashAlternative)
                Text(
                  l10n.giftCashAlternative(
                    '${_money(g.cashAlternative!)} $currency',
                  ),
                  style:
                      ArenaText.monoSmall.copyWith(color: ArenaColors.silver),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
