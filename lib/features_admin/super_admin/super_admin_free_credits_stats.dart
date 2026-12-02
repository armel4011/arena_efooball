import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Carte « Compétitions gratuites » du tableau de bord super-admin (mobile et
/// console Windows) : solde en circulation, joueurs à 0, mouvements 30 j.
/// Masquée en silence si les statistiques sont indisponibles (serveur pas
/// encore migré).
class FreeCreditsStatsCard extends ConsumerWidget {
  const FreeCreditsStatsCard({this.onTap, super.key});

  /// Ouvre l'écran de réglage (plafond…).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(freeRewardCreditStatsProvider).valueOrNull;
    if (stats == null) return const SizedBox.shrink();
    return FreeCreditsStatsView(stats: stats, onTap: onTap);
  }
}

class FreeCreditsStatsView extends StatelessWidget {
  const FreeCreditsStatsView({required this.stats, this.onTap, super.key});

  final FreeRewardCreditStats stats;
  final VoidCallback? onTap;

  String _signed(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final pct = (stats.zeroRatio * 100).round();
    Widget line(String label, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.only(top: ArenaSpacing.xs),
          child: Row(
            children: [
              Expanded(child: Text(label, style: ArenaText.bodyMuted)),
              Text(
                value,
                style: ArenaText.body.copyWith(color: color),
              ),
            ],
          ),
        );

    return GestureDetector(
      onTap: onTap,
      child: ArenaSurface(
        accent: ArenaColors.statusOk,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('🎁 COMPÉTITIONS GRATUITES', style: ArenaText.section),
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              '${stats.totalBalance} en circulation',
              style: ArenaText.h2.copyWith(color: ArenaColors.statusOk),
            ),
            line(
              'Joueurs avec crédit',
              '${stats.playersWith} / ${stats.players}',
            ),
            line(
              'Joueurs à 0',
              '${stats.playersAtZero} ($pct %)',
              color: ArenaColors.statusWarn,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            Text('30 derniers jours', style: ArenaText.section),
            line('Utilisées', '${stats.consumed30d}'),
            line('Gagnées (payantes)', _signed(stats.earnedPaid30d)),
            line('Parrainages', _signed(stats.referral30d)),
            line('Données entre amis', '${stats.transferred30d}'),
            line('Ajouts / corrections admin', _signed(stats.admin30d)),
          ],
        ),
      ),
    );
  }
}
