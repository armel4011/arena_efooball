part of 'competition_detail_page.dart';

/// Body principal — joueur inscrit. Banner premium + badges + TabBar 4
/// onglets `INFOS / PARTICIP. / {BRACKET|POULES} / CLASSEMENT`.
class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DefaultTabController(
      length: 6,
      // L'onglet par défaut reste Infos ; ScrollableTab car 6 onglets.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PremiumBanner(competition: competition),
          const SizedBox(height: ArenaSpacing.sm),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: ArenaText.button,
            unselectedLabelStyle: ArenaText.button,
            tabs: [
              Tab(text: l10n.compDetailTabInfos),
              Tab(text: l10n.compDetailTabParticipants),
              // L'onglet 2 montre le bracket pour une élimination directe,
              // mais le classement des poules pour groups_then_knockout
              // et round_robin — d'où le label dynamique.
              Tab(
                text:
                    competition.format == TournamentFormat.singleElimination
                        ? l10n.compDetailTabBracket
                        : l10n.compDetailTabGroups,
              ),
              // « Prochain match » — juste à côté de Bracket : les matchs
              // actifs du joueur DANS cette compétition.
              Tab(text: l10n.compDetailTabNextMatch),
              // « Calendrier » — le planning COMPLET (tous joueurs, tous
              // formats), là où « Prochain match » ne montre que les siens.
              Tab(text: l10n.compDetailTabCalendar),
              Tab(text: l10n.compDetailTabRanking),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _InfosTab(competition: competition),
                _ParticipantsTab(competition: competition),
                // Fix item 5 (2026-05-19) : `isBracket` est true pour
                // groups_then_knockout aussi → la GroupStandingsPage
                // n'était jamais affichée. On switch maintenant sur le
                // format exact : seul single_elimination → BracketView.
                if (competition.format == TournamentFormat.singleElimination)
                  BracketView(competitionId: competition.id)
                else
                  GroupStandingsPage(competitionId: competition.id),
                UpcomingMatchesList(competitionId: competition.id),
                CompetitionScheduleView(competitionId: competition.id),
                _RankingTab(competition: competition),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Onglet INFOS — rows clé/valeur premium avec emoji marker. Reproduit
/// la maquette : 💰 Prize pool / 🎮 Format / 📅 Démarrage / 🏟 Capacité,
/// chacun sur une ligne séparée par une fine border 6 %.
class _InfosTab extends StatelessWidget {
  const _InfosTab({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final dateLabel = formatRelativeDate(c.startDate);
    final prizeLabel = c.prizePoolLocal > 0
        ? '${_money(c.prizePoolLocal)} '
            '${c.prizePoolCurrency ?? c.registrationCurrency}'
        : l10n.compDetailInfoPrizeNone;
    final feeLabel = c.registrationFee == 0
        ? l10n.compDetailInfoFeeFree
        : '${_money(c.registrationFee)} ${c.registrationCurrency}';
    final hasDescription =
        c.description != null && c.description!.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(ArenaSpacing.lg),
      children: [
        if (c.hasGifts) ...[
          GiftPrizesPanel(competition: c),
          const SizedBox(height: ArenaSpacing.md),
        ],
        if (c.prizePoolLocal > 0)
          ArenaSurface(
            accent: ArenaColors.tierGoldWarm,
            image: ArenaVisuals.trophy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💰 ${l10n.compDetailInfoPrizeLabel}',
                  style: ArenaText.section,
                ),
                ArenaBigValue(
                  prizeLabel,
                  color: ArenaColors.tierGoldWarm,
                  size: 56,
                ),
              ],
            ),
          ),
        const SizedBox(height: ArenaSpacing.md),
        ArenaRowGroup(
          children: [
            if (c.prizePoolLocal <= 0 && !c.hasGifts)
              _InfoRow(
                emoji: '💰',
                label: l10n.compDetailInfoPrizeLabel,
                value: prizeLabel,
                mono: true,
              ),
            _InfoRow(
              emoji: '💸',
              label: l10n.compDetailInfoFeeLabel,
              value: feeLabel,
              valueColor: c.registrationFee == 0 ? ArenaColors.statusOk : null,
              mono: c.registrationFee != 0,
            ),
            _InfoRow(
              emoji: '🎮',
              label: l10n.compDetailInfoFormatLabel,
              value: _formatLabel(c.format, l10n),
            ),
            _InfoRow(
              emoji: '📅',
              label: l10n.compDetailInfoStartLabel,
              value: dateLabel,
            ),
            _InfoRow(
              emoji: '🏟',
              label: l10n.compDetailInfoCapacityLabel,
              value: '${c.currentPlayers}/${c.maxPlayers}'
                  '${l10n.compDetailInfoCapacitySuffix}',
            ),
          ],
        ),
        if (hasDescription) ...[
          const SizedBox(height: ArenaSpacing.lg),
          ArenaSectionTitle(l10n.compDetailDescriptionHeader),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            c.description!.trim(),
            style: ArenaText.body.copyWith(fontSize: 13),
          ),
        ],
      ],
    );
  }

  static String _money(double v) =>
      NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');
}

/// Une ligne clé/valeur du tab INFOS : emoji, libellé, valeur en gras.
class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.emoji,
    required this.label,
    required this.value,
    this.valueColor,
    this.mono = false,
  });

  final String emoji;
  final String label;
  final String value;
  final Color? valueColor;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: ArenaText.bodyMuted,
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: (mono ? ArenaText.mono : ArenaText.body).copyWith(
                color: valueColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }
}

/// Onglet PARTICIPANTS — liste des joueurs inscrits, joints à leur profil
/// public (confirmés en tête). Tap → profil public du joueur. Lecture
/// seule, invalidation au pull-to-refresh (même posture que le classement).
class _ParticipantsTab extends ConsumerWidget {
  const _ParticipantsTab({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(competitionParticipantsProvider(competition.id));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        description: e.toString(),
        onRetry: () =>
            ref.invalidate(competitionParticipantsProvider(competition.id)),
      ),
      data: (participants) {
        if (participants.isEmpty) {
          return EmptyState(
            icon: Icons.people_outline,
            title: l10n.compDetailParticipantsTitle,
            description: l10n.compDetailParticipantsDesc,
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(competitionParticipantsProvider(competition.id));
            await ref
                .read(competitionParticipantsProvider(competition.id).future);
          },
          child: ListView.separated(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            itemCount: participants.length,
            separatorBuilder: (_, __) =>
                const SizedBox(height: ArenaSpacing.xs),
            itemBuilder: (_, i) =>
                _ParticipantRow(participant: participants[i]),
          ),
        );
      },
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({required this.participant});

  final CompetitionParticipant participant;

  @override
  Widget build(BuildContext context) {
    final name = participant.username;
    final hasProfile = name.isNotEmpty && name != '—';
    final initials = hasProfile ? name.substring(0, 1).toUpperCase() : '?';

    return ArenaSurface(
      // Phase 13 — tap → profil public du joueur.
      onTap: hasProfile
          ? () => context.push(UserRoutes.publicProfilePath(name))
          : null,
      radius: ArenaRadius.lg,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Row(
        children: [
          ArenaAvatar(
            initials: initials,
            color: _avatarColorForSeed(name),
            size: ArenaAvatarSize.sm,
            imageUrl: participant.avatarUrl,
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: Text(
              name,
              style: ArenaText.h3.copyWith(fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Inscription non encore confirmée (paiement/validation en attente).
          if (!participant.isConfirmed)
            const Icon(
              Icons.schedule,
              size: 16,
              color: ArenaColors.silver,
            ),
        ],
      ),
    );
  }
}

/// Onglet CLASSEMENT — classement général final de la compétition.
/// Lecture seule : l'admin publie les rangs depuis la console, le
/// joueur voit ici le podium et, pour les rangs couverts par
/// `prize_distribution`, le gain associé.
class _RankingTab extends ConsumerWidget {
  const _RankingTab({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(competitionRankingProvider(competition.id));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(
        description: e.toString(),
        onRetry: () =>
            ref.invalidate(competitionRankingProvider(competition.id)),
      ),
      data: (entries) {
        if (entries.isEmpty) {
          return EmptyState(
            icon: Icons.emoji_events_outlined,
            title: l10n.compDetailRankingNoParticipantTitle,
            description: l10n.compDetailRankingNoParticipantDesc,
          );
        }
        if (!entries.any((e) => e.finalRank != null)) {
          return EmptyState(
            icon: Icons.emoji_events_outlined,
            title: l10n.compDetailRankingNotPublishedTitle,
            description: l10n.compDetailRankingNotPublishedDesc,
          );
        }
        // Top 3 → podium ; le reste (rangs 4+ et non classés) → liste.
        final ranked =
            entries.where((e) => e.finalRank != null).toList(growable: false);
        final podium = ranked.take(3).toList(growable: false);
        final rest = [
          ...ranked.skip(3),
          ...entries.where((e) => e.finalRank == null),
        ];
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(competitionRankingProvider(competition.id));
            await ref.read(competitionRankingProvider(competition.id).future);
          },
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              _RankingPodium(places: podium, competition: competition),
              if (rest.isNotEmpty) const SizedBox(height: ArenaSpacing.lg),
              for (final e in rest) ...[
                _RankingEntryRow(entry: e, competition: competition),
                const SizedBox(height: ArenaSpacing.xs),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _RankingEntryRow extends StatelessWidget {
  const _RankingEntryRow({required this.entry, required this.competition});

  final CompetitionRankingEntry entry;
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final rank = entry.finalRank;
    final dist = competition.prizeDistribution;
    final hasPrize =
        rank != null && rank >= 1 && rank <= dist.length && dist[rank - 1] > 0;
    // prize_distribution stocke directement les montants par rang.
    final prize = hasPrize ? dist[rank - 1] : null;
    final currency =
        competition.prizePoolCurrency ?? competition.registrationCurrency;
    final initials = entry.username.isNotEmpty
        ? entry.username.substring(0, 1).toUpperCase()
        : '?';

    return ArenaSurface(
      // Phase 13 — tap → /profile/u/<username> (profil public du joueur).
      onTap: entry.username.isEmpty
          ? null
          : () => context.push(UserRoutes.publicProfilePath(entry.username)),
      radius: ArenaRadius.lg,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              rank == null ? '—' : prizeRankEmoji(rank - 1),
              style: ArenaText.body.copyWith(fontSize: 18),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: ArenaSpacing.xs),
          ArenaAvatar(
            initials: initials,
            color: _avatarColorForSeed(entry.username),
            size: ArenaAvatarSize.sm,
            imageUrl: entry.avatarUrl,
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.username,
                  style: ArenaText.h3.copyWith(fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  rank == null
                      ? l10n.compDetailRankingUnranked
                      : '${prizeRankLabel(rank - 1)}'
                          '${l10n.compDetailRankingPlaceSuffix}',
                  style: ArenaText.bodyMuted,
                ),
              ],
            ),
          ),
          if (prize != null) ...[
            const SizedBox(width: ArenaSpacing.sm),
            Text(
              '${_formatMoney(prize)} $currency',
              style: ArenaText.statValue.copyWith(color: ArenaColors.statusOk),
            ),
          ] else if (rank != null && competition.giftForRank(rank) != null) ...[
            const SizedBox(width: ArenaSpacing.sm),
            Flexible(
              child: Text(
                '🎁 ${competition.giftForRank(rank)!.title}',
                overflow: TextOverflow.ellipsis,
                style: ArenaText.statValue
                    .copyWith(color: ArenaColors.tierGoldWarm),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Podium top-3 du classement final : 2ᵉ à gauche, 1ᵉʳ surélevé au centre,
/// 3ᵉ à droite. En tête de l'onglet Classement d'une compétition terminée.
class _RankingPodium extends StatelessWidget {
  const _RankingPodium({required this.places, required this.competition});

  /// Triés par `finalRank` croissant (1, 2, 3), au plus 3 entrées.
  final List<CompetitionRankingEntry> places;
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final first = places.isNotEmpty ? places[0] : null;
    final second = places.length > 1 ? places[1] : null;
    final third = places.length > 2 ? places[2] : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: second == null
              ? const SizedBox.shrink()
              : _PodiumPlace(
                  entry: second,
                  blockHeight: 72,
                  competition: competition,
                ),
        ),
        const SizedBox(width: ArenaSpacing.xs),
        Expanded(
          child: first == null
              ? const SizedBox.shrink()
              : _PodiumPlace(
                  entry: first,
                  blockHeight: 108,
                  competition: competition,
                ),
        ),
        const SizedBox(width: ArenaSpacing.xs),
        Expanded(
          child: third == null
              ? const SizedBox.shrink()
              : _PodiumPlace(
                  entry: third,
                  blockHeight: 52,
                  competition: competition,
                ),
        ),
      ],
    );
  }
}

class _PodiumPlace extends StatelessWidget {
  const _PodiumPlace({
    required this.entry,
    required this.blockHeight,
    required this.competition,
  });

  final CompetitionRankingEntry entry;
  final double blockHeight;
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final rank = entry.finalRank ?? 0;
    final dist = competition.prizeDistribution;
    final hasPrize =
        rank >= 1 && rank <= dist.length && dist[rank - 1] > 0;
    final prize = hasPrize ? dist[rank - 1] : null;
    final currency =
        competition.prizePoolCurrency ?? competition.registrationCurrency;
    final medal = _medalColor(rank);
    final initials = entry.username.isNotEmpty
        ? entry.username.substring(0, 1).toUpperCase()
        : '?';

    return InkWell(
      onTap: entry.username.isEmpty
          ? null
          : () => context.push(UserRoutes.publicProfilePath(entry.username)),
      borderRadius: BorderRadius.circular(ArenaRadius.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            prizeRankEmoji(rank - 1),
            style: const TextStyle(fontSize: 26),
          ),
          const SizedBox(height: 4),
          ArenaAvatar(
            initials: initials,
            color: _avatarColorForSeed(entry.username),
            size: rank == 1 ? ArenaAvatarSize.lg : ArenaAvatarSize.md,
            imageUrl: entry.avatarUrl,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            entry.username,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: ArenaText.h3,
          ),
          if (prize != null)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${_formatMoney(prize)} $currency',
                style: ArenaText.statValue.copyWith(
                  color: ArenaColors.statusOk,
                ),
              ),
            )
          else if (competition.giftForRank(rank) case final gift?)
            Text(
              '🎁 ${gift.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ArenaText.statValue.copyWith(
                color: ArenaColors.tierGoldWarm,
              ),
            ),
          const SizedBox(height: ArenaSpacing.xs),
          ArenaSurface(
            accent: medal,
            padding: EdgeInsets.zero,
            radius: ArenaRadius.lg,
            glow: rank == 1,
            child: SizedBox(
              height: blockHeight,
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$rank',
                  style: ArenaText.display.copyWith(color: medal),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

ArenaAvatarColor _avatarColorForSeed(String seed) {
  if (seed.isEmpty) return ArenaAvatarColor.blue;
  return ArenaAvatarColor
      .values[seed.codeUnitAt(0) % ArenaAvatarColor.values.length];
}

String _formatMoney(num v) =>
    NumberFormat.decimalPattern('fr').format(v).replaceAll(',', ' ');

String _gameEmoji(GameType g) => switch (g) {
      GameType.efootball => '⚽',
      GameType.draughts => '🔴',
      GameType.eaSportsFc => '🎮',
      GameType.dreamLeague => '🥅',
      GameType.chess => '♟️',
    };

String _formatLabel(TournamentFormat f, AppLocalizations l10n) => switch (f) {
      TournamentFormat.singleElimination => l10n.compDetailFormatSingleElim,
      TournamentFormat.groupsThenKnockout => l10n.compDetailFormatGroupsKnockout,
      TournamentFormat.roundRobin => l10n.compDetailFormatRoundRobin,
    };
