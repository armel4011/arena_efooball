import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:flutter/material.dart';

/// Affiche le nom d'équipe DÉJÀ choisi par l'adversaire, pour que le joueur
/// évite de reprendre la même (règle « pas la même équipe »). Ne s'affiche que
/// si l'adversaire a déjà validé son équipe ; se met à jour en temps réel via
/// le rebuild du match parent.
class OpponentTeamBanner extends StatelessWidget {
  const OpponentTeamBanner({
    required this.match,
    required this.isPlayer1,
    super.key,
  });

  final ArenaMatch match;
  final bool isPlayer1;

  @override
  Widget build(BuildContext context) {
    final opp =
        (isPlayer1 ? match.player2TeamName : match.player1TeamName)?.trim();
    if (opp == null || opp.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.md),
      child: ArenaSurface(
        accent: ArenaColors.iceCyan,
        padding: const EdgeInsets.all(ArenaSpacing.md),
        child: Row(
          children: [
            const ArenaIconTile(
              icon: Icons.shield_outlined,
              color: ArenaColors.iceCyan,
              size: 40,
            ),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Équipe de l'adversaire", style: ArenaText.bodyMuted),
                  Text(opp, style: ArenaText.section),
                  Text(
                    'Choisis une équipe différente.',
                    style: ArenaText.bodyMuted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
