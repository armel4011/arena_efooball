import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_scope_banner.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/gift_claim_admin.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Finance · Lots physiques (console Windows) — même file que le mobile
/// ([adminGiftClaimsProvider]) : adresse du gagnant, expédition, livraison,
/// prolongation, annulation. La RLS limite aux pays de l'admin.
class DesktopGiftClaimsPage extends ConsumerStatefulWidget {
  const DesktopGiftClaimsPage({super.key});

  @override
  ConsumerState<DesktopGiftClaimsPage> createState() =>
      _DesktopGiftClaimsPageState();
}

class _DesktopGiftClaimsPageState extends ConsumerState<DesktopGiftClaimsPage> {
  bool _todoOnly = true;

  @override
  Widget build(BuildContext context) {
    final claims = ref.watch(adminGiftClaimsProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    return DeskPage(
      title: 'LOTS PHYSIQUES',
      orb: ArenaVisuals.winnings,
      actions: [
        DeskPill(
          label: 'À traiter',
          selected: _todoOnly,
          color: ArenaColors.tierGoldWarm,
          onChanged: (_) => setState(() => _todoOnly = true),
        ),
        DeskPill(
          label: 'Tous',
          selected: !_todoOnly,
          color: ArenaColors.tierGoldWarm,
          onChanged: (_) => setState(() => _todoOnly = false),
        ),
        DeskRefresh(onPressed: () => ref.invalidate(adminGiftClaimsProvider)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (adminHasCountryScope(profile))
            DesktopScopeBanner(profile: profile),
          Expanded(
            child: claims.when(
              loading: () => const Center(child: ProgressRing()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: InfoBar(
                  title: const Text('Impossible de charger les lots'),
                  content: Text(arenaErrorMessage(e)),
                  severity: InfoBarSeverity.error,
                ),
              ),
              data: (all) {
                final list = _todoOnly ? giftClaimsTodo(all) : all;
                if (list.isEmpty) {
                  return const DeskEmpty(
                    color: ArenaColors.statusOk,
                    message: 'Aucun lot à traiter.',
                  );
                }
                return ListView(
                  padding: kDeskListPadding,
                  children: [
                    DeskGrid(
                      children: [
                        for (final c in list) _GiftClaimDeskCard(claim: c),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _GiftClaimDeskCard extends ConsumerWidget {
  const _GiftClaimDeskCard({required this.claim});

  final GiftClaim claim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = giftClaimActionsFor(claim.status);
    final urgent = claim.status == GiftClaimStatus.deliveryRequested;
    final accent = urgent ? ArenaColors.statusWarn : ArenaColors.tierGoldWarm;
    final shipping = giftClaimShippingText(claim);
    return DeskCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeskName(claim.gift.title, maxLines: 2),
          Text(
            '${claim.rank}e place · ${claim.competitionName ?? '—'} · '
            '${claim.countryCode}',
            style: deskMuted,
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Align(
            alignment: Alignment.centerLeft,
            child: DeskBadge(
              giftClaimStatusLabelFr(claim.status).toUpperCase(),
              color: accent,
            ),
          ),
          const SizedBox(height: ArenaSpacing.md),
          DeskFacts(
            [
              ('Gagnant', claim.winnerUsername ?? claim.userId),
              if (claim.status == GiftClaimStatus.awaitingWinner ||
                  claim.status == GiftClaimStatus.expired)
                ('Échéance', giftClaimDateFr(claim.deadlineAt)),
              if (claim.gift.allowsCashAlternative)
                (
                  'Équivalent argent',
                  '${adminMoney(claim.gift.cashAlternative!)} '
                      '${claim.currency}',
                ),
              if (claim.shippedAt != null)
                ('Expédié le', giftClaimDateFr(claim.shippedAt!)),
              if (claim.deliveredAt != null)
                ('Livré le', giftClaimDateFr(claim.deliveredAt!)),
              if (claim.adminNote != null) ('Note', claim.adminNote!),
            ],
            mono: false,
          ),
          if (claim.hasAddress) ...[
            const SizedBox(height: ArenaSpacing.md),
            Text('ADRESSE DE LIVRAISON', style: deskOverline),
            const SizedBox(height: ArenaSpacing.xs),
            SelectableText(shipping, style: deskBody),
            const SizedBox(height: ArenaSpacing.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: DeskButton(
                label: 'Copier pour le livreur',
                icon: FluentIcons.copy,
                solid: false,
                color: ArenaColors.signalBlue,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: shipping));
                  if (!context.mounted) return;
                  await _showResult(context, 'Adresse copiée.', isError: false);
                },
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: ArenaSpacing.lg),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final a in actions)
                  DeskButton(
                    label: giftClaimActionLabelFr(a),
                    solid: a != GiftClaimAdminAction.extend,
                    color: switch (a) {
                      GiftClaimAdminAction.cancel => ArenaColors.neonRed,
                      GiftClaimAdminAction.extend => ArenaColors.signalBlue,
                      _ => ArenaColors.statusOk,
                    },
                    onPressed: () => _run(context, ref, a),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    GiftClaimAdminAction action,
  ) async {
    final input = await _askActionInput(context, action, claim);
    if (input == null || !context.mounted) return;
    try {
      await ref.read(giftClaimRepositoryProvider).adminUpdate(
            claimId: claim.id,
            action: action,
            note: input.note,
            extraDays: input.days,
          );
      ref.invalidate(adminGiftClaimsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Lot mis à jour.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }
}

Future<({String? note, int? days})?> _askActionInput(
  BuildContext context,
  GiftClaimAdminAction action,
  GiftClaim claim,
) async {
  final note = TextEditingController();
  final days = TextEditingController(text: '7');
  String? error;
  final result = await showDialog<({String? note, int? days})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => ContentDialog(
        style: deskDialogStyle,
        title: Text(giftClaimActionLabelFr(action)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(claim.gift.title, style: deskMuted),
            const SizedBox(height: ArenaSpacing.md),
            if (giftClaimActionNeedsDays(action)) ...[
              TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: days,
                placeholder: 'Jours supplémentaires (1 à 60)',
              ),
              const SizedBox(height: ArenaSpacing.sm),
            ],
            TextBox(
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              controller: note,
              maxLength: 300,
              maxLines: 3,
              placeholder: giftClaimActionNeedsNote(action)
                  ? 'Raison (envoyée au gagnant)'
                  : 'Note pour le gagnant (facultatif)',
            ),
            if (error != null) ...[
              const SizedBox(height: ArenaSpacing.sm),
              Text(
                error!,
                style: deskBody.copyWith(color: deskLight(ArenaColors.neonRed)),
              ),
            ],
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final n = note.text.trim();
              int? d;
              if (giftClaimActionNeedsDays(action)) {
                d = parseGiftExtraDays(days.text);
                if (d == null) {
                  setState(
                    () => error = 'Entre un nombre de jours entre 1 et 60.',
                  );
                  return;
                }
              }
              if (giftClaimActionNeedsNote(action) && n.isEmpty) {
                setState(() => error = 'La raison est obligatoire.');
                return;
              }
              Navigator.of(ctx).pop((note: n.isEmpty ? null : n, days: d));
            },
            child: const Text('Confirmer'),
          ),
        ],
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    note.dispose();
    days.dispose();
  });
  return result;
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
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
