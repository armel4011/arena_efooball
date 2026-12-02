import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits.dart'
    show parseFreeCreditsInput;
import 'package:arena/features_admin/super_admin/super_admin_free_credits_history.dart'
    show FreeCreditsHistoryList;
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Console Windows : historique des compétitions gratuites avec récompense
/// d'un joueur (`/super/free-credits/:userId`) + ajout de crédits (2FA).
class DesktopFreeCreditsHistoryPage extends ConsumerStatefulWidget {
  const DesktopFreeCreditsHistoryPage({
    required this.userId,
    this.username,
    super.key,
  });

  final String userId;
  final String? username;

  @override
  ConsumerState<DesktopFreeCreditsHistoryPage> createState() =>
      _DesktopFreeCreditsHistoryPageState();
}

class _DesktopFreeCreditsHistoryPageState
    extends ConsumerState<DesktopFreeCreditsHistoryPage> {
  String? _success;
  String? _error;

  String get _name => widget.username ?? 'ce joueur';

  Future<void> _add() async {
    final amount = await showDialog<int>(
      context: context,
      builder: (_) => const _AddCreditsDialog(),
    );
    if (amount == null || !mounted) return;
    final ok = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Crédits gratuits +$amount pour $_name',
    );
    if (!ok || !mounted) return;
    try {
      final next = await ref.read(freeRewardCreditsRepositoryProvider).adjust(
            playerId: widget.userId,
            delta: amount,
            note: 'ajout super-admin',
          );
      ref
        ..invalidate(playerFreeRewardCreditsProvider(widget.userId))
        ..invalidate(playerFreeRewardCreditMovesProvider(widget.userId));
      if (mounted) {
        setState(() {
          _error = null;
          _success = '+$amount ajouté(s) à $_name : solde $next.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _success = null;
          _error = arenaErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: widget.username == null
          ? 'HISTORIQUE'
          : 'HISTORIQUE · ${widget.username}',
      child: FreeCreditsHistoryList(
        userId: widget.userId,
        padding: kDeskListPadding,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DeskButton(
              label: 'Ajouter des crédits',
              icon: FluentIcons.add,
              color: ArenaColors.statusOk,
              onPressed: _add,
            ),
            if (_success != null) ...[
              const SizedBox(height: ArenaSpacing.sm),
              InfoBar(
                title: const Text('OK'),
                content: Text(_success!),
                severity: InfoBarSeverity.success,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: ArenaSpacing.sm),
              InfoBar(
                title: const Text('Erreur'),
                content: Text(_error!),
                severity: InfoBarSeverity.error,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddCreditsDialog extends StatefulWidget {
  const _AddCreditsDialog();

  @override
  State<_AddCreditsDialog> createState() => _AddCreditsDialogState();
}

class _AddCreditsDialogState extends State<_AddCreditsDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseFreeCreditsInput(_ctrl.text, addOnly: true);
    if (v == null) {
      setState(() => _error = 'Entre un nombre entre 1 et 1000.');
      return;
    }
    Navigator.of(context).pop(v);
  }

  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      title: const Text('Ajouter des crédits'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextBox(
            controller: _ctrl,
            placeholder: 'Nombre de compétitions gratuites à ajouter',
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              _error!,
              style: ArenaText.bodyMuted.copyWith(color: ArenaColors.neonRed),
            ),
          ],
        ],
      ),
      actions: [
        Button(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Ajouter')),
      ],
    );
  }
}

/// Solde « compétitions gratuites avec récompense » d'un joueur, pour sa fiche
/// dans la console (masqué tant qu'il est inconnu). Le détail et l'ajout sont
/// sur l'écran historique.
class DeskFreeCreditsBadge extends ConsumerWidget {
  const DeskFreeCreditsBadge({required this.playerId, super.key});

  final String playerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance =
        ref.watch(playerFreeRewardCreditsProvider(playerId)).valueOrNull;
    if (balance == null) return const SizedBox.shrink();
    return Text(
      '🎁 Gratuites : $balance',
      style: deskMuted.copyWith(
        color: balance > 0 ? ArenaColors.statusOk : ArenaColors.statusWarn,
      ),
    );
  }
}
