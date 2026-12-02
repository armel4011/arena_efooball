import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/free_credit_move_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Super-admin : historique des compétitions gratuites avec récompense d'un
/// joueur (`/super/free-credits/:userId`). Solde en tête, puis les mouvements.
class SuperAdminFreeCreditsHistory extends ConsumerWidget {
  const SuperAdminFreeCreditsHistory({
    required this.userId,
    this.username,
    super.key,
  });

  final String userId;
  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: ArenaAppBar(
        title: username == null ? 'HISTORIQUE' : 'HISTORIQUE · $username',
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () async {
              ref
                ..invalidate(playerFreeRewardCreditsProvider(userId))
                ..invalidate(playerFreeRewardCreditMovesProvider(userId));
              await ref
                  .read(playerFreeRewardCreditMovesProvider(userId).future);
            },
            child: FreeCreditsHistoryList(
              userId: userId,
              header: ArenaButton(
                label: '+ AJOUTER DES CRÉDITS',
                variant: ArenaButtonVariant.success,
                fullWidth: true,
                onPressed: () => adjustFreeCreditsFlow(
                  context,
                  ref,
                  playerId: userId,
                  username: username ?? 'ce joueur',
                  addOnly: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Liste partagée (admin mobile + console Windows) : solde puis mouvements.
class FreeCreditsHistoryList extends ConsumerWidget {
  const FreeCreditsHistoryList({
    required this.userId,
    this.padding,
    this.header,
    super.key,
  });

  final String userId;
  final EdgeInsets? padding;

  /// Action affichée sous le solde (ex. « Ajouter des crédits »).
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance =
        ref.watch(playerFreeRewardCreditsProvider(userId)).valueOrNull;
    final movesAsync = ref.watch(playerFreeRewardCreditMovesProvider(userId));
    return ListView(
      padding: padding ?? const EdgeInsets.all(ArenaSpacing.lg),
      children: [
        if (balance != null) ...[
          Text(
            'Solde actuel : $balance',
            style: ArenaText.h2.copyWith(
              color:
                  balance > 0 ? ArenaColors.statusOk : ArenaColors.statusWarn,
            ),
          ),
          const SizedBox(height: ArenaSpacing.lg),
        ],
        if (header != null) ...[
          header!,
          const SizedBox(height: ArenaSpacing.lg),
        ],
        ...movesAsync.when(
          loading: () => const [Center(child: CircularProgressIndicator())],
          error: (e, _) => [
            Text('Historique indisponible : $e', style: ArenaText.bodyMuted),
          ],
          data: (moves) => moves.isEmpty
              ? [Text('Aucun mouvement.', style: ArenaText.bodyMuted)]
              : [for (final m in moves) FreeCreditMoveTile(move: m)],
        ),
      ],
    );
  }
}
