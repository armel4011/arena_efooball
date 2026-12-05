import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/gift_claim_repository.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/admin/gift_claim_admin.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/admin_scope_banner.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lots physiques (admin mobile) : suivi des lots gagnés — adresse du
/// gagnant, expédition, livraison, prolongation du délai, annulation.
/// La RLS limite la liste aux pays de l'admin (section « versements »).
class AdminGiftClaimsPage extends ConsumerStatefulWidget {
  const AdminGiftClaimsPage({super.key});

  @override
  ConsumerState<AdminGiftClaimsPage> createState() =>
      _AdminGiftClaimsPageState();
}

class _AdminGiftClaimsPageState extends ConsumerState<AdminGiftClaimsPage> {
  bool _todoOnly = true;

  @override
  Widget build(BuildContext context) {
    final claims = ref.watch(adminGiftClaimsProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    return Scaffold(
      appBar: const ArenaAppBar(title: 'LOTS PHYSIQUES'),
      body: ArenaScreenBackground(
        accent: ArenaColors.tierGoldWarm,
        child: SafeArea(
          child: claims.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Text(
                'Erreur de chargement : ${arenaErrorMessage(e)}',
                style: ArenaText.bodyMuted,
              ),
            ),
            data: (all) {
              final list = _todoOnly ? giftClaimsTodo(all) : all;
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(adminGiftClaimsProvider);
                  await ref.read(adminGiftClaimsProvider.future);
                },
                child: ListView(
                  padding: const EdgeInsets.all(ArenaSpacing.lg),
                  children: [
                    if (adminHasCountryScope(profile)) ...[
                      AdminScopeBanner(profile: profile),
                      const SizedBox(height: ArenaSpacing.md),
                    ],
                    Wrap(
                      spacing: ArenaSpacing.sm,
                      children: [
                        ChoiceChip(
                          label: const Text('À traiter'),
                          selected: _todoOnly,
                          onSelected: (_) => setState(() => _todoOnly = true),
                        ),
                        ChoiceChip(
                          label: const Text('Tous'),
                          selected: !_todoOnly,
                          onSelected: (_) => setState(() => _todoOnly = false),
                        ),
                      ],
                    ),
                    const SizedBox(height: ArenaSpacing.md),
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(ArenaSpacing.lg),
                        child: Text(
                          'Aucun lot à traiter.',
                          style: ArenaText.bodyMuted,
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      for (final c in list) ...[
                        _GiftClaimAdminCard(claim: c),
                        const SizedBox(height: ArenaSpacing.md),
                      ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GiftClaimAdminCard extends ConsumerWidget {
  const _GiftClaimAdminCard({required this.claim});

  final GiftClaim claim;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = giftClaimActionsFor(claim.status);
    final urgent = claim.status == GiftClaimStatus.deliveryRequested;
    final accent = urgent ? ArenaColors.statusWarn : null;
    final shipping = giftClaimShippingText(claim);
    return ArenaSurface(
      accent: accent,
      edgeWidth: urgent ? 2 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(claim.gift.title, style: ArenaText.h3),
          Text(
            '${claim.rank}e place · ${claim.competitionName ?? '—'} · '
            '${claim.countryCode}',
            style: ArenaText.bodyMuted,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            giftClaimStatusLabelFr(claim.status).toUpperCase(),
            style: ArenaText.cta.copyWith(
              color: accent ?? ArenaColors.tierGoldWarm,
            ),
          ),
          Text(
            'Gagnant : ${claim.winnerUsername ?? claim.userId}',
            style: ArenaText.body,
          ),
          if (claim.status == GiftClaimStatus.awaitingWinner ||
              claim.status == GiftClaimStatus.expired)
            Text(
              'Échéance : ${giftClaimDateFr(claim.deadlineAt)}',
              style: ArenaText.bodyMuted,
            ),
          if (claim.gift.allowsCashAlternative)
            Text(
              'Équivalent argent permis : '
              '${adminMoney(claim.gift.cashAlternative!)} ${claim.currency}',
              style: ArenaText.bodyMuted,
            ),
          if (claim.hasAddress) ...[
            const SizedBox(height: ArenaSpacing.sm),
            SelectableText(shipping, style: ArenaText.body),
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: shipping));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Adresse copiée.')),
                );
              },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('Copier pour le livreur'),
            ),
          ],
          if (claim.adminNote != null)
            Text('Note : ${claim.adminNote}', style: ArenaText.bodyMuted),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Wrap(
              spacing: ArenaSpacing.sm,
              runSpacing: ArenaSpacing.sm,
              children: [
                for (final a in actions)
                  ArenaButton(
                    label: giftClaimActionLabelFr(a),
                    variant: a == GiftClaimAdminAction.cancel
                        ? ArenaButtonVariant.danger
                        : a == GiftClaimAdminAction.extend
                            ? ArenaButtonVariant.secondary
                            : ArenaButtonVariant.primary,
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
    final input = await showDialog<({String? note, int? days})>(
      context: context,
      builder: (c) => _ActionDialog(action: action, claim: claim),
    );
    if (input == null) return;
    try {
      await ref.read(giftClaimRepositoryProvider).adminUpdate(
            claimId: claim.id,
            action: action,
            note: input.note,
            extraDays: input.days,
          );
      ref.invalidate(adminGiftClaimsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lot mis à jour.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }
}

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({required this.action, required this.claim});

  final GiftClaimAdminAction action;
  final GiftClaim claim;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  final _note = TextEditingController();
  final _days = TextEditingController(text: '7');
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    _days.dispose();
    super.dispose();
  }

  void _confirm() {
    final a = widget.action;
    final note = _note.text.trim();
    int? days;
    if (giftClaimActionNeedsDays(a)) {
      days = parseGiftExtraDays(_days.text);
      if (days == null) {
        setState(() => _error = 'Entre un nombre de jours entre 1 et 60.');
        return;
      }
    }
    if (giftClaimActionNeedsNote(a) && note.isEmpty) {
      setState(() => _error = 'La raison est obligatoire.');
      return;
    }
    Navigator.of(context).pop((note: note.isEmpty ? null : note, days: days));
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.action;
    return AlertDialog(
      title: Text(giftClaimActionLabelFr(a)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.claim.gift.title, style: ArenaText.bodyMuted),
          if (giftClaimActionNeedsDays(a))
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Jours supplémentaires (1 à 60)',
              ),
            ),
          TextField(
            controller: _note,
            maxLength: 300,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: giftClaimActionNeedsNote(a)
                  ? 'Raison (envoyée au gagnant)'
                  : 'Note pour le gagnant (facultatif)',
            ),
          ),
          if (_error != null)
            Text(
              _error!,
              style: ArenaText.bodyMuted.copyWith(color: ArenaColors.neonRed),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        TextButton(onPressed: _confirm, child: const Text('Confirmer')),
      ],
    );
  }
}
