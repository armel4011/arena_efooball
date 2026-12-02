import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/free_credit_move_tile.dart';
import 'package:arena/features_shared/widgets/free_reward_credits_card.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Historique des mouvements de compétitions gratuites avec récompense
/// (`/profile/free-credits`) : solde actuel en tête, puis chaque mouvement
/// (inscription, gain, parrainage, don…) du plus récent au plus ancien.
class FreeCreditsHistoryPage extends ConsumerWidget {
  const FreeCreditsHistoryPage({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(myFreeRewardCreditsProvider)
      ..invalidate(myFreeRewardCreditMovesProvider);
    await ref.read(myFreeRewardCreditMovesProvider.future);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final balance = ref.watch(myFreeRewardCreditsProvider).valueOrNull;
    final movesAsync = ref.watch(myFreeRewardCreditMovesProvider);

    return Scaffold(
      appBar: ArenaAppBar(title: l10n.freeCreditsHistoryTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => _refresh(ref),
            child: ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                if (balance != null) ...[
                  FreeRewardCreditsCard(balance: balance),
                  const SizedBox(height: ArenaSpacing.lg),
                ],
                ...movesAsync.when(
                  loading: () => const [
                    Center(child: CircularProgressIndicator()),
                  ],
                  error: (_, __) => [
                    Text(
                      l10n.freeCreditsHistoryError,
                      style: ArenaText.bodyMuted,
                    ),
                  ],
                  data: (moves) => moves.isEmpty
                      ? [
                          Text(
                            l10n.freeCreditsHistoryEmpty,
                            style: ArenaText.bodyMuted,
                          ),
                        ]
                      : [for (final m in moves) FreeCreditMoveTile(move: m)],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
