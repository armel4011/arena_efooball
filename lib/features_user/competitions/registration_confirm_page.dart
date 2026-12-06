import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/services/sync_queue_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/safe_url.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/competition_gift.dart';
import 'package:arena/data/models/competition_payment_option.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/data/repositories/referral_repository.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/free_reward_credits_card.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/competitions/app_check_dialog.dart';
import 'package:arena/features_user/competitions/widgets/country_pick_dialog.dart';
import 'package:arena/features_user/competitions/widgets/referral_progress_card.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

part 'registration_confirm_widgets.dart';

/// Page #12 — `RegistrationConfirmPage` (`/competitions/:id/register/confirm`).
///
/// Recree from scratch en suivant `arena_premium_reference.html` (ecran
/// #12 CHECKOUT) tout en preservant les 2 flows existants :
/// * Compétition **gratuite** (`entryFeeXaf == 0`) → INSERT direct dans
///   `competition_registrations` via RLS self-insert + retour HOME.
/// * Compétition **payante** → routing P1 PaymentMethodPicker puis P2
///   PaymentMomoDetails avec le code marchand correspondant.
///
/// Layout premium (top → bottom) :
/// 1. Display "Confirme ton inscription" + accent italic "ta place." en
///    ice-cyan (reproduit `m-text-display` + `m-serif` de la maquette).
/// 2. Banner premium signalBlue (gradient + Bebas) avec le nom de la
///    compétition + jeu/date.
/// 3. Bloc paiement (visible uniquement si payante) : 3 rows entry fee
///    / service / total.
/// 4. Caption "RÉPARTITION DES GAINS" + row de cards rangs (🥇/🥈/🥉/4️⃣)
///    avec couleur dédiée gold/silver/hotCoral/pearl.
/// 5. `ReferralProgressCard` si quota parrainage actif.
/// 6. Boutons stores du jeu (si URLs configurées).
/// 7. `_AckTile` checkbox d'acceptation des règles.
/// 8. CTA primary "PROCÉDER AU PAIEMENT · X XAF" / "M'INSCRIRE
///    GRATUITEMENT" + ghost Annuler.
class RegistrationConfirmPage extends ConsumerStatefulWidget {
  const RegistrationConfirmPage({
    required this.competitionId,
    required this.competitionName,
    required this.gameLabel,
    required this.gameEmoji,
    required this.dateLabel,
    required this.formatLabel,
    required this.entryFeeXaf,
    required this.totalPrizeXaf,
    required this.prizeDistribution,
    this.prizeGifts = const [],
    this.game,
    this.androidStoreUrl,
    this.iosStoreUrl,
    super.key,
    this.currency = 'XAF',
  });

  final String competitionId;
  final String competitionName;

  /// Jeu de la compétition — pour le dialogue de contrôle d'installation
  /// (jeux externes) affiché AU-DESSUS de ce checkout. `null` = pas de contrôle.
  final GameType? game;
  final String gameLabel;
  final String gameEmoji;
  final String dateLabel;
  final String formatLabel;
  final int entryFeeXaf;

  /// Devise de la compétition (ex. XAF, XOF).
  final String currency;
  final int totalPrizeXaf;

  /// Pourcentages de gains par rang, fournis par la compétition.
  final List<int> prizeDistribution;

  /// Lots physiques par rang.
  final List<CompetitionGift> prizeGifts;

  /// Item 1 prompt 2026-05-19 — liens stores du jeu (null = pas affiché).
  final String? androidStoreUrl;
  final String? iosStoreUrl;

  @override
  ConsumerState<RegistrationConfirmPage> createState() =>
      _RegistrationConfirmPageState();
}

class _RegistrationConfirmPageState
    extends ConsumerState<RegistrationConfirmPage> {
  bool _ack = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // Le dialogue de contrôle d'installation (jeux externes) s'affiche
    // AU-DESSUS du checkout : on l'ouvre au premier frame. Annuler → on quitte
    // le checkout (retour arrière) ; Continuer → il se referme, on reste.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowAppCheck());
  }

  Future<void> _maybeShowAppCheck() async {
    final game = widget.game;
    if (game == null || !game.isExternal || !mounted) return;
    final ok = await showAppCheckDialog(context, game: game);
    if (!ok && mounted) await Navigator.of(context).maybePop();
  }

  bool get _isFree => widget.entryFeeXaf == 0;

  /// Gratuite AVEC récompense : consomme un crédit (le serveur tranche).
  bool get _isFreeReward => _isFree && widget.totalPrizeXaf > 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Lot D — Récupère l'éligibilité parrainage en parallèle. Si la
    // compétition n'a pas de quota, on a `target=0` et `eligible=true`,
    // le widget n'est pas affiché et le bouton inscription reste actif.
    final eligibilityAsync = ref.watch(
      referralEligibilityProvider(widget.competitionId),
    );
    final eligibility = eligibilityAsync.valueOrNull;
    final hasGating = eligibility != null && eligibility.target > 0;
    final isEligible = eligibility?.eligible ?? !hasGating;
    // Crédits « gratuite avec récompense » : solde inconnu (null) = on laisse
    // le serveur trancher ; solde à 0 = bouton désactivé + explication.
    final freeCredits = _isFreeReward
        ? ref.watch(myFreeRewardCreditsProvider).valueOrNull
        : null;
    final outOfFreeCredits = freeCredits != null && freeCredits <= 0;
    final canSubmit = _ack && !_submitting && isEligible && !outOfFreeCredits;

    return Scaffold(
      appBar: ArenaAppBar(title: l10n.regConfirmAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              const _DisplayTitle()
                  .animate()
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.md),
              _Ticket(
                game: widget.game,
                name: widget.competitionName,
                gameLabel: widget.gameLabel,
                gameEmoji: widget.gameEmoji,
                dateLabel: widget.dateLabel,
                formatLabel: widget.formatLabel,
                entryFeeXaf: widget.entryFeeXaf,
                totalPrizeXaf: widget.totalPrizeXaf,
                prizeDistribution: widget.prizeDistribution,
                prizeGifts: widget.prizeGifts,
                currency: widget.currency,
              ).animate(delay: 80.ms).fadeIn(duration: ArenaDurations.medium),
              if (hasGating) ...[
                const SizedBox(height: ArenaSpacing.lg),
                ReferralProgressCard(
                  competitionId: widget.competitionId,
                  referralQuota: eligibility.target,
                ),
              ],
              if (widget.androidStoreUrl != null ||
                  widget.iosStoreUrl != null) ...[
                const SizedBox(height: ArenaSpacing.lg),
                ArenaSectionTitle(l10n.regConfirmDownloadGame),
                const SizedBox(height: ArenaSpacing.sm),
                _StoreButtons(
                  androidUrl: widget.androidStoreUrl,
                  iosUrl: widget.iosStoreUrl,
                ),
              ],
              if (freeCredits != null) ...[
                const SizedBox(height: ArenaSpacing.lg),
                FreeRewardCreditsCard(balance: freeCredits, consumeHint: true),
              ],
              if (!_isFree) ...[
                const SizedBox(height: ArenaSpacing.lg),
                Text(
                  l10n.freeCreditsPaidGain(
                    freeCreditsForFee(widget.entryFeeXaf),
                  ),
                  style:
                      ArenaText.bodyMuted.copyWith(color: ArenaColors.statusOk),
                ),
              ],
              const SizedBox(height: ArenaSpacing.lg),
              _AckTile(
                checked: _ack,
                onChanged: (v) => setState(() => _ack = v),
              ),
              const SizedBox(height: ArenaSpacing.xl),
              ArenaButton(
                label: hasGating && !isEligible
                    ? l10n.regConfirmCtaReferralsInsufficient
                    : outOfFreeCredits
                        ? l10n.freeCreditsCtaEmpty
                        : _isFree
                            ? l10n.regConfirmCtaRegisterFree
                            : '${l10n.regConfirmCtaProceedPaymentPrefix}'
                                '${_formatXaf(widget.entryFeeXaf)}'
                                ' ${widget.currency}',
                fullWidth: true,
                size: ArenaButtonSize.large,
                isLoading: _submitting,
                onPressed: canSubmit ? _onSubmit : null,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              ArenaButton(
                label: l10n.regConfirmCancel,
                fullWidth: true,
                variant: ArenaButtonVariant.ghost,
                onPressed: () => Navigator.maybePop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _onSubmit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _submitting = true);
    try {
      if (_isFree) {
        final playerId = ref.read(currentSessionProvider)?.user.id;
        if (playerId == null) {
          throw StateError(l10n.regConfirmNoSession);
        }
        final queued =
            await ref.read(offlineAwareActionsProvider).registerFreeCompetition(
                  competitionId: widget.competitionId,
                  playerId: playerId,
                );
        ref.invalidate(myFreeRewardCreditsProvider);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              queued
                  ? l10n.regConfirmOfflineQueued
                  : '${l10n.regConfirmConfirmedPrefix}'
                      '${widget.competitionName}.',
            ),
            backgroundColor:
                queued ? ArenaColors.statusWarn : ArenaColors.statusOk,
          ),
        );
        context.go(UserRoutes.home);
      } else {
        // AVANT d'afficher les instructions de paiement : le serveur
        // accepterait-il l'inscription ? Sinon le joueur enverrait de l'argent
        // pour rien (refus et remboursement seulement après validation).
        final block = await ref
            .read(competitionRepositoryProvider)
            .paidRegistrationBlock(widget.competitionId);
        if (!mounted) return;
        if (block != null) {
          setState(() => _submitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(_blockMessage(l10n, block))),
          );
          return;
        }
        // Récupère les options de paiement (pays × opérateur × code) AVEC leur
        // disponibilité (collecteur non bloqué) via la RPC de checkout.
        final allOptions = await ref
            .read(competitionRepositoryProvider)
            .fetchCheckoutPaymentOptions(widget.competitionId);
        if (!mounted) return;
        if (allOptions.isEmpty) {
          setState(() => _submitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.paymentOptionsMissing)),
          );
          return;
        }

        // Pays distincts activés (ordre = tri country_code déjà appliqué
        // côté repo). 1 seul pays → auto-sélection sans dialog. On garde TOUS
        // les pays (même bloqués) : la « maintenance » est signalée APRÈS le
        // choix du pays, avec le message dédié.
        final countries = <String>[];
        for (final o in allOptions) {
          if (!countries.contains(o.countryCode)) countries.add(o.countryCode);
        }
        String countryCode;
        if (countries.length == 1) {
          countryCode = countries.first;
        } else {
          // Pré-sélectionne le pays du profil joueur s'il fait partie de la
          // liste, sinon le 1er pays disponible.
          final profileCountry =
              ref.read(currentProfileProvider).valueOrNull?.countryCode;
          final preselect =
              (profileCountry != null && countries.contains(profileCountry))
                  ? profileCountry
                  : countries.first;
          final picked = await showCountryPickDialog(
            context,
            countryCodes: countries,
            selected: preselect,
          );
          if (picked == null || !mounted) {
            setState(() => _submitting = false);
            return;
          }
          countryCode = picked;
        }

        // Options DISPONIBLES du pays choisi (collecteur non bloqué). Si le pays
        // a des options mais qu'aucune n'est disponible (tous les collecteurs
        // ont atteint leur quota) → paiements en maintenance pour ce pays.
        final countryOptions = allOptions
            .where((o) => o.countryCode == countryCode && o.available)
            .toList();
        if (!mounted) return;
        if (countryOptions.isEmpty) {
          setState(() => _submitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Le système de paiement de votre pays est en maintenance. '
                'Réessaie plus tard.',
              ),
            ),
          );
          return;
        }
        final selected = await context.push<CompetitionPaymentOption>(
          UserRoutes.paymentMethodPicker,
          extra: PaymentPickerArgs(
            amountXaf: widget.entryFeeXaf,
            currency: widget.currency,
            contextLabel: widget.competitionName,
            options: countryOptions,
          ),
        );
        if (selected == null || !mounted) {
          setState(() => _submitting = false);
          return;
        }
        final operator = PaymentOperator.fromOption(selected);
        if (!mounted) return;
        // `push` et NON `go` : `go` remplace toute la pile, il ne reste alors
        // rien sous la page de paiement et le bouton Retour système QUITTE
        // l'app. `push` garde cet écran dessous — Retour ramène au récap
        // d'inscription, ce qu'attend le joueur qui se ravise.
        // (La page de paiement fait elle-même `go` vers le suivi une fois payé :
        // là, remplacer la pile est voulu — on ne revient pas payer deux fois.)
        await context.push(
          UserRoutes.paymentMomoDetails,
          extra: PaymentMomoArgs(
            operator: operator,
            amountXaf: widget.entryFeeXaf,
            currency: widget.currency,
            competitionId: widget.competitionId,
            competitionName: widget.competitionName,
          ),
        );
        // Cet écran SURVIT sous la page de paiement (c'est tout l'objet du
        // `push`) : au retour, il faut relâcher `_submitting`, sinon le joueur
        // qui se ravise retrouve son bouton bloqué en chargement. Avec `go` la
        // page était détruite, la question ne se posait pas.
        if (!mounted) return;
        setState(() => _submitting = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.regConfirmErrorPrefix}$e')),
      );
    }
  }

  String _blockMessage(AppLocalizations l10n, PaidRegistrationBlock b) =>
      switch (b) {
        PaidRegistrationBlock.closed => l10n.regPrecheckClosed,
        PaidRegistrationBlock.full => l10n.regPrecheckFull,
        PaidRegistrationBlock.inactive => l10n.regPrecheckInactive,
        PaidRegistrationBlock.alreadyRegistered =>
          l10n.regPrecheckAlreadyRegistered,
        PaidRegistrationBlock.paymentPending => l10n.regPrecheckPaymentPending,
      };
}
