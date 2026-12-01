// =============================================================================
// ARENA — Plateau de dames : barre joueur + horloge (HUD).
// =============================================================================

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_user/draughts/ui/draughts_board_theme.dart';
import 'package:flutter/material.dart';

String formatClock(int? ms) {
  if (ms == null) return '--:--';
  final total = (ms / 1000).ceil().clamp(0, 59 * 60 + 59);
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Barre d'un joueur : pastille de couleur, nom, et horloge. Surlignée quand
/// c'est à lui de jouer (`active`).
class DraughtsPlayerBar extends StatelessWidget {
  const DraughtsPlayerBar({
    required this.name,
    required this.isWhite,
    required this.active,
    required this.clockMs,
    this.low = false,
    super.key,
  });

  final String name;
  final bool isWhite;
  final bool active;
  final int? clockMs;
  final bool low; // horloge basse → teinte d'alerte

  @override
  Widget build(BuildContext context) {
    final accent =
        isWhite ? DraughtsBoardTheme.whiteTop : DraughtsBoardTheme.darkTop;
    return ArenaSurface(
      accent: active ? DraughtsBoardTheme.selection : null,
      glow: active,
      edgeWidth: active ? 1.6 : 1,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-0.4, -0.5),
                colors: [
                  accent,
                  if (isWhite)
                    DraughtsBoardTheme.whiteShade
                  else
                    DraughtsBoardTheme.darkShade,
                ],
              ),
              border: Border.all(
                color: isWhite
                    ? DraughtsBoardTheme.whiteRim
                    : DraughtsBoardTheme.darkRim,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ArenaText.section.copyWith(
                color: active ? ArenaColors.bone : ArenaColors.silver,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatClock(clockMs),
            style: ArenaText.display.copyWith(
              fontSize: 40,
              height: 1.1,
              color: low ? ArenaColors.neonRed : ArenaColors.bone,
            ),
          ),
        ],
      ),
    );
  }
}
