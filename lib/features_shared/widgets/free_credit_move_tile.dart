import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/date_formatter.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/widgets.dart';

/// Libellé lisible d'un mouvement.
String freeCreditMoveLabel(AppLocalizations l10n, FreeRewardCreditMove m) {
  final who = m.relatedUsername ?? l10n.freeCreditsSomeone;
  return switch (m.kind) {
    'initial_grant' => l10n.freeCreditsMoveInitialGrant,
    'free_consume' => l10n.freeCreditsMoveFreeConsume,
    'free_refund' => l10n.freeCreditsMoveFreeRefund,
    'paid_earn' => l10n.freeCreditsMovePaidEarn,
    'paid_reverse' => l10n.freeCreditsMovePaidReverse,
    'referral_reward' => l10n.freeCreditsMoveReferral(who),
    'transfer_out' => l10n.freeCreditsMoveTransferOut(who),
    'transfer_in' => l10n.freeCreditsMoveTransferIn(who),
    _ => l10n.freeCreditsMoveAdminAdjust,
  };
}

class FreeCreditMoveTile extends StatelessWidget {
  const FreeCreditMoveTile({required this.move, super.key});

  final FreeRewardCreditMove move;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final positive = move.delta > 0;
    final color = move.delta == 0
        ? ArenaColors.silver
        : positive
            ? ArenaColors.statusOk
            : ArenaColors.statusWarn;
    final details = [
      if (move.competitionName != null && move.competitionName!.isNotEmpty)
        move.competitionName!,
      formatRelativeDate(move.createdAt),
      l10n.freeCreditsBalanceAfter(move.balanceAfter),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
      child: ArenaSurface(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    freeCreditMoveLabel(l10n, move),
                    style: ArenaText.body,
                  ),
                  const SizedBox(height: ArenaSpacing.xs),
                  Text(details, style: ArenaText.bodyMuted),
                ],
              ),
            ),
            const SizedBox(width: ArenaSpacing.md),
            Text(
              '${positive ? '+' : ''}${move.delta}',
              style: ArenaText.h2.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
