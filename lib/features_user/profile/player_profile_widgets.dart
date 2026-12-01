part of 'player_profile_page.dart';

/// Carte du joueur : photo plein cadre (ou disque géant de sa couleur),
/// palier, pseudo géant, « 🇨🇲 pays · Inscrit en … » et bilan chiffré.
/// Les boutons d'édition sont posés en surimpression, la page étant
/// embarquée dans MainLayout (sans AppBar).
class _Header extends StatelessWidget {
  const _Header({
    required this.profile,
    required this.wins,
    required this.stats,
  });

  final Profile profile;
  final int wins;

  /// Bilan affiché au pied de la carte.
  final Widget stats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = AvatarPalette.colorFromHex(profile.avatarColor);
    final tier = tierFor(wins);
    final photoUrl = profile.avatarUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    final country = _countryLabel(profile.countryCode);
    final joinedAt = _joinedLabel(profile.createdAt);

    return ArenaSurface(
      accent: color,
      glow: true,
      edgeWidth: 2,
      padding: EdgeInsets.zero,
      radius: 28,
      child: Stack(
        children: [
          if (hasPhoto)
            Positioned.fill(
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, ArenaColors.void_],
                    stops: [0.3, 0.78],
                  ),
                ),
                child: Image.network(
                  photoUrl,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  excludeFromSemantics: true,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _TierBadge(
                          label: _tierLabel(l10n, tier),
                          gradient: tier.gradient,
                        ),
                      ),
                    ),
                    UltraBarButton(
                      icon: Icons.edit_outlined,
                      tooltip: l10n.playerProfileEditTooltip,
                      onPressed: () => context.push(UserRoutes.profileEdit),
                    ),
                  ],
                ),
                SizedBox(
                  height: hasPhoto ? 190 : 176,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (!hasPhoto)
                        UltraDisc(
                          color: color,
                          name: profile.username,
                          size: 148,
                        ),
                      // Pastille « modifier l'avatar » — ouvre l'édition de
                      // profil (section couleur d'avatar).
                      Align(
                        alignment: const Alignment(0.62, 0.9),
                        child: UltraBarButton(
                          icon: Icons.camera_alt,
                          tooltip: l10n.playerProfileEditAvatarTooltip,
                          onPressed: () => context.push(UserRoutes.profileEdit),
                        ),
                      ),
                    ],
                  ),
                ),
                ArenaChromeText(
                  profile.username.toUpperCase(),
                  style: ArenaText.display.copyWith(height: 1),
                  textAlign: TextAlign.center,
                  fit: true,
                ),
                Text(
                  '$country · ${l10n.playerProfileJoinedPrefix} $joinedAt',
                  style: ArenaText.body.copyWith(color: ArenaColors.pearl),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: ArenaSpacing.md),
                stats,
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _countryLabel(String code) {
    // L'API stocke un ISO 2 ; on prefixe d'un emoji drapeau pour matcher
    // la maquette `🇨🇲 Cameroon`. Le label long n'est pas mappé en V1
    // (l'utilisateur le voit dans EditProfilePage de toute façon).
    if (code.length < 2) return '🌍 $code';
    final flag = String.fromCharCodes(
      code.toUpperCase().codeUnits.map((c) => 0x1F1E6 + (c - 0x41)),
    );
    return '$flag $code';
  }

  static String _joinedLabel(DateTime? at) {
    if (at == null) return '—';
    const months = [
      'janv.',
      'févr.',
      'mars',
      'avril',
      'mai',
      'juin',
      'juil.',
      'août',
      'sept.',
      'oct.',
      'nov.',
      'déc.',
    ];
    return '${months[at.month - 1]} ${at.year}';
  }
}

/// Traduit un [PlayerTier] en libellé localisé pour le badge.
String _tierLabel(AppLocalizations l10n, PlayerTier tier) => switch (tier) {
      PlayerTier.bronze => l10n.playerProfileTierBronze,
      PlayerTier.silver => l10n.playerProfileTierSilver,
      PlayerTier.gold => l10n.playerProfileTierGold,
      PlayerTier.elite => l10n.playerProfileTierElite,
    };

/// Tier badge — couleur dérivée du palier réel du joueur ([gradient]),
/// libellé localisé. Le palier est calculé via `tierFor(wins)`.
class _TierBadge extends StatelessWidget {
  const _TierBadge({required this.label, required this.gradient});

  final String label;
  final List<Color> gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: ArenaColors.void_.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
        border: Border.all(color: gradient.first, width: 1.5),
      ),
      child: Text(label, style: ArenaText.section.copyWith(fontSize: 16)),
    );
  }
}

/// Ligne de 3 stats géantes (Victoires / Défaites / Taux victoires).
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.stats});

  final AsyncValue<PlayerStats> stats;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return stats.when(
      loading: () => const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        l10n.playerProfileStatsError(e),
        style: ArenaText.body.copyWith(color: ArenaColors.danger),
      ),
      data: (s) {
        final pct =
            s.totalMatches == 0 ? '—' : '${(s.winRatio * 100).round()}%';
        return Row(
          children: [
            Expanded(
              child: UltraStat(
                value: '${s.wins}',
                label: l10n.playerProfileStatWins,
                color: ArenaColors.statusOk,
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: UltraStat(
                value: '${s.losses}',
                label: l10n.playerProfileStatLosses,
                color: ArenaColors.neonRed,
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              child: UltraStat(
                value: pct,
                label: l10n.playerProfileStatWinRate,
                color: ArenaColors.signalBlue,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Rangée de 5 badges de succès.
/// V1 : les badges sont dérivés des stats du joueur (1 match terminé →
/// 🎮, 1ère victoire → 🥇, série de 3 victoires → 🔥, 10+ matches → ⚡),
/// les slots restants sont des placeholders gris.
class _AchievementsRow extends StatelessWidget {
  const _AchievementsRow({required this.stats});

  final AsyncValue<PlayerStats> stats;

  @override
  Widget build(BuildContext context) {
    final s = stats.valueOrNull;
    final played = s?.totalMatches ?? 0;
    final wins = s?.wins ?? 0;
    final unlocked = <(String, List<Color>)>[
      if (played >= 1) ('🎮', [ArenaColors.signalBlue, ArenaColors.iceCyan]),
      if (wins >= 1)
        ('🥇', [ArenaColors.tierGoldWarm, ArenaColors.tierGoldDeep]),
      if (wins >= 3) ('🔥', [ArenaColors.statusOk, ArenaColors.gameDraughts]),
      if (played >= 10) ('⚡', [ArenaColors.neonRed, ArenaColors.hotCoral]),
    ];
    final slots = List<(String, List<Color>)?>.filled(5, null);
    for (var i = 0; i < unlocked.length && i < 5; i++) {
      slots[i] = unlocked[i];
    }

    return Row(
      children: [
        for (var i = 0; i < slots.length; i++) ...[
          Expanded(child: _AchievementBadge(badge: slots[i])),
          if (i < slots.length - 1) const SizedBox(width: ArenaSpacing.sm),
        ],
      ],
    );
  }
}

class _AchievementBadge extends StatelessWidget {
  const _AchievementBadge({required this.badge});

  final (String, List<Color>)? badge;

  @override
  Widget build(BuildContext context) {
    final colors = badge?.$2;
    return AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: colors == null
              ? ArenaUltra.glass
              : ArenaUltra.tint(colors.first),
          borderRadius: BorderRadius.circular(ArenaRadius.lg),
          border: Border.all(
            color: colors == null ? ArenaColors.borderHi : colors.first,
          ),
        ),
        child: Center(
          child: badge == null
              ? const Icon(
                  Icons.lock_outline,
                  size: 20,
                  color: ArenaColors.silverDim,
                )
              : Text(
                  badge!.$1,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(fontSize: 26),
                ),
        ),
      ),
    );
  }
}

class _RecentMatches extends StatelessWidget {
  const _RecentMatches({
    required this.playerId,
    required this.asyncMatches,
  });

  final String playerId;
  final AsyncValue<List<ArenaMatch>> asyncMatches;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return asyncMatches.when(
      loading: () => const ArenaCard(
        child: SizedBox(
          height: 64,
          child: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (e, _) => ArenaCard(
        child: Text(
          l10n.playerProfileMatchRowError(e),
          style: ArenaText.body.copyWith(color: ArenaColors.danger),
        ),
      ),
      data: (matches) {
        if (matches.isEmpty) {
          return ArenaCard(
            child: Text(
              l10n.playerProfileNoCompletedMatches,
              style: ArenaTypography.bodyMedium.copyWith(
                color: ArenaColors.textMuted,
              ),
            ),
          );
        }
        return Column(
          children: [
            for (final m in matches)
              Padding(
                padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                child: _MatchRow(playerId: playerId, match: m),
              ),
          ],
        );
      },
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({required this.playerId, required this.match});

  final String playerId;
  final ArenaMatch match;

  @override
  Widget build(BuildContext context) {
    final isP1 = match.player1Id == playerId;
    final myScore = isP1 ? match.score1 : match.score2;
    final theirScore = isP1 ? match.score2 : match.score1;

    final result = match.winnerId == null
        ? _Outcome.draw
        : match.winnerId == playerId
            ? _Outcome.win
            : _Outcome.loss;

    final l10n = AppLocalizations.of(context);
    final (letter, color) = switch (result) {
      _Outcome.win => (l10n.playerProfileResultWin, ArenaColors.success),
      _Outcome.loss => (l10n.playerProfileResultLoss, ArenaColors.danger),
      _Outcome.draw => (l10n.playerProfileResultDraw, ArenaColors.silver),
    };
    return UltraMatchRow(
      letter: letter,
      color: color,
      label: 'Match #${match.id.substring(0, 8)}',
      score: '${myScore ?? '-'} : ${theirScore ?? '-'}',
      onTap: () => context.push(UserRoutes.matchPath(match.id)),
    );
  }
}
