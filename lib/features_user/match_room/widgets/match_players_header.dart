import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_user/match_room/match_room_page.dart'
    show MatchRole;
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Bandeau duel HOME/AWAY de la match room : visuel plein cadre et deux
/// PlayerSeat encadrant un VS central. Tap sur un seat ouvre le profil public (sauf "TOI").
class PlayersHeader extends StatelessWidget {
  const PlayersHeader({
    required this.match,
    required this.role,
    required this.p1,
    required this.p2,
    this.badge,
    super.key,
  });

  final ArenaMatch match;
  final MatchRole role;
  final Profile? p1;
  final Profile? p2;

  /// Pastille du jeu, en haut à droite du bandeau.
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p1IsHome = match.homePlayerId != null &&
        match.homePlayerId == match.player1Id;
    final p2IsHome = match.homePlayerId != null &&
        match.homePlayerId == match.player2Id;

    return Stack(
      children: [
        const Positioned.fill(
          child: ArenaVisual(
            asset: ArenaVisuals.duel,
            veil: ArenaVeil.bottom,
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 224),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              ArenaSpacing.lg,
              ArenaSpacing.sm,
              ArenaSpacing.lg,
              ArenaSpacing.md,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: badge ?? const SizedBox(height: 26),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: _PlayerSeat(
                        profile: p1,
                        seatLabel: l10n.matchHeaderPlayer1,
                        isSelf: role == MatchRole.player1,
                        isHome: p1IsHome,
                        fallbackColor: ArenaAvatarColor.blue,
                        nameColor: ArenaColors.signalBlue,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        ArenaSpacing.sm,
                        0,
                        ArenaSpacing.sm,
                        56,
                      ),
                      child: ArenaBeat(
                        amount: 0.14,
                        child: ArenaChromeText(
                        'VS',
                        style:
                            ArenaText.display.copyWith(fontSize: 54, height: 1),
                      ),
                      ),
                    ),
                    Expanded(
                      child: _PlayerSeat(
                        profile: p2,
                        seatLabel: l10n.matchHeaderPlayer2,
                        isSelf: role == MatchRole.player2,
                        isHome: p2IsHome,
                        fallbackColor: ArenaAvatarColor.green,
                        nameColor: ArenaColors.neonRed,
                        end: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayerSeat extends StatelessWidget {
  const _PlayerSeat({
    required this.profile,
    required this.seatLabel,
    required this.isSelf,
    required this.isHome,
    required this.fallbackColor,
    required this.nameColor,
    this.end = false,
  });

  final Profile? profile;
  final String seatLabel;
  final bool isSelf;
  final bool isHome;
  final ArenaAvatarColor fallbackColor;
  final Color nameColor;

  /// Aligné à droite (joueur 2).
  final bool end;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final username = profile?.username ?? seatLabel;
    final initial =
        username.isEmpty ? '?' : username.characters.first.toUpperCase();
    final color = profile == null
        ? fallbackColor
        : matchAvatarColorFromHex(profile!.avatarColor) ?? fallbackColor;

    // Phase 13 — tap sur le seat ouvre /profile/u/:username (sauf "TOI",
    // qui re-route déjà vers son propre profil via le bottom tab).
    final canOpenProfile = profile != null && !isSelf;

    final seat = Column(
      crossAxisAlignment:
          end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        ArenaAvatar(
          initials: initial,
          color: color,
          size: ArenaAvatarSize.lg,
          selected: isSelf,
          imageUrl: profile?.avatarUrl,
        ),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaChromeText(
          isSelf ? l10n.matchHeaderSelfSuffix(username) : username,
          style: ArenaText.h1.copyWith(fontSize: 24, letterSpacing: 0.4),
          color: nameColor,
          textAlign: end ? TextAlign.end : TextAlign.start,
          fit: true,
        ),
        const SizedBox(height: 6),
        if (isHome)
          MatchPill(
            label: l10n.matchHeaderBadgeHome,
            color: ArenaColors.signalBlue,
          )
        else if (profile != null)
          MatchPill(
            label: l10n.matchHeaderBadgeAway,
            color: ArenaColors.statusWarn,
            dark: true,
          ),
      ],
    );

    if (!canOpenProfile) return seat;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () =>
            context.push(UserRoutes.publicProfilePath(profile!.username)),
        borderRadius: BorderRadius.circular(12),
        child: seat,
      ),
    );
  }
}

/// Couleur d'avatar choisie à l'inscription (`profiles.avatar_color`).
ArenaAvatarColor? matchAvatarColorFromHex(String? hex) {
  final cleaned = hex?.replaceAll('#', '').trim().toUpperCase();
  return switch (cleaned) {
    '4C7AFF' => ArenaAvatarColor.blue,
    'FF2D55' => ArenaAvatarColor.red,
    '00C896' => ArenaAvatarColor.green,
    'F77F00' => ArenaAvatarColor.orange,
    '00B4D8' => ArenaAvatarColor.cyan,
    '9D4EDD' => ArenaAvatarColor.purple,
    'FF6B9D' => ArenaAvatarColor.pink,
    'FFD700' => ArenaAvatarColor.yellow,
    _ => null,
  };
}
