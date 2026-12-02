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

/// Fiche joueur super-admin : solde « compétitions gratuites avec récompense »
/// + correction manuelle (RPC `admin_adjust_free_reward_credits`, tracée dans
/// l'historique des mouvements). Rien n'est affiché si le solde est inconnu.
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
    return Row(
      children: [
        Expanded(
          child: Text(
            '🎁 Gratuites avec récompense : $balance',
            style: ArenaText.bodyMuted.copyWith(
              color:
                  balance > 0 ? ArenaColors.statusOk : ArenaColors.statusWarn,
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
          onPressed: () => _adjust(context, ref),
        ),
      ],
    );
  }

  Future<void> _adjust(BuildContext context, WidgetRef ref) async {
    final delta = await showDialog<int>(
      context: context,
      builder: (_) => const _AdjustDialog(),
    );
    if (delta == null || delta == 0 || !context.mounted) return;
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
            note: 'correction super-admin',
          );
      ref.invalidate(playerFreeRewardCreditsProvider(playerId));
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
}

class _AdjustDialog extends StatefulWidget {
  const _AdjustDialog();

  @override
  State<_AdjustDialog> createState() => _AdjustDialogState();
}

class _AdjustDialogState extends State<_AdjustDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: ArenaColors.surface,
      title: Text('Corriger le solde', style: ArenaText.h3),
      content: ArenaTextField(
        controller: _ctrl,
        label: 'Ajout (+3) ou retrait (-2)',
        keyboardType: const TextInputType.numberWithOptions(signed: true),
      ),
      actions: [
        ArenaButton(
          label: 'Annuler',
          variant: ArenaButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        ArenaButton(
          label: 'Valider',
          onPressed: () => Navigator.of(context)
              .pop(int.tryParse(_ctrl.text.trim().replaceAll('+', ''))),
        ),
      ],
    );
  }
}
