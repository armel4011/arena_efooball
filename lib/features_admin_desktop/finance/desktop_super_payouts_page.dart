import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/payout_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_scope_banner.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/payment_labels.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Au-delà de N jours après réclamation sans versement, on signale un retard.
const _slaOverdueDays = 3;

/// Finance · SA — Versements de gains P2P (desktop). Port fidèle de
/// `super_admin_payouts_page` (mobile) — distinct de la *validation* des
/// payouts (`DesktopPayoutsPage`). Deux sections :
///   • À VERSER — payouts réclamés (prêts à payer) → `markPaid`.
///   • À GÉNÉRER — compétitions terminées avec gains sans payouts → `generate`.
class DesktopSuperPayoutsPage extends ConsumerStatefulWidget {
  const DesktopSuperPayoutsPage({super.key});

  @override
  ConsumerState<DesktopSuperPayoutsPage> createState() =>
      _DesktopSuperPayoutsPageState();
}

class _DesktopSuperPayoutsPageState
    extends ConsumerState<DesktopSuperPayoutsPage> {
  int _tab = 0; // 0 = À verser, 1 = À générer

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    return DeskPage(
      title: 'VERSEMENTS',
      orb: ArenaVisuals.winnings,
      actions: [
        DeskRefresh(
          onPressed: () {
            ref
              ..invalidate(pendingPayoutsProvider)
              ..invalidate(competitionsPendingPayoutProvider);
          },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adminHasCountryScope(profile))
            DesktopScopeBanner(profile: profile),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Wrap(
              spacing: ArenaSpacing.sm,
              runSpacing: ArenaSpacing.sm,
              children: [
                DeskPill(
                  label: 'À verser',
                  selected: _tab == 0,
                  color: ArenaColors.tierGoldWarm,
                  onChanged: (_) => setState(() => _tab = 0),
                ),
                DeskPill(
                  label: 'À générer',
                  selected: _tab == 1,
                  color: ArenaColors.tierGoldWarm,
                  onChanged: (_) => setState(() => _tab = 1),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0 ? const _ToPayList() : const _ToGenerateList(),
          ),
        ],
      ),
    );
  }
}

// ─── À VERSER ────────────────────────────────────────────────────────

class _ToPayList extends ConsumerWidget {
  const _ToPayList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pendingPayoutsProvider);
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => _error(e),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            icon: FluentIcons.money,
            message: 'Aucun versement en attente.',
          );
        }
        return DeskGridList(
          itemCount: list.length,
          itemBuilder: (_, i) => _PayoutCard(
            payout: list[i],
            onPaid: () => _markPaid(context, ref, list[i]),
          ),
        );
      },
    );
  }

  Future<void> _markPaid(
    BuildContext context,
    WidgetRef ref,
    PayoutRecord payout,
  ) async {
    final ok = await _confirm(
      context,
      title: 'Confirmer le versement ?',
      body: 'Confirme avoir versé ${adminMoney(payout.amountLocal)} '
          '${payout.currency} sur le ${paymentMethodLabel(payout.payeeMethod)} '
          '${payout.payeePhone ?? "—"}.',
      confirmLabel: 'Marquer payé',
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(payoutRepositoryProvider).markPaid(payout.id);
      ref.invalidate(pendingPayoutsProvider);
      if (!context.mounted) return;
      await _info(context, 'Versement marqué payé · gagnant notifié.');
    } catch (e) {
      if (!context.mounted) return;
      await _info(context, _scopeAwareError(e), isError: true);
    }
  }
}

// ─── À GÉNÉRER ───────────────────────────────────────────────────────

class _ToGenerateList extends ConsumerWidget {
  const _ToGenerateList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(competitionsPendingPayoutProvider);
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => _error(e),
      data: (list) {
        if (list.isEmpty) {
          return const DeskEmpty(
            icon: FluentIcons.completed,
            message: 'Toutes les compétitions sont réglées.',
          );
        }
        return DeskGridList(
          itemCount: list.length,
          itemBuilder: (_, i) => _CompetitionToSettleCard(
            comp: list[i],
            onGenerate: () => _generate(context, ref, list[i]),
          ),
        );
      },
    );
  }

  Future<void> _generate(
    BuildContext context,
    WidgetRef ref,
    PendingPayoutCompetition comp,
  ) async {
    final ok = await _confirm(
      context,
      title: 'Générer les versements ?',
      body: 'Crée une ligne de versement pour chaque gagnant de '
          '« ${comp.name} » selon le classement final. Nécessite que le '
          'classement soit publié.',
      confirmLabel: 'Générer',
    );
    if (ok != true || !context.mounted) return;
    try {
      final n = await ref.read(payoutRepositoryProvider).generate(comp.id);
      ref
        ..invalidate(competitionsPendingPayoutProvider)
        ..invalidate(pendingPayoutsProvider);
      if (!context.mounted) return;
      await _info(context, '$n versement(s) généré(s) — gagnants notifiés.');
    } catch (e) {
      if (!context.mounted) return;
      await _info(context, _scopeAwareError(e), isError: true);
    }
  }
}

/// Un rejet 42501 des RPC `generate_payouts`/`mark_payout_paid` = action
/// hors périmètre (pays/section) de l'admin → message dédié.
String _scopeAwareError(Object e) {
  if (e is PostgrestException && e.code == '42501') {
    return 'Action hors de votre périmètre.';
  }
  return arenaErrorMessage(e);
}

// ─── Cartes ──────────────────────────────────────────────────────────

class _PayoutCard extends StatelessWidget {
  const _PayoutCard({required this.payout, required this.onPaid});

  final PayoutRecord payout;
  final VoidCallback onPaid;

  @override
  Widget build(BuildContext context) {
    final claimed = payout.isClaimed;
    final overdue = claimed &&
        payout.claimedAt != null &&
        DateTime.now().difference(payout.claimedAt!).inDays >= _slaOverdueDays;
    return DesktopUltraCard(
      accent: overdue ? ArenaColors.neonRed : ArenaColors.tierGoldWarm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  payout.competitionName ??
                      'Compétition ${_shortId(payout.competitionId)}',
                  style: ArenaText.h3.copyWith(fontSize: 15),
                ),
              ),
              if (overdue) ...[
                const DeskBadge('⏱ RETARD', color: ArenaColors.neonRed),
                const SizedBox(width: 6),
              ],
              DeskBadge(
                claimed ? 'À PAYER' : 'NON RÉCLAMÉ',
                color: claimed ? ArenaColors.statusOk : ArenaColors.statusWarn,
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text('Montant', style: deskMuted),
          DeskAmount(
            '${adminMoney(payout.amountLocal)} ${payout.currency}',
            color: ArenaColors.tierGoldWarm,
            size: 68,
          ),
          const SizedBox(height: ArenaSpacing.md),
          DeskFacts([
            if (payout.rank != null) ('Rang', '${payout.rank}'),
            ('Méthode', paymentMethodLabel(payout.payeeMethod)),
            ('Numéro retrait', payout.payeePhone ?? '—'),
            if (claimed && payout.claimedAt != null)
              (
                'Réclamé le',
                DateFormat('dd/MM/yyyy').format(payout.claimedAt!.toLocal()),
              ),
            (
              'Référence',
              'PAYOUT-${payout.id.substring(0, 8).toUpperCase()}',
            ),
          ]),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.xl),
          if (claimed)
            DeskButton(
              label: '✓ Marquer payé',
              color: ArenaColors.statusOk,
              large: true,
              expand: true,
              onPressed: onPaid,
            )
          else
            Text(
              'En attente que le gagnant réclame (saisie de son numéro).',
              style: deskBody,
            ),
        ],
      ),
    );
  }
}

class _CompetitionToSettleCard extends StatelessWidget {
  const _CompetitionToSettleCard({
    required this.comp,
    required this.onGenerate,
  });

  final PendingPayoutCompetition comp;
  final VoidCallback onGenerate;

  @override
  Widget build(BuildContext context) {
    return DesktopUltraCard(
      accent: ArenaColors.tierGoldWarm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeskName(comp.name, size: 30, maxLines: 2),
          const SizedBox(height: ArenaSpacing.md),
          Text(
            'Cagnotte : ',
            style: deskMuted,
          ),
          DeskAmount(
            '${adminMoney(comp.prizePoolLocal)} ${comp.currency}',
            color: ArenaColors.tierGoldWarm,
            size: 68,
          ),
          const Spacer(),
          const SizedBox(height: ArenaSpacing.xl),
          DeskButton(
            label: '💰 Générer les versements',
            color: ArenaColors.tierGoldWarm,
            large: true,
            expand: true,
            onPressed: onGenerate,
          ),
        ],
      ),
    );
  }
}

// ─── Helpers UI ──────────────────────────────────────────────────────

Widget _error(Object e) => Padding(
      padding: const EdgeInsets.all(24),
      child: InfoBar(
        title: const Text('Erreur'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
    );



Future<bool?> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
      title: Text(title),
      content: Text(body),
      actions: [
        Button(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}

Future<void> _info(
  BuildContext context,
  String message, {
  bool isError = false,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}

String _shortId(String id) =>
    id.length <= 8 ? id : id.substring(0, 8).toUpperCase();

// _methodLabel → paymentMethodLabel (features_shared/admin/payment_labels.dart)
