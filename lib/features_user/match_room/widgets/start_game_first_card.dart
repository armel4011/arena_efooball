import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Carte d'AVERTISSEMENT affichée à l'étape « Activer l'enregistrement »
/// (avant le démarrage) : rappelle au joueur de LANCER D'ABORD son jeu
/// (jusqu'au menu principal) AVANT de démarrer l'enregistrement, car il ne
/// dispose que de 25 minutes pour jouer le match une fois l'enregistrement
/// lancé.
///
/// Une fois l'enregistrement démarré, le déroulé passe à l'étape suivante et
/// cette carte laisse place au COMPTE À REBOURS (RecordingCountdownCard).
class StartGameFirstCard extends ConsumerWidget {
  const StartGameFirstCard({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(matchGameTypeProvider(matchId)).valueOrNull;
    final label = game?.label ?? 'ton jeu';

    return ArenaNotice(
      color: ArenaColors.statusWarn,
      icon: Icons.sports_esports,
      title: "Lance D'ABORD $label",
      message: "Ouvre $label jusqu'au menu principal AVANT de démarrer "
          "l'enregistrement. Tu n'auras que 25 minutes pour jouer le "
          "match une fois l'enregistrement lancé.",
    );
  }
}
