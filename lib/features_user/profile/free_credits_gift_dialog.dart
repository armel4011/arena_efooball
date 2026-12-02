import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/data/repositories/friends_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ouvre le dialogue « Offrir à un ami » (compétitions gratuites avec
/// récompense). Le serveur vérifie l'amitié, le solde et le plafond.
Future<void> showFreeCreditsGiftDialog(
  BuildContext context, {
  required int balance,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => FreeCreditsGiftDialog(balance: balance),
  );
}

class FreeCreditsGiftDialog extends ConsumerStatefulWidget {
  const FreeCreditsGiftDialog({required this.balance, super.key});

  final int balance;

  @override
  ConsumerState<FreeCreditsGiftDialog> createState() =>
      _FreeCreditsGiftDialogState();
}

class _FreeCreditsGiftDialogState extends ConsumerState<FreeCreditsGiftDialog> {
  Profile? _friend;
  int _amount = 1;
  bool _sending = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final friends = [
      for (final (_, p)
          in ref.watch(acceptedFriendsProvider).valueOrNull ?? const <Never>[])
        p,
    ];

    return AlertDialog(
      backgroundColor: ArenaColors.surface,
      title: Text(l10n.freeCreditsGiftTitle, style: ArenaText.h3),
      content: SizedBox(
        width: 360,
        child: friends.isEmpty
            ? Text(l10n.freeCreditsGiftNoFriends, style: ArenaText.bodyMuted)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final f in friends)
                          ListTile(
                            dense: true,
                            title: Text(f.username, style: ArenaText.body),
                            trailing: _friend?.id == f.id
                                ? const Icon(
                                    Icons.check_circle,
                                    color: ArenaColors.statusOk,
                                  )
                                : null,
                            onTap: () => setState(() => _friend = f),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l10n.freeCreditsGiftAmount(_amount),
                          style: ArenaText.body,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove, color: ArenaColors.bone),
                        onPressed: _amount > 1
                            ? () => setState(() => _amount--)
                            : null,
                      ),
                      IconButton(
                        icon: const Icon(Icons.add, color: ArenaColors.bone),
                        onPressed: _amount < widget.balance
                            ? () => setState(() => _amount++)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
      ),
      actions: [
        ArenaButton(
          label: l10n.regConfirmCancel,
          variant: ArenaButtonVariant.ghost,
          onPressed: () => Navigator.of(context).pop(),
        ),
        ArenaButton(
          label: l10n.freeCreditsGiftConfirm,
          isLoading: _sending,
          onPressed: _friend == null || _sending ? null : _send,
        ),
      ],
    );
  }

  Future<void> _send() async {
    final friend = _friend;
    if (friend == null) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await ref
          .read(freeRewardCreditsRepositoryProvider)
          .transfer(friendId: friend.id, amount: _amount);
      ref.invalidate(myFreeRewardCreditsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.freeCreditsGiftDone(_amount, friend.username)),
          backgroundColor: ArenaColors.statusOk,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      messenger.showSnackBar(
        SnackBar(content: Text(arenaErrorMessage(e))),
      );
    }
  }
}
