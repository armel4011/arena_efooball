part of 'competition_detail_page.dart';

/// Affiche de la compétition : visuel du jeu fondu vers le noir, nom géant
/// chromé, `{JEU} · {dates}` puis badges statut (même vocabulaire que la liste)
/// et remplissage.
class _PremiumBanner extends StatelessWidget {
  const _PremiumBanner({required this.competition, this.tall = false});

  final Competition competition;

  /// Affiche plein format (vue non inscrit) ou bandeau compact (onglets).
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final dates = _formatDateRange(c.startDate, c.endDate);
    final caption = '${c.game.label.toUpperCase()} · $dates';

    return Stack(
      children: [
        Positioned.fill(
          child: ArenaVisual(
            asset: _visualFor(c.game),
            veil: ArenaVeil.bottom,
            alignment: Alignment.centerRight,
          ),
        ),
        Container(
          width: double.infinity,
          constraints: BoxConstraints(minHeight: tall ? 280 : 148),
          alignment: Alignment.bottomLeft,
          padding: const EdgeInsets.fromLTRB(
            ArenaSpacing.lg,
            ArenaSpacing.md,
            ArenaSpacing.lg,
            ArenaSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tall) ...[
                ArenaChevrons(color: _accentFor(c.game), size: 22),
                const SizedBox(height: ArenaSpacing.xs),
              ],
              ArenaChromeText(
                c.name.toUpperCase(),
                style: ArenaText.display.copyWith(fontSize: tall ? 52 : 36),
                maxLines: tall ? 4 : 2,
              ),
              const SizedBox(height: 6),
              Text(
                caption,
                style: ArenaText.monoSmall.copyWith(
                  color: ArenaColors.bone,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Pill(
                    label: competitionStatusLabel(c.status, l10n),
                    accent: competitionStatusColor(c.status),
                  ),
                  _Pill(
                    label: '${c.currentPlayers}/${c.maxPlayers}',
                    accent: _accentFor(c.game),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _visualFor(GameType g) => switch (g) {
        GameType.efootball => ArenaVisuals.football,
        GameType.draughts => ArenaVisuals.draughts,
        GameType.eaSportsFc => ArenaVisuals.mobileFc,
        GameType.dreamLeague => ArenaVisuals.dreamLeague,
        GameType.chess => ArenaVisuals.chess,
      };

  static Color _accentFor(GameType g) => switch (g) {
        GameType.efootball => ArenaColors.gameEfoot,
        GameType.draughts => ArenaColors.gameDraughts,
        GameType.eaSportsFc => ArenaColors.gameFc,
        GameType.dreamLeague => ArenaColors.gameDream,
        GameType.chess => ArenaColors.gameChess,
      };

  static String _formatDateRange(DateTime start, DateTime? end) {
    final s = DateFormat('d MMM y', 'fr').format(start.toLocal());
    if (end == null) return s;
    final e = DateFormat('d MMM y', 'fr').format(end.toLocal());
    return '$s — $e';
  }
}

/// Pastille (statut / remplissage) : verre teinté, texte clair — lisible même
/// posée sur l'affiche.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        gradient: ArenaUltra.tint(accent),
        border: Border.all(color: accent),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
      ),
      child: Text(label, style: ArenaText.h3.copyWith(fontSize: 11)),
    );
  }
}

/// Vue affichée quand le joueur n'est pas inscrit. Reproduit la maquette
/// #11 jusqu'au CTA bottom : banner premium + badges + récap prize/
/// gratuit + bloc parrainage si quota + bouton `S'INSCRIRE` collé en
/// bas (mode payant : montant + devise ; mode gratuit : "gratuitement").
class _GatedDetailView extends ConsumerWidget {
  const _GatedDetailView({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final isFree = c.isFree;
    final accent = isFree ? ArenaColors.statusOk : ArenaColors.tierGoldWarm;
    final canRegister = c.canRegister;
    final ctaLabel = isFree
        ? l10n.compDetailCtaRegisterFree
        : '${l10n.compDetailCtaRegisterPaidPrefix}'
            '${_money(c.registrationFee)} ${c.registrationCurrency}';

    return SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _PremiumBanner(competition: c, tall: true),
                const SizedBox(height: ArenaSpacing.sm),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                  ),
                  child: _StatStrip(competition: c),
                ),
                const SizedBox(height: ArenaSpacing.md),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                  ),
                  child: _GatedPrizeCard(competition: c, accent: accent),
                ),
                if (c.referralQuota > 0) ...[
                  const SizedBox(height: ArenaSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: ArenaSpacing.lg,
                    ),
                    child: ReferralProgressCard(
                      competitionId: c.id,
                      referralQuota: c.referralQuota,
                    ),
                  ),
                ],
                const SizedBox(height: ArenaSpacing.lg),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                  ),
                  child: Text(
                    l10n.compDetailGatedLockNotice,
                    textAlign: TextAlign.center,
                    style: ArenaText.bodyMuted,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.xl),
              ],
            ),
          ),
          // CTA collé en bas, comme la maquette `m-btn m-btn-primary
          // margin-top: auto`.
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ArenaSpacing.lg,
              ArenaSpacing.sm,
              ArenaSpacing.lg,
              ArenaSpacing.md,
            ),
            child: ArenaButton(
              label: canRegister ? ctaLabel : l10n.compDetailRegistrationsClosed,
              variant: canRegister
                  ? ArenaButtonVariant.primary
                  : ArenaButtonVariant.secondary,
              size: ArenaButtonSize.large,
              fullWidth: true,
              // Le contrôle d'installation (jeux externes) est désormais
              // affiché AU-DESSUS du checkout (RegistrationConfirmPage), pas ici.
              onPressed: canRegister
                  ? () => context.push(
                        UserRoutes.registrationConfirmPath(c.id),
                        extra: _confirmArgsFor(c, l10n),
                      )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  static RegistrationConfirmArgs _confirmArgsFor(
    Competition c,
    AppLocalizations l10n,
  ) {
    final dateLabel =
        DateFormat('d MMM yyyy · HH:mm', 'fr').format(c.startDate.toLocal());
    return RegistrationConfirmArgs(
      competitionName: c.name,
      game: c.game,
      gameLabel: c.game.label,
      gameEmoji: _gameEmoji(c.game),
      dateLabel: dateLabel,
      formatLabel: _formatLabel(c.format, l10n),
      entryFeeXaf: c.registrationFee.round(),
      totalPrizeXaf: c.prizePoolLocal.round(),
      prizeDistribution: c.prizeDistribution,
      prizeGifts: c.prizeGifts,
      androidStoreUrl: c.androidStoreUrl,
      iosStoreUrl: c.iosStoreUrl,
      currency: c.registrationCurrency,
    );
  }

  static String _money(double v) =>
      NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');
}

/// Card "À gagner" / "Inscription libre" affichée dans la vue gated.
/// Mode payant : ShaderMask gold sur le montant en bigNumber. Mode
/// gratuit : "GRATUIT" en vert (statusOk).
class _GatedPrizeCard extends StatelessWidget {
  const _GatedPrizeCard({required this.competition, required this.accent});

  final Competition competition;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final isFree = c.isFree;
    final prize = isFree
        ? l10n.compDetailPrizeFree
        : '${_money(c.prizePoolLocal)} '
            '${c.prizePoolCurrency ?? c.registrationCurrency}';

    final places = [
      for (final (i, v) in c.prizeDistribution.take(3).indexed)
        if (v > 0) (rank: i + 1, amount: v),
    ];
    final currency = c.prizePoolCurrency ?? c.registrationCurrency;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.hasGifts) ...[
          GiftPrizesPanel(competition: c),
          const SizedBox(height: ArenaSpacing.lg),
        ],
        ArenaSurface(
          accent: accent,
          child: Column(
            children: [
              Text(
                isFree
                    ? l10n.compDetailPrizeFreeLabel
                    : l10n.compDetailPrizeToWinLabel,
                textAlign: TextAlign.center,
                style: ArenaText.section,
              ),
              const SizedBox(height: 4),
              ArenaBigValue(prize, color: accent, size: 60, center: true),
            ],
          ),
        ),
        if (places.isNotEmpty) ...[
          const SizedBox(height: ArenaSpacing.lg),
          ArenaSectionTitle(l10n.regConfirmPrizeDistribution, color: accent),
          const SizedBox(height: ArenaSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Ordre podium : 2ᵉ, 1ᵉʳ, 3ᵉ.
              for (final r in const [2, 1, 3])
                for (final p in places.where((p) => p.rank == r))
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _PrizeStep(
                        rank: p.rank,
                        amount: _formatMoney(p.amount),
                        currency: currency,
                      ),
                    ),
                  ),
            ],
          ),
        ],
      ],
    );
  }

  static String _money(double v) =>
      NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');
}

Color _medalColor(int rank) => switch (rank) {
      1 => ArenaColors.gold,
      2 => ArenaColors.silver,
      _ => ArenaColors.tierBronze,
    };

/// Marche du podium des gains (vue non inscrit).
class _PrizeStep extends StatelessWidget {
  const _PrizeStep({
    required this.rank,
    required this.amount,
    required this.currency,
  });

  final int rank;
  final String amount;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final medal = _medalColor(rank);
    return ArenaSurface(
      accent: medal,
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.sm,
        vertical: ArenaSpacing.sm,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: switch (rank) { 1 => 132.0, 2 => 104.0, _ => 84.0 },
          minWidth: double.infinity,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '$rank',
              style: ArenaText.display.copyWith(
                fontSize: rank == 1 ? 50 : 36,
                color: medal,
              ),
            ),
            Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(amount, style: ArenaText.h1),
                ),
                Text(currency, style: ArenaText.monoSmall),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bandeau de chiffres clés : joueurs, frais d'inscription, démarrage.
class _StatStrip extends StatelessWidget {
  const _StatStrip({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final free = c.registrationFee == 0;
    final stats = <(String, String)>[
      (
        '${c.currentPlayers}/${c.maxPlayers}',
        l10n.compDetailInfoCapacitySuffix.trim(),
      ),
      (
        free
            ? l10n.compDetailInfoFeeFree
            : '${_formatMoney(c.registrationFee)} ${c.registrationCurrency}',
        l10n.compDetailInfoFeeLabel,
      ),
    ];
    return ArenaSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.sm,
        vertical: ArenaSpacing.md,
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (final (i, (value, label)) in stats.indexed) ...[
                if (i > 0) const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(value, style: ArenaText.h1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: ArenaText.bodyMuted.copyWith(height: 1.2),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            '${l10n.compDetailInfoStartLabel} · '
            '${formatRelativeDate(c.startDate)}',
            textAlign: TextAlign.center,
            style: ArenaText.h3,
          ),
        ],
      ),
    );
  }
}
