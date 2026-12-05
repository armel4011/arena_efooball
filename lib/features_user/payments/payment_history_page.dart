import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/data/repositories/payment_repository.dart';
import 'package:arena/data/repositories/payout_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/payments/gift_claim_card.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/features_user/payments/payment_ultra_widgets.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// PHASE 11bis · P6 — Historique paiements (live).
///
/// Stream `payments` table via [myPaymentsProvider]. L'onglet GAINS reste
/// vide en V1 (les payouts auto sont reportés en V2).
///
/// Maps to screen P6 of `arena_v2.html`.
class PaymentHistoryPage extends ConsumerWidget {
  const PaymentHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final paymentsAsync = ref.watch(myPaymentsProvider);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: ArenaAppBar(title: l10n.paymentHistoryAppBarTitle),
        body: ArenaScreenBackground(
          child: SafeArea(
            child: Column(
              children: [
                const _HistoryTabs(),
                Expanded(
                  child: TabBarView(
                    children: [
                      paymentsAsync.when(
                        loading: () => const Center(
                          child: CircularProgressIndicator(),
                        ),
                        error: (e, _) => Center(
                          child: Text(
                            '${l10n.paymentHistoryErrorPrefix}$e',
                            style: ArenaText.bodyMuted,
                          ),
                        ),
                        data: (list) => _PaymentList(items: list),
                      ),
                      const _GainsTab(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryTabs extends StatelessWidget {
  const _HistoryTabs();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
      child: TabBar(
        labelStyle: ArenaText.cta,
        unselectedLabelStyle: ArenaText.cta,
        tabs: [
          Tab(text: l10n.paymentHistoryTabPayments),
          Tab(text: l10n.paymentHistoryTabGains),
        ],
      ),
    );
  }
}

/// Onglet GAINS — lots physiques gagnés (`gift_claims`) puis `payouts`. Pour un gain encore non
/// réclamé, le joueur saisit son numéro Mobile Money de retrait ; le
/// super-admin verse ensuite manuellement (F-1).
class _GainsTab extends ConsumerWidget {
  const _GainsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final payoutsAsync = ref.watch(myPayoutsProvider);
    // Lots physiques : une erreur de chargement ne doit pas masquer l'argent.
    final gifts = ref.watch(myGiftClaimsProvider).valueOrNull ?? const [];
    return payoutsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text(
          '${l10n.paymentHistoryErrorPrefix}$e',
          style: ArenaText.bodyMuted,
        ),
      ),
      data: (list) {
        if (list.isEmpty && gifts.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(ArenaSpacing.xl),
              child: Text(
                l10n.paymentHistoryGainsEmpty,
                textAlign: TextAlign.center,
                style: ArenaText.bodyMuted,
              ),
            ),
          );
        }
        final cards = <Widget>[
          if (gifts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
              child: Text(
                l10n.giftClaimSectionTitle.toUpperCase(),
                style: ArenaText.cta.copyWith(color: kMoneyGold),
              ),
            ),
          for (final g in gifts) GiftClaimCard(claim: g),
          for (final p in list) _PayoutCard(payout: p),
        ];
        return RefreshIndicator(
          onRefresh: () async {
            ref
              ..invalidate(myPayoutsProvider)
              ..invalidate(myGiftClaimsProvider);
            await ref.read(myPayoutsProvider.future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.lg,
              vertical: ArenaSpacing.sm,
            ),
            itemCount: cards.length,
            itemBuilder: (context, i) => Padding(
              padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
              child: cards[i]
                  .animate(delay: (i * 60).ms)
                  .fadeIn(duration: ArenaDurations.medium),
            ),
          ),
        );
      },
    );
  }
}

class _PayoutCard extends ConsumerWidget {
  const _PayoutCard({required this.payout});

  final PayoutRecord payout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final amount = NumberFormat('#,##0', 'fr_FR')
        .format(payout.amountLocal)
        .replaceAll(',', ' ');
    final (badge, variant) = switch (payout) {
      final p when p.isPaid =>
        (l10n.paymentHistoryBadgePaid, ArenaBadgeVariant.success),
      final p when p.isClaimed =>
        (l10n.paymentHistoryBadgePending, ArenaBadgeVariant.warn),
      _ => (l10n.paymentHistoryBadgeToClaim, ArenaBadgeVariant.danger),
    };
    final canClaim = payout.isPending && !payout.isClaimed;

    return ArenaSurface(
      accent: canClaim ? kMoneyGold : null,
      edgeWidth: canClaim ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (payout.rank != null) ...[
                // Grand chiffre décoratif : le rang est aussi dans le titre.
                ExcludeSemantics(
                  child: Text(
                    '${payout.rank}',
                    style: ArenaText.display.copyWith(
                      fontSize: 52,
                      color: canClaim ? kMoneyGold : ArenaColors.silver,
                    ),
                  ),
                ),
                const SizedBox(width: ArenaSpacing.md),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      payout.rank != null
                          ? '${l10n.paymentHistoryGainRanked}${payout.rank}'
                          : l10n.paymentHistoryGainGeneric,
                      style: ArenaText.h3,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('dd/MM/yyyy').format(
                        payout.createdAt.toLocal(),
                      ),
                      style: ArenaText.bodyMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: _AmountColumn(
                  amount: '+ $amount',
                  currency: payout.currency,
                  color: kMoneyGold,
                  badge: ArenaBadge(label: badge, variant: variant),
                ),
              ),
            ],
          ),
          if (canClaim) ...[
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.paymentHistoryClaimButton,
              fullWidth: true,
              size: ArenaButtonSize.large,
              onPressed: () => _claim(context, ref),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _claim(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final result = await showModalBottomSheet<({String phone, String method})>(
      context: context,
      backgroundColor: ArenaColors.carbon,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        side: BorderSide(color: kMoneyGold),
      ),
      builder: (c) => _ClaimSheet(payout: payout),
    );
    if (result == null) return;
    try {
      await ref.read(payoutRepositoryProvider).claim(
            payoutId: payout.id,
            phone: result.phone,
            method: result.method,
          );
      ref.invalidate(myPayoutsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.paymentHistoryClaimSuccess),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.paymentHistoryClaimFailPrefix}$e')),
      );
    }
  }
}

/// Feuille de saisie du numéro/méthode Mobile Money de retrait.
class _ClaimSheet extends StatefulWidget {
  const _ClaimSheet({required this.payout});

  final PayoutRecord payout;

  @override
  State<_ClaimSheet> createState() => _ClaimSheetState();
}

class _ClaimSheetState extends State<_ClaimSheet> {
  final _phone = TextEditingController();
  // Opérateur LIBRE (multi-pays) : le gagnant saisit son opérateur Mobile Money
  // (ex. « Wave », « MTN MoMo », « Orange Money ») — plus de choix figé MTN/Orange.
  final _operator = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    _operator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final payout = widget.payout;
    final amount = NumberFormat('#,##0', 'fr_FR')
        .format(payout.amountLocal)
        .replaceAll(',', ' ');
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: ArenaSpacing.lg,
          right: ArenaSpacing.lg,
          top: ArenaSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + ArenaSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaymentAmountHero(
              label: payout.rank != null
                  ? '${l10n.paymentHistoryGainRanked}${payout.rank}'
                  : l10n.paymentHistoryGainGeneric,
              amount: '+$amount',
              caption: payout.currency,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            ArenaChromeText(
              l10n.paymentHistoryClaimSheetTitle.toUpperCase(),
              style: ArenaText.display.copyWith(fontSize: 38),
              fit: true,
            ),
            const SizedBox(height: ArenaSpacing.xs),
            Text(
              l10n.paymentHistoryClaimSheetSubtitle,
              style: ArenaText.bodyMuted.copyWith(fontSize: 13),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            TextField(
              controller: _operator,
              textCapitalization: TextCapitalization.words,
              style: ArenaText.body.copyWith(fontSize: 14),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.account_balance_wallet),
                hintMaxLines: 3,
                hintText: l10n.paymentHistoryClaimOperatorHint,
              ),
            ),
            const SizedBox(height: ArenaSpacing.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              style: ArenaText.body.copyWith(fontSize: 14),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.phone),
                hintMaxLines: 3,
                hintText: l10n.paymentHistoryClaimPhoneHint,
              ),
            ),
            const SizedBox(height: ArenaSpacing.xl),
            ArenaButton(
              label: l10n.paymentHistoryClaimConfirm,
              fullWidth: true,
              size: ArenaButtonSize.large,
              onPressed: () {
                final operator = _operator.text.trim();
                final phone = _phone.text.trim();
                if (operator.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.paymentHistoryClaimOperatorRequired),
                    ),
                  );
                  return;
                }
                if (phone.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.paymentHistoryClaimPhoneRequired),
                    ),
                  );
                  return;
                }
                Navigator.of(context).pop((phone: phone, method: operator));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentList extends StatelessWidget {
  const _PaymentList({required this.items});

  final List<PaymentRecord> items;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.xl),
          child: Text(
            l10n.paymentHistoryEmptyPayments,
            textAlign: TextAlign.center,
            style: ArenaText.bodyMuted,
          ),
        ),
      );
    }
    // Net balance = somme des paiements succeeded (en négatif côté
    // joueur). Affiché en footer card glow gold (maquette P6).
    final netSucceeded = items
        .where((p) => p.status == 'succeeded')
        .fold<double>(0, (acc, p) => acc - p.amountLocal);
    final netLabel = NumberFormat('#,##0', 'fr_FR')
        .format(netSucceeded)
        .replaceAll(',', ' ');

    final currencies =
        ({for (final p in items) p.currency}.toList()..sort()).join(' + ');

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.lg,
              vertical: ArenaSpacing.sm,
            ),
            itemCount: items.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) {
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: ArenaSpacing.md,
                  ),
                  child: ArenaChromeText(
                    '${items.length} ${l10n.paymentHistoryTabPayments}',
                    style: ArenaText.h1,
                    fit: true,
                  ),
                );
              }
              final n = i - 1;
              return _TxCard(
                payment: items[n],
                isFirst: n == 0,
                isLast: n == items.length - 1,
              )
                  .animate(delay: (n * 60).ms)
                  .fadeIn(duration: ArenaDurations.medium);
            },
          ),
        ),
        _NetBalanceFooter(label: '$netLabel $currencies'),
      ],
    );
  }
}

/// Footer card glow gold "SOLDE NET — {sign}{amount} XAF". Reproduit
/// `.m-card-glow` de la maquette P6 avec montant en mono 22 px gold.
class _NetBalanceFooter extends StatelessWidget {
  const _NetBalanceFooter({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.sm,
        ArenaSpacing.lg,
        ArenaSpacing.lg,
      ),
      child: ArenaSurface(
        accent: kMoneyGold,
        glow: true,
        padding: const EdgeInsets.symmetric(
          horizontal: ArenaSpacing.lg,
          vertical: ArenaSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.paymentHistoryNetBalanceLabel,
                style: ArenaText.section,
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Expanded(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: ArenaChromeText(
                  label,
                  style: ArenaText.bigNumber,
                  color: kMoneyGold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TxCard extends StatelessWidget {
  const _TxCard({
    required this.payment,
    required this.isFirst,
    required this.isLast,
  });

  final PaymentRecord payment;

  /// Bornes du fil vertical de la frise.
  final bool isFirst;
  final bool isLast;

  bool get _isResumable => payment.status == 'awaiting_admin';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final spec = _spec(l10n, payment.status);
    final dateLabel = DateFormat('dd/MM HH:mm').format(
      payment.createdAt.toLocal(),
    );
    final methodLabel = PaymentOperator.fromCode(
      payment.payerMethod ?? 'MTN_MOMO',
      label: payment.operatorLabel,
    ).label;
    final amount = NumberFormat('#,##0', 'fr_FR')
        .format(payment.amountLocal)
        .replaceAll(',', ' ');
    final card = ArenaSurface(
      accent: spec.iconColor,
      // Carte vive et tappable si le paiement peut être repris.
      glow: _isResumable,
      edgeWidth: _isResumable ? 2 : 1,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      onTap: _isResumable ? () => _resume(context) : null,
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.paymentHistoryTxTitle, style: ArenaText.section),
                const SizedBox(height: 2),
                Text(
                  '$methodLabel · $dateLabel',
                  style: ArenaText.bodyMuted,
                ),
              ],
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            flex: 2,
            child: _AmountColumn(
              amount: spec.isFail ? '— 0' : '- $amount',
              currency: payment.currency,
              color: spec.amountColor,
              badge: ArenaBadge(label: spec.badge, variant: spec.badgeVariant),
            ),
          ),
        ],
      ),
    );

    // Frise : pastille de statut reliée aux voisines par un fil vertical.
    return CustomPaint(
      painter: _ThreadPainter(isFirst: isFirst, isLast: isLast),
      child: Row(
        children: [
          ArenaIconTile(icon: spec.icon, color: spec.iconColor, size: 40),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: card,
            ),
          ),
        ],
      ),
    );
  }

  void _resume(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final operator = PaymentOperator.fromCode(
      payment.payerMethod ?? 'MTN_MOMO',
      label: payment.operatorLabel,
    );
    context.push(
      UserRoutes.paymentProcessing,
      extra: PaymentProcessingArgs(
        paymentId: payment.id,
        operator: operator,
        amountXaf: payment.amountLocal.round(),
        currency: payment.currency,
        competitionName: l10n.paymentHistoryResumeCompetition,
        maskedPhone: payment.payerPhone ?? '+••• •• •• ••',
      ),
    );
  }

  static ({
    IconData icon,
    Color iconColor,
    Color amountColor,
    String badge,
    ArenaBadgeVariant badgeVariant,
    bool isFail,
  }) _spec(AppLocalizations l10n, String status) {
    switch (status) {
      case 'succeeded':
        return (
          icon: Icons.check,
          iconColor: ArenaColors.statusOk,
          amountColor: ArenaColors.neonRed,
          badge: l10n.paymentHistoryTxBadgePaid,
          badgeVariant: ArenaBadgeVariant.success,
          isFail: false,
        );
      case 'awaiting_admin':
      case 'pending':
      case 'processing':
        return (
          icon: Icons.schedule,
          iconColor: kMoneyGold,
          amountColor: ArenaColors.silver,
          badge: l10n.paymentHistoryTxBadgePending,
          badgeVariant: ArenaBadgeVariant.warn,
          isFail: false,
        );
      case 'refund_pending':
        return (
          icon: Icons.undo,
          iconColor: ArenaColors.signalBlue,
          amountColor: ArenaColors.silver,
          badge: l10n.paymentHistoryTxBadgeRefund,
          badgeVariant: ArenaBadgeVariant.warn,
          isFail: false,
        );
      case 'refunded':
        return (
          icon: Icons.undo,
          iconColor: ArenaColors.statusOk,
          amountColor: ArenaColors.silver,
          badge: l10n.paymentHistoryTxBadgeRefunded,
          badgeVariant: ArenaBadgeVariant.success,
          isFail: true,
        );
      case 'rejected':
      case 'failed':
      default:
        return (
          icon: Icons.close,
          iconColor: ArenaColors.neonRed,
          amountColor: ArenaColors.silver,
          badge: l10n.paymentHistoryTxBadgeFailed,
          badgeVariant: ArenaBadgeVariant.danger,
          isFail: true,
        );
    }
  }
}

class _ThreadPainter extends CustomPainter {
  const _ThreadPainter({required this.isFirst, required this.isLast});

  final bool isFirst;
  final bool isLast;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    canvas.drawRect(
      Rect.fromLTRB(19, isFirst ? mid : 0, 21, isLast ? mid : size.height),
      Paint()..color = ArenaColors.borderHi,
    );
  }

  @override
  bool shouldRepaint(_ThreadPainter old) =>
      old.isFirst != isFirst || old.isLast != isLast;
}

/// Montant en grand, devise et badge de statut, alignés à droite.
class _AmountColumn extends StatelessWidget {
  const _AmountColumn({
    required this.amount,
    required this.currency,
    required this.color,
    required this.badge,
  });

  final String amount;
  final String currency;
  final Color color;
  final Widget badge;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount,
              style: ArenaText.bigNumber.copyWith(color: color, fontSize: 30),
            ),
          ),
          Text(currency, style: ArenaText.monoSmall),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: badge),
        ],
      );
}
