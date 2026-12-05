part of 'registration_confirm_page.dart';

/// Titre display tout en haut du checkout — reproduit le `m-text-display`
/// de la maquette avec un accent italic ice-cyan sur la fin de phrase
/// ("Confirme ton inscription.") pour donner du caractère.
class _DisplayTitle extends StatelessWidget {
  const _DisplayTitle();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Text.rich(
      TextSpan(
        style: ArenaText.display.copyWith(fontSize: 44),
        children: [
          TextSpan(text: l10n.regConfirmDisplayTitleStart),
          TextSpan(
            text: l10n.regConfirmDisplayTitleAccent,
            style: ArenaText.serifAccent.copyWith(
              color: ArenaColors.iceCyan,
              fontSize: 32,
            ),
          ),
        ],
      ),
    );
  }
}

/// Billet de la compétition : affiche du jeu, ligne de découpe, détail du
/// paiement (si payante) puis répartition complète des gains.
class _Ticket extends StatelessWidget {
  const _Ticket({
    required this.game,
    required this.name,
    required this.gameLabel,
    required this.gameEmoji,
    required this.dateLabel,
    required this.formatLabel,
    required this.entryFeeXaf,
    required this.currency,
    required this.totalPrizeXaf,
    required this.prizeDistribution,
    required this.prizeGifts,
  });

  final GameType? game;
  final String name;
  final String gameLabel;
  final String gameEmoji;
  final String dateLabel;
  final String formatLabel;
  final int entryFeeXaf;
  final String currency;
  final int totalPrizeXaf;
  final List<int> prizeDistribution;
  final List<CompetitionGift> prizeGifts;

  String get _visual => switch (game) {
        GameType.efootball => ArenaVisuals.football,
        GameType.draughts => ArenaVisuals.draughts,
        GameType.eaSportsFc => ArenaVisuals.mobileFc,
        GameType.dreamLeague => ArenaVisuals.dreamLeague,
        GameType.chess => ArenaVisuals.chess,
        null => ArenaVisuals.trophy,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isFree = entryFeeXaf == 0;
    return ArenaSurface(
      padding: EdgeInsets.zero,
      radius: 26,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Positioned.fill(
                child: ArenaVisual(
                  asset: _visual,
                  veil: ArenaVeil.bottom, opaque: true,
                  alignment: Alignment.centerRight,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(ArenaSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Pill(
                      label: isFree
                          ? l10n.regConfirmPillFree
                          : l10n.regConfirmPillPaid,
                      accent: isFree
                          ? ArenaColors.statusOk
                          : ArenaColors.tierGoldWarm,
                    ),
                    const SizedBox(height: 92),
                    ArenaChromeText(
                      name.toUpperCase(),
                      style: ArenaText.display.copyWith(fontSize: 46),
                      maxLines: 3,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$gameEmoji  $gameLabel  ·  $formatLabel',
                      style: ArenaText.body,
                    ),
                    const SizedBox(height: 2),
                    Text('🗓  $dateLabel', style: ArenaText.body),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(
            height: 24,
            child: CustomPaint(painter: _TearPainter()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ArenaSpacing.lg,
              ArenaSpacing.xs,
              ArenaSpacing.lg,
              ArenaSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isFree) ...[
                  _PaymentBreakdown(entryFeeXaf: entryFeeXaf, currency: currency),
                  const SizedBox(height: ArenaSpacing.lg),
                ],
                ArenaSectionTitle(
                  l10n.regConfirmPrizeDistribution,
                  color: ArenaColors.statusOk,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                _PrizeDistribution(
                  totalXaf: totalPrizeXaf,
                  currency: currency,
                  distribution: prizeDistribution,
                  gifts: prizeGifts,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligne de découpe du billet : pointillés et deux encoches.
class _TearPainter extends CustomPainter {
  const _TearPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final notch = Paint()..color = ArenaColors.void_;
    final y = size.height / 2;
    canvas
      ..drawCircle(Offset(0, y), 12, notch)
      ..drawCircle(Offset(size.width, y), 12, notch);
    final dash = Paint()
      ..color = ArenaColors.silver.withValues(alpha: 0.5)
      ..strokeWidth = 1.5;
    for (var x = 22.0; x < size.width - 22; x += 12) {
      canvas.drawLine(Offset(x, y), Offset(x + 7, y), dash);
    }
  }

  @override
  bool shouldRepaint(_TearPainter old) => false;
}

/// Pastille `GRATUIT` / `PAYANTE` posée sur l'affiche.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        gradient: ArenaUltra.button(accent),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
      ),
      child: Text(
        label,
        style: ArenaText.h3.copyWith(fontSize: 11, color: ArenaColors.void_),
      ),
    );
  }
}

class _PaymentBreakdown extends StatelessWidget {
  const _PaymentBreakdown({
    required this.entryFeeXaf,
    required this.currency,
  });

  final int entryFeeXaf;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final total = '${_formatXaf(entryFeeXaf)} $currency';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaFactRow(label: l10n.regConfirmBreakdownFee, value: total),
        ArenaFactRow(
          label: l10n.regConfirmBreakdownService,
          value: l10n.regConfirmBreakdownServiceIncluded,
          valueColor: ArenaColors.statusOk,
        ),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                l10n.regConfirmBreakdownTotal,
                style: ArenaText.section,
              ),
            ),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              flex: 3,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: ArenaChromeText(
                  total,
                  style: ArenaText.display.copyWith(fontSize: 44),
                  color: ArenaColors.signalBlue,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Répartition des gains — total en `bigNumber` vert au centre, puis
/// **tous** les rangs récompensés affichés dans une grille de cards
/// (3 colonnes, multi-lignes si > 3). Reproduit la maquette `m-row gap:
/// 6px` + `m-card flex:1 align-items:center` mais wrap automatiquement
/// pour supporter les compétitions à 8 / 16 / 32 / 64 rangs (max
/// `kMaxRewardedRanks` configurable côté admin).
///
/// Palette : podium (tierGoldWarm / silver / hotCoral) sur les 3
/// premiers, puis pearl pour le reste — distingue visuellement le
/// podium sans saturer les rangs de fond de classement.
class _PrizeDistribution extends StatelessWidget {
  const _PrizeDistribution({
    required this.totalXaf,
    required this.currency,
    required this.distribution,
    this.gifts = const [],
  });

  final int totalXaf;
  final String currency;

  /// Lots physiques : la carte du rang affiche le lot au lieu du montant.
  final List<CompetitionGift> gifts;

  CompetitionGift? _giftFor(int rank) {
    for (final g in gifts) {
      if (g.rank == rank) return g;
    }
    return null;
  }

  /// Montants de gain par rang (en monnaie locale), fournis par la
  /// compétition. Toutes les places configurées par l'admin sont
  /// affichées, y compris celles à 0.
  final List<int> distribution;

  /// Couleur dédiée par rang. Les 3 premiers ont leur métal dédié,
  /// les suivants utilisent `pearl` (texte secondaire premium).
  static Color _colorForRank(int position) {
    switch (position) {
      case 0:
        return ArenaColors.tierGoldWarm;
      case 1:
        return ArenaColors.silver;
      case 2:
        return ArenaColors.hotCoral;
      default:
        return ArenaColors.pearl;
    }
  }

  // Layout : 3 colonnes fixes, peu importe le nombre de rangs. Le
  // LayoutBuilder calcule la largeur exacte de chaque card pour
  // respecter le spacing 6 px entre colonnes — évite le débordement
  // horizontal qu'aurait un Row avec >3 enfants.
  static const _columns = 3;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    var ranks = distribution.length > kMaxRewardedRanks
        ? kMaxRewardedRanks
        : distribution.length;
    for (final g in gifts) {
      if (g.rank > ranks && g.rank <= kMaxRewardedRanks) ranks = g.rank;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (totalXaf > 0 || gifts.isEmpty)
          ArenaBigValue(
            '${_formatXaf(totalXaf)} $currency',
            color: ArenaColors.statusOk,
            size: 44,
            center: true,
          )
        else
          Text(
            '🎁 ${l10n.giftPrizesTitle}',
            textAlign: TextAlign.center,
            style: ArenaText.h1.copyWith(color: ArenaColors.tierGoldWarm),
          ),
        const SizedBox(height: 2),
        Text(
          ranks <= 1
              ? l10n.regConfirmRanksRewardedSingle
              : '$ranks${l10n.regConfirmRanksRewardedPluralSuffix}',
          textAlign: TextAlign.center,
          style: ArenaText.bodyMuted,
        ),
        const SizedBox(height: ArenaSpacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth =
                (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
            return Wrap(
              spacing: _gap,
              runSpacing: _gap,
              children: [
                for (var i = 0; i < ranks; i++)
                  SizedBox(
                    width: cardWidth,
                    child: _RankCard(
                      emoji: prizeRankEmoji(i),
                      rankNumber: i + 1,
                      amount: i < distribution.length ? distribution[i] : 0,
                      gift: _giftFor(i + 1),
                      color: _colorForRank(i),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Mini carte par rang : emoji, rang (à partir du 4ᵉ, l'emoji ne le distingue
/// plus) et montant, réduit plutôt que coupé.
class _RankCard extends StatelessWidget {
  const _RankCard({
    required this.emoji,
    required this.rankNumber,
    required this.amount,
    required this.color,
    this.gift,
  });

  final String emoji;
  final int rankNumber;
  final int amount;
  final Color color;

  /// Lot physique du rang : remplace le montant.
  final CompetitionGift? gift;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      accent: color,
      radius: ArenaRadius.lg,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            if (rankNumber > 3)
              Text(
                prizeRankLabel(rankNumber - 1),
                style: ArenaText.mono.copyWith(color: color),
              ),
            const SizedBox(height: 2),
            if (gift != null)
              Text(
                '🎁 ${gift!.title}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: ArenaText.h3.copyWith(fontSize: 13),
              )
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _formatXaf(amount),
                  style: ArenaText.h1.copyWith(fontSize: 26),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AckTile extends StatelessWidget {
  const _AckTile({required this.checked, required this.onChanged});
  final bool checked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaSurface(
      onTap: () => onChanged(!checked),
      accent: checked ? ArenaColors.signalBlue : null,
      padding: const EdgeInsets.all(ArenaSpacing.sm),
      child: Row(
        children: [
          Checkbox(value: checked, onChanged: (v) => onChanged(v ?? false)),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: Text(
              l10n.regConfirmAckLabel,
              style: ArenaText.body.copyWith(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatXaf(int amount) {
  final s = amount.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return buf.toString();
}

/// 2 boutons stores (Item 1 prompt 2026-05-19). Affichés en Row quand
/// les 2 sont présents, l'un en dessous de l'autre sinon.
class _StoreButtons extends StatelessWidget {
  const _StoreButtons({this.androidUrl, this.iosUrl});

  final String? androidUrl;
  final String? iosUrl;

  Future<void> _open(BuildContext context, String url) async {
    final uri = safeExternalUri(url, allowed: kStoreSchemes);
    final ok = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.regConfirmStoreLinkError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasAndroid = androidUrl != null && androidUrl!.isNotEmpty;
    final hasIos = iosUrl != null && iosUrl!.isNotEmpty;
    if (!hasAndroid && !hasIos) return const SizedBox.shrink();

    final androidBtn = hasAndroid
        ? ArenaButton(
            label: l10n.regConfirmPlayStore,
            icon: Icons.android,
            fullWidth: true,
            variant: ArenaButtonVariant.secondary,
            onPressed: () => _open(context, androidUrl!),
          )
        : null;
    final iosBtn = hasIos
        ? ArenaButton(
            label: l10n.regConfirmAppStore,
            icon: Icons.apple,
            fullWidth: true,
            variant: ArenaButtonVariant.secondary,
            onPressed: () => _open(context, iosUrl!),
          )
        : null;

    if (hasAndroid && hasIos) {
      return Row(
        children: [
          Expanded(child: androidBtn!),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(child: iosBtn!),
        ],
      );
    }
    return androidBtn ?? iosBtn!;
  }
}
