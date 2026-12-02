import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/notification_repository.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Top header de la home : avatar + username + tier badge +
/// search icon + notif bell avec badge unread.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({required this.profile, super.key});

  final Profile? profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final username = profile?.username ?? l10n.homeHeaderDefaultUsername;
    final initial = username.isEmpty ? '?' : username[0].toUpperCase();
    final color = _avatarColorFor(profile?.avatarColor);
    final unread = profile == null
        ? 0
        : ref.watch(unreadNotificationCountProvider(profile!.id));

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.md,
        ArenaSpacing.lg,
        ArenaSpacing.md,
      ),
      child: Row(
        children: [
          // Long-press sur l'avatar = raccourci debug vers le design
          // showcase (qui contient l'accès au bracket showcase). Seul
          // un appui long en kDebugMode déclenche la nav — l'avatar
          // garde son comportement standard en release.
          GestureDetector(
            onLongPress:
                kDebugMode ? () => context.push(UserRoutes.devShowcase) : null,
            child: ArenaAvatar(
              initials: initial,
              color: color,
              size: ArenaAvatarSize.lg,
              imageUrl: profile?.avatarUrl,
            ),
          ),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ArenaChromeText(username, style: ArenaText.h2, maxLines: 1),
                const SizedBox(height: 2),
                ArenaBadge(
                  label: l10n.homeHeaderTierBronze,
                  variant: ArenaBadgeVariant.tierBronze,
                ),
              ],
            ),
          ),
          _GlassIcon(
            icon: Icons.search,
            tooltip: l10n.homeHeaderSearchTooltip,
            onPressed: () => context.push(UserRoutes.friendsSearch),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Stack(
            clipBehavior: Clip.none,
            children: [
              _GlassIcon(
                icon: Icons.notifications_outlined,
                onPressed: () => context.push(UserRoutes.notifications),
              ),
              if (unread > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: ArenaColors.neonRed,
                      borderRadius: BorderRadius.circular(ArenaRadius.round),
                    ),
                    child: Text(
                      unread > 9 ? '9+' : '$unread',
                      textAlign: TextAlign.center,
                      style: ArenaText.badge.copyWith(
                        color: ArenaColors.bone,
                        fontSize: 9,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static ArenaAvatarColor _avatarColorFor(String? hex) {
    if (hex == null) return ArenaAvatarColor.blue;
    final cleaned = hex.replaceAll('#', '').trim().toUpperCase();
    return switch (cleaned) {
      'FF6B6B' ||
      'E03131' ||
      _ when cleaned.startsWith('FF') && cleaned.endsWith('5F5') =>
        ArenaAvatarColor.red,
      _ => ArenaAvatarColor.blue,
    };
  }
}

/// Bouton d'action en verre de l'en-tête.
class _GlassIcon extends StatelessWidget {
  const _GlassIcon({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        radius: 14,
        padding: EdgeInsets.zero,
        child: IconButton(
          icon: Icon(icon, color: ArenaColors.bone, size: 20),
          tooltip: tooltip,
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          padding: EdgeInsets.zero,
          onPressed: onPressed,
        ),
      );
}
