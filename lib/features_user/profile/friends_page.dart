import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/friendship.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/friends_repository.dart';
import 'package:arena/features_shared/avatar_palette.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_card.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/features_user/profile/country_line.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Phase 13 — Hub social `/friends`.
///
/// Trois onglets :
///   1. Amis        — liste accepted, action retirer/voir profil
///   2. Demandes    — pending entrantes (accept/refuse) + sortantes
///   3. Bloqués     — utilisateurs que `me` a bloqués, action débloquer
///
/// Bouton "rechercher" dans l'app bar → /friends/search.
class FriendsPage extends ConsumerStatefulWidget {
  const FriendsPage({super.key});

  @override
  ConsumerState<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends ConsumerState<FriendsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _invalidate() {
    ref
      ..invalidate(acceptedFriendsProvider)
      ..invalidate(incomingFriendRequestsProvider)
      ..invalidate(outgoingFriendRequestsProvider)
      ..invalidate(blockedByMeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: ArenaColors.void_,
      appBar: ArenaAppBar(
        title: l10n.friendsAppBarTitle,
        actions: [
          UltraBarButton(
            icon: Icons.search,
            tooltip: l10n.friendsSearchTooltip,
            onPressed: () => context.push(UserRoutes.friendsSearch),
          ),
        ],
      ),
      body: ArenaScreenBackground(
        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.lg,
              vertical: ArenaSpacing.sm,
            ),
            child: TabBar(
            controller: _tabs,
            labelStyle: ArenaText.cta,
            labelPadding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.xs,
            ),
            tabs: [
              for (final label in [
                l10n.friendsTabFriends,
                l10n.friendsTabRequests,
                l10n.friendsTabBlocked,
              ])
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label),
                  ),
                ),
            ],
          ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _FriendsTab(onChanged: _invalidate),
                _RequestsTab(onChanged: _invalidate),
                _BlockedTab(onChanged: _invalidate),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 1 — Amis acceptés
// ─────────────────────────────────────────────────────────────────────────────
class _FriendsTab extends ConsumerWidget {
  const _FriendsTab({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(acceptedFriendsProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(acceptedFriendsProvider);
        await ref.read(acceptedFriendsProvider.future);
      },
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorList(message: l10n.friendsErrorMessage(e)),
        data: (rows) {
          if (rows.isEmpty) {
            return _EmptyState(
              icon: Icons.group_outlined,
              label: l10n.friendsEmptyLabel,
              hint: l10n.friendsEmptyHint,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            itemCount: rows.length + 1,
            itemBuilder: (ctx, i) {
              if (i == 0) {
                final n = rows.length;
                return Padding(
                  padding: const EdgeInsets.only(bottom: ArenaSpacing.md),
                  child: UltraTitle(
                    n > 1
                        ? l10n.playerProfileFriendsCountPlural(n)
                        : l10n.playerProfileFriendsCountSingular(n),
                    color: ArenaColors.signalBlue,
                  ),
                );
              }
              final (f, peer) = rows[i - 1];
              return _PeerRow(
                profile: peer,
                onTap: () => context.push(UserRoutes.friendChatPath(f.id)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MiniButton(
                      icon: Icons.chat_bubble,
                      filled: true,
                      color: ArenaColors.signalBlue,
                      onPressed: () => context.push(
                        UserRoutes.friendChatPath(f.id),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _MiniButton(
                      icon: Icons.person_remove_outlined,
                      color: ArenaColors.danger,
                      onPressed: () =>
                          _confirmRemove(context, ref, f, peer).then((ok) {
                        if (ok) onChanged();
                      }),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<bool> _confirmRemove(
    BuildContext context,
    WidgetRef ref,
    Friendship f,
    Profile peer,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.friendsRemoveDialogTitle(peer.username)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.friendsRemoveCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.friendsRemoveConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return false;
    try {
      await ref.read(friendsRepositoryProvider).remove(peer.id);
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.friendsErrorMessage(e)),
            backgroundColor: ArenaColors.danger,
          ),
        );
      }
      return false;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 2 — Demandes (entrantes + sortantes)
// ─────────────────────────────────────────────────────────────────────────────
class _RequestsTab extends ConsumerWidget {
  const _RequestsTab({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final incomingAsync = ref.watch(incomingFriendRequestsProvider);
    final outgoingAsync = ref.watch(outgoingFriendRequestsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref
          ..invalidate(incomingFriendRequestsProvider)
          ..invalidate(outgoingFriendRequestsProvider);
        await Future.wait([
          ref.read(incomingFriendRequestsProvider.future),
          ref.read(outgoingFriendRequestsProvider.future),
        ]);
      },
      child: ListView(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        children: [
          _SectionLabel(text: l10n.friendsSectionReceived),
          const SizedBox(height: ArenaSpacing.sm),
          incomingAsync.when(
            loading: () => const _LoadingRow(),
            error: (e, _) => _ErrorList(message: l10n.friendsErrorMessage(e)),
            data: (rows) {
              if (rows.isEmpty) {
                return _SmallEmpty(l10n.friendsNoRequests);
              }
              return Column(
                children: [
                  for (final (f, peer) in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                      child: _PeerRow(
                        profile: peer,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MiniButton(
                              icon: Icons.check,
                              filled: true,
                              color: ArenaColors.success,
                              onPressed: () =>
                                  _accept(context, ref, f, peer.username)
                                      .then((ok) {
                                if (ok) onChanged();
                              }),
                            ),
                            const SizedBox(width: 6),
                            _MiniButton(
                              icon: Icons.close,
                              color: ArenaColors.danger,
                              onPressed: () =>
                                  _decline(context, ref, f).then((ok) {
                                if (ok) onChanged();
                              }),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: ArenaSpacing.xl),
          _SectionLabel(text: l10n.friendsSectionSent),
          const SizedBox(height: ArenaSpacing.sm),
          outgoingAsync.when(
            loading: () => const _LoadingRow(),
            error: (e, _) => _ErrorList(message: l10n.friendsErrorMessage(e)),
            data: (rows) {
              if (rows.isEmpty) {
                return _SmallEmpty(l10n.friendsNoPendingRequests);
              }
              return Column(
                children: [
                  for (final (f, peer) in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                      child: _PeerRow(
                        profile: peer,
                        footer: _RowAction(
                          label: l10n.friendsCancelRequest,
                          icon: Icons.undo,
                          variant: ArenaButtonVariant.secondary,
                          onPressed: () =>
                              _decline(context, ref, f).then((ok) {
                            if (ok) onChanged();
                          }),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<bool> _accept(
    BuildContext context,
    WidgetRef ref,
    Friendship f,
    String peerUsername,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(friendsRepositoryProvider).accept(f.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.friendsAcceptedSnack(peerUsername))),
        );
      }
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.friendsErrorMessage(e)),
            backgroundColor: ArenaColors.danger,
          ),
        );
      }
      return false;
    }
  }

  Future<bool> _decline(
    BuildContext context,
    WidgetRef ref,
    Friendship f,
  ) async {
    try {
      await ref.read(friendsRepositoryProvider).decline(f.id);
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).friendsErrorMessage(e)),
            backgroundColor: ArenaColors.danger,
          ),
        );
      }
      return false;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab 3 — Bloqués
// ─────────────────────────────────────────────────────────────────────────────
class _BlockedTab extends ConsumerWidget {
  const _BlockedTab({required this.onChanged});
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(blockedByMeProvider);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(blockedByMeProvider);
        await ref.read(blockedByMeProvider.future);
      },
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorList(message: l10n.friendsErrorMessage(e)),
        data: (rows) {
          if (rows.isEmpty) {
            return _EmptyState(
              icon: Icons.block_outlined,
              label: l10n.friendsBlockedEmptyLabel,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            itemCount: rows.length,
            itemBuilder: (ctx, i) {
              final (_, peer) = rows[i];
              return _PeerRow(
                profile: peer,
                footer: _RowAction(
                  label: l10n.friendsUnblockAction,
                  icon: Icons.lock_open,
                  variant: ArenaButtonVariant.secondary,
                  onPressed: () => _unblock(ctx, ref, peer).then((ok) {
                    if (ok) onChanged();
                  }),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<bool> _unblock(
    BuildContext context,
    WidgetRef ref,
    Profile peer,
  ) async {
    final l10n = AppLocalizations.of(context);
    try {
      await ref.read(friendsRepositoryProvider).unblock(peer.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.friendsUnblockedSnack(peer.username))),
        );
      }
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.friendsErrorMessage(e)),
            backgroundColor: ArenaColors.danger,
          ),
        );
      }
      return false;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Building blocks
// ─────────────────────────────────────────────────────────────────────────────
class _PeerRow extends StatelessWidget {
  const _PeerRow({
    required this.profile,
    this.trailing,
    this.footer,
    this.onTap,
  });

  final Profile profile;
  final Widget? trailing;

  /// Action pleine largeur sous la ligne.
  final Widget? footer;

  /// Override du tap sur la row. Par défaut, ouvre le profil public.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = AvatarPalette.colorFromHex(profile.avatarColor);
    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
      child: UltraEdgeCard(
        accent: color,
        onTap: onTap ??
            () => context.push(UserRoutes.publicProfilePath(profile.username)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UltraDisc(
                  color: color,
                  name: profile.username,
                  photoUrl: profile.avatarUrl,
                ),
                const SizedBox(width: ArenaSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.username,
                        style: ArenaText.h1.copyWith(fontSize: 24),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      CountryLine(profile.countryCode),
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            if (footer != null) ...[
              const SizedBox(height: ArenaSpacing.sm),
              footer!,
            ],
          ],
        ),
      ),
    );
  }
}

class _RowAction extends StatelessWidget {
  const _RowAction({
    required this.label,
    required this.icon,
    required this.variant,
    required this.onPressed,
  });
  final String label;
  final IconData icon;
  final ArenaButtonVariant variant;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ArenaButton(
      label: label,
      icon: icon,
      variant: variant,
      fullWidth: true,
      onPressed: onPressed,
    );
  }
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.icon,
    required this.color,
    required this.onPressed,
    this.filled = false,
  });
  final IconData icon;
  final Color color;

  /// Action principale de la ligne : disque plein.
  final bool filled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(ArenaRadius.round),
      onTap: onPressed,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          gradient: filled ? ArenaUltra.button(color) : ArenaUltra.glass,
          shape: BoxShape.circle,
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Icon(
          icon,
          size: 20,
          color: filled ? UltraDisc.on(color) : color,
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) =>
      ArenaSectionTitle(text);
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.label, this.hint});
  final IconData icon;
  final String label;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(ArenaSpacing.xxl),
      children: [
        EmptyState(icon: icon, title: label, description: hint),
      ],
    );
  }
}

class _SmallEmpty extends StatelessWidget {
  const _SmallEmpty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return ArenaCard(
      child: Text(
        text,
        style: ArenaTypography.bodySmall,
      ),
    );
  }
}

class _LoadingRow extends StatelessWidget {
  const _LoadingRow();
  @override
  Widget build(BuildContext context) => const ArenaCard(
        child: SizedBox(
          height: 48,
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
}

class _ErrorList extends StatelessWidget {
  const _ErrorList({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ArenaSpacing.lg),
      child: ArenaNotice(
        color: ArenaColors.danger,
        icon: Icons.error_outline,
        message: message,
      ),
    );
  }
}
