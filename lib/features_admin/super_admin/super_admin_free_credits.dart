import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/auth_admin/widgets/totp_gate.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Lit la saisie d'un nombre de crédits. [addOnly] : entier > 0 uniquement
/// (ajout) ; sinon entier signé non nul (correction). `null` si invalide.
int? parseFreeCreditsInput(String raw, {required bool addOnly}) {
  final v = int.tryParse(raw.trim().replaceAll('+', ''));
  if (v == null || v == 0 || v.abs() > 1000) return null;
  if (addOnly && v < 0) return null;
  return v;
}

/// Flux super-admin commun : saisie → 2FA → RPC
/// `admin_adjust_free_reward_credits` (tracé dans l'historique) → rafraîchit
/// solde et historique du joueur.
Future<void> adjustFreeCreditsFlow(
  BuildContext context,
  WidgetRef ref, {
  required String playerId,
  required String username,
  required bool addOnly,
}) async {
  final delta = await showDialog<int>(
    context: context,
    builder: (_) => FreeCreditsAdjustDialog(addOnly: addOnly),
  );
  if (delta == null || !context.mounted) return;
  final totpOk = await TotpGate.confirm(
    context,
    ref,
    reason: 'Crédits gratuits ${delta > 0 ? '+' : ''}$delta pour $username',
  );
  if (!totpOk || !context.mounted) return;
  try {
    final next = await ref.read(freeRewardCreditsRepositoryProvider).adjust(
          playerId: playerId,
          delta: delta,
          note: addOnly ? 'ajout super-admin' : 'correction super-admin',
        );
    ref
      ..invalidate(playerFreeRewardCreditsProvider(playerId))
      ..invalidate(playerFreeRewardCreditMovesProvider(playerId));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$username : solde $next.')),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
    );
  }
}

/// Fiche joueur super-admin : solde « compétitions gratuites avec récompense »,
/// bouton « + AJOUTER », historique et correction (±). Rien n'est affiché si
/// le solde est inconnu.
class SuperAdminFreeCreditsLine extends ConsumerWidget {
  const SuperAdminFreeCreditsLine({
    required this.playerId,
    required this.username,
    super.key,
  });

  final String playerId;
  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance =
        ref.watch(playerFreeRewardCreditsProvider(playerId)).valueOrNull;
    if (balance == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '🎁 Gratuites avec récompense : $balance',
                style: ArenaText.bodyMuted.copyWith(
                  color: balance > 0
                      ? ArenaColors.statusOk
                      : ArenaColors.statusWarn,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Historique',
              icon: const Icon(Icons.history, color: ArenaColors.bone),
              onPressed: () => context.push(
                AdminRoutes.superFreeCreditsHistoryPath(playerId, username),
              ),
            ),
            IconButton(
              tooltip: 'Corriger le solde',
              icon: const Icon(Icons.edit_outlined, color: ArenaColors.bone),
              onPressed: () => adjustFreeCreditsFlow(
                context,
                ref,
                playerId: playerId,
                username: username,
                addOnly: false,
              ),
            ),
          ],
        ),
        ArenaButton(
          label: '+ AJOUTER DES CRÉDITS',
          variant: ArenaButtonVariant.success,
          fullWidth: true,
          onPressed: () => adjustFreeCreditsFlow(
            context,
            ref,
            playerId: playerId,
            username: username,
            addOnly: true,
          ),
        ),
        const SizedBox(height: ArenaSpacing.xs),
      ],
    );
  }
}

/// Saisie du nombre de crédits : ajout (> 0) ou correction (±).
class FreeCreditsAdjustDialog extends StatefulWidget {
  const FreeCreditsAdjustDialog({required this.addOnly, super.key});

  final bool addOnly;

  @override
  State<FreeCreditsAdjustDialog> createState() =>
      _FreeCreditsAdjustDialogState();
}

class _FreeCreditsAdjustDialogState extends State<FreeCreditsAdjustDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseFreeCreditsInput(_ctrl.text, addOnly: widget.addOnly);
    if (v == null) {
      setState(
        () => _error = widget.addOnly
            ? 'Entre un nombre entre 1 et 1000.'
            : 'Entre un nombre non nul entre -1000 et 1000.',
      );
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: ArenaColors.surface,
      title: Text(
        widget.addOnly ? 'Ajouter des crédits' : 'Corriger le solde',
        style: ArenaText.h3,
      ),
      content: ArenaTextField(
        controller: _ctrl,
        label: widget.addOnly
            ? 'Nombre de compétitions gratuites à ajouter'
            : 'Ajout (+3) ou retrait (-2)',
        errorText: _error,
        keyboardType: TextInputType.numberWithOptions(
          signed: !widget.addOnly,
        ),
      ),
      actions: [
        ArenaButton(
          label: 'Annuler',
          variant: ArenaButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        ArenaButton(
          label: widget.addOnly ? 'Ajouter' : 'Valider',
          onPressed: _submit,
        ),
      ],
    );
  }
}
