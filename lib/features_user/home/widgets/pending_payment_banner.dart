import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/payment_repository.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Banner d'alerte affiché en haut de la home quand le joueur a au
/// moins un paiement en `awaiting_admin`. Tap → ré-ouvre P3 sur la
/// transaction la plus récente.
class PendingPaymentBanner extends ConsumerWidget {
  const PendingPaymentBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final payments = ref.watch(myPaymentsProvider).valueOrNull ?? const [];
    final pending = payments
        .where((p) => p.status == 'awaiting_admin')
        .toList(growable: false);
    if (pending.isEmpty) return const SizedBox.shrink();
    final p = pending.first;
    final operator = PaymentOperator.fromCode(
      p.payerMethod ?? 'MTN_MOMO',
      label: p.operatorLabel,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.sm,
        ArenaSpacing.lg,
        0,
      ),
      child: ArenaSurface(
        accent: ArenaColors.signalBlue,
        padding: const EdgeInsets.all(ArenaSpacing.md),
        onTap: () => context.push(
          UserRoutes.paymentProcessing,
          extra: PaymentProcessingArgs(
            paymentId: p.id,
            operator: operator,
            amountXaf: p.amountLocal.round(),
            competitionName: l10n.pendingPaymentCompetitionFallback,
            maskedPhone: p.payerPhone ?? '+••• •• •• ••',
          ),
        ),
        child: Row(
          children: [
            const ArenaIconTile(icon: Icons.timer_outlined, size: 44),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pending.length == 1
                        ? l10n.pendingPaymentSingleTitle
                        : l10n.pendingPaymentMultipleTitle(pending.length),
                    style: ArenaText.h3.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.pendingPaymentTapToCheck,
                    style: ArenaTypography.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: ArenaColors.bone),
          ],
        ),
      ),
    );
  }
}
