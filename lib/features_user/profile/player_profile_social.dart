part of 'player_profile_page.dart';

/// Phase 13 — Section "Mes amis" dans le tab profil. Affiche un compteur
/// total d'amis acceptés + un badge si demandes pending entrantes ;
/// tap → /friends. Le badge utilise un stream realtime de la table
/// `friendships` pour se mettre à jour sans navigation.
class _FriendsSection extends ConsumerWidget {
  const _FriendsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final pendingAsync = ref.watch(incomingFriendRequestsCountProvider);
    final friendsAsync = ref.watch(acceptedFriendsProvider);

    final pending = pendingAsync.maybeWhen(data: (v) => v, orElse: () => 0);
    final friendsCount =
        friendsAsync.maybeWhen(data: (v) => v.length, orElse: () => 0);

    return ArenaRowGroup(
      children: [
        ArenaListRow(
          icon: Icons.people_outline,
          title: l10n.playerProfileFriendsTitle,
          subtitle: friendsCount == 0
              ? l10n.playerProfileNoFriends
              : friendsCount > 1
                  ? l10n.playerProfileFriendsCountPlural(friendsCount)
                  : l10n.playerProfileFriendsCountSingular(friendsCount),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pending > 0) ...[
                _PendingBadge(count: pending),
                const SizedBox(width: ArenaSpacing.sm),
              ],
              const Icon(Icons.chevron_right, color: ArenaColors.silver),
            ],
          ),
          onTap: () => context.push(UserRoutes.friends),
        ),
      ],
    );
  }
}

class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: ArenaColors.danger,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: ArenaTypography.labelSmall.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

enum _Outcome { win, loss, draw }

/// Item 2 prompt 2026-05-19 — Badge parrainage sur la page Profil.
///
/// Montre : code parrainage (tap to copy) + nombre de filleuls actifs +
/// rappel du perk "accès auto aux compétitions gratuites à récompense
/// conditionnée" pour les users qui atteignent le quota requis par la
/// compétition. La logique de gating elle-même vit côté DB (trigger
/// `enforce_referral_quota_on_registration`) ; ce badge n'est qu'un
/// indicateur informatif.
class _ReferralBadgeCard extends ConsumerWidget {
  const _ReferralBadgeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final codeAsync = ref.watch(myReferralCodeProvider);
    final countAsync = ref.watch(myReferralCountProvider);

    final code = codeAsync.valueOrNull;
    final count = countAsync.valueOrNull ?? 0;

    return ArenaSurface(
      accent: ArenaColors.tierGoldWarm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const ArenaIconTile(
                icon: Icons.group_add_outlined,
                color: ArenaColors.tierGoldWarm,
                size: 44,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.playerProfileReferralTitle,
                      style: ArenaText.section,
                    ),
                    Text(
                      count > 1
                          ? l10n.playerProfileReferralCountPlural(count)
                          : l10n.playerProfileReferralCountSingular(count),
                      style: ArenaText.h3
                          .copyWith(color: ArenaColors.tierGoldWarm),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          if (code != null && code.isNotEmpty)
            InkWell(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.playerProfileReferralCodeCopied),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
              borderRadius: BorderRadius.circular(ArenaRadius.md),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: ArenaSpacing.md,
                  vertical: ArenaSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: ArenaColors.void_,
                  borderRadius: BorderRadius.circular(ArenaRadius.md),
                  border: Border.all(color: ArenaColors.tierGoldWarm),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          code,
                          style: ArenaText.roomCode.copyWith(
                            color: ArenaColors.tierGoldWarm,
                          ),
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.copy_outlined,
                      size: 18,
                      color: ArenaColors.tierGoldWarm,
                    ),
                  ],
                ),
              ),
            )
          else
            Text(
              l10n.playerProfileReferralCodeGenerating,
              style: ArenaText.bodyMuted,
            ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            l10n.playerProfileReferralExplainer,
            style: ArenaText.bodyMuted.copyWith(color: ArenaColors.pearl),
          ),
        ],
      ),
    );
  }
}

/// Solde « compétitions gratuites avec récompense ». Masqué tant que le solde
/// est inconnu (chargement, ou serveur pas encore migré).
class _FreeRewardCreditsSection extends ConsumerWidget {
  const _FreeRewardCreditsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(myFreeRewardCreditsProvider).valueOrNull;
    if (balance == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.lg),
      child: FreeRewardCreditsCard(
        balance: balance,
        onGift: () => showFreeCreditsGiftDialog(context, balance: balance),
        onHistory: () => context.push(UserRoutes.freeCreditsHistory),
      ),
    );
  }
}
