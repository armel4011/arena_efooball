import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/features_user/payments/payment_ultra_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

/// PHASE 11bis · P4 — payment success landing.
///
/// Reached on a CinetPay / NowPayments OK callback. Renders a green
/// hero ✓ + receipt + tournament context ("Tu es inscrit à ..."), then
/// drops the user back at /home (or "MES INSCRIPTIONS" once that screen
/// lands in PHASE 11).
///
/// Maps to screen P4 of `arena_v2.html`.
class PaymentSuccessPage extends StatelessWidget {
  const PaymentSuccessPage({
    required this.amountXaf,
    required this.operator,
    required this.transactionId,
    required this.dateLabel,
    this.tournamentName,
    this.tournamentStartLabel,
    this.competitionId,
    this.onSeeMyEntries,
    this.onBackHome,
    super.key,
    this.currency = 'XAF',
  });

  final int amountXaf;
  /// Devise affichée (celle de la compétition).
  final String currency;
  final PaymentOperator operator;
  final String transactionId;
  final String dateLabel;
  final String? tournamentName;

  /// Masqué si inconnu : ne jamais afficher de date par défaut.
  final String? tournamentStartLabel;
  final String? competitionId;
  final VoidCallback? onSeeMyEntries;
  final VoidCallback? onBackHome;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: ArenaScreenBackground(
        accent: ArenaColors.statusOk,
        intensity: 0.2,
        child: SafeArea(
          child: Stack(
            children: [
              const Positioned.fill(child: ArenaConfetti()),
              ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              const PaymentRings(
                color: ArenaColors.statusOk,
                child: PaymentStatusOrb(
                  icon: Icons.check,
                  color: ArenaColors.statusOk,
                ),
              ).animate().scale(
                    begin: const Offset(0.6, 0.6),
                    end: const Offset(1, 1),
                    duration: ArenaDurations.long,
                    curve: Curves.elasticOut,
                  ),
              const SizedBox(height: ArenaSpacing.lg),
              ArenaChromeText(
                l10n.paymentSuccessTitle,
                textAlign: TextAlign.center,
                style: ArenaText.display.copyWith(fontSize: 84),
                color: ArenaColors.statusOk,
                fit: true,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Text(
                l10n.paymentSuccessSubtitle,
                textAlign: TextAlign.center,
                style: ArenaText.body.copyWith(fontSize: 14),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              _Receipt(
                amountXaf: amountXaf,
                currency: currency,
                operator: operator,
                transactionId: transactionId,
                dateLabel: dateLabel,
              ).animate(delay: 200.ms).fadeIn(
                    duration: ArenaDurations.medium,
                  ),
              const SizedBox(height: ArenaSpacing.md),
              if (tournamentName != null) _TournamentCard(
                name: tournamentName!,
                startLabel: tournamentStartLabel,
              ).animate(delay: 300.ms).fadeIn(
                    duration: ArenaDurations.medium,
                  ),
              const SizedBox(height: ArenaSpacing.xl),
              if (competitionId != null) ...[
                ArenaButton(
                  label: l10n.paymentSuccessSeeCompetition,
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  variant: ArenaButtonVariant.success,
                  onPressed: () => context.go(
                    UserRoutes.competitionPath(competitionId!),
                  ),
                ),
                const SizedBox(height: ArenaSpacing.sm),
              ],
              ArenaButton(
                label: l10n.paymentSuccessBackHome,
                variant: ArenaButtonVariant.ghost,
                fullWidth: true,
                onPressed: onBackHome ?? () => context.go(UserRoutes.home),
              ),
            ],
          ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({
    required this.currency,
    required this.amountXaf,
    required this.operator,
    required this.transactionId,
    required this.dateLabel,
  });

  final String currency;
  final int amountXaf;
  final PaymentOperator operator;
  final String transactionId;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaRowGroup(
      accent: ArenaColors.statusOk,
      padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
      children: [
        ArenaFactRow(
          label: l10n.paymentSuccessReceiptAmount,
          value: '${_formatXaf(amountXaf)} $currency',
        ),
        ArenaFactRow(
          label: l10n.paymentSuccessReceiptMethod,
          value: operator.label,
          mono: false,
        ),
        ArenaFactRow(
          label: l10n.paymentSuccessReceiptTransaction,
          value: transactionId,
        ),
        ArenaFactRow(label: l10n.paymentSuccessReceiptDate, value: dateLabel),
      ],
    );
  }
}

class _TournamentCard extends StatelessWidget {
  const _TournamentCard({required this.name, required this.startLabel});

  final String name;
  final String? startLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaSurface(
      image: ArenaVisuals.trophy,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.paymentSuccessRegisteredLabel, style: ArenaText.h3),
            const SizedBox(height: ArenaSpacing.xs),
            ArenaChromeText(name.toUpperCase(), style: ArenaText.h1),
            if (startLabel != null) ...[
              const SizedBox(height: 2),
              Text(startLabel!, style: ArenaText.body),
            ],
          ],
        ),
      ),
    );
  }
}

String _formatXaf(int amount) {
  final s = amount.toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(' ');
    buf.write(s[i]);
  }
  return buf.toString();
}
