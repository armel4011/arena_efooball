import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/admin_chat_repository.dart';
import 'package:arena/features_admin/super_admin/admin_chat_thread_page.dart'
    show AdminChatBubble;
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// F4 — Inbox user des messages recus de l'admin. Listes en ordre
/// anti-chrono. Au mount on marque les non-lus comme lus.
///
/// Supporte texte / image / image+caption (style WhatsApp). Tap sur
/// l'image -> viewer plein ecran avec pinch-to-zoom.
class AdminMessagesPage extends ConsumerWidget {
  const AdminMessagesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentSessionProvider)?.user.id;
    if (userId == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final async = ref.watch(userAdminMessagesProvider);
    final repo = ref.read(adminChatRepositoryProvider);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.adminMessagesAppBarTitle),
      body: ArenaScreenBackground(
        image: ArenaVisuals.hero,
        child: SafeArea(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Text(
                l10n.adminMessagesError(e),
                style: ArenaText.bodyMuted,
                textAlign: TextAlign.center,
              ),
            ),
            data: (msgs) {
              if (msgs.isEmpty) {
                return EmptyState(
                  title: l10n.adminMessagesEmpty,
                  icon: Icons.mark_email_read_outlined,
                );
              }
              // Mark all unread as read (fire & forget).
              for (final m in msgs) {
                if (m.isUnread) repo.markRead(m.id);
              }
              return ListView.separated(
                padding: const EdgeInsets.all(ArenaSpacing.md),
                itemCount: msgs.length,
                separatorBuilder: (_, __) => const SizedBox.shrink(),
                itemBuilder: (_, i) => _UserMessageEntry(
                  msg: msgs[i],
                  last: i == msgs.length - 1,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Un message reçu : jalon de la frise, badge ARENA + date + point non lu,
/// puis la bulle (texte/image/caption).
class _UserMessageEntry extends StatelessWidget {
  const _UserMessageEntry({required this.msg, required this.last});
  final AdminChatMessage msg;

  /// Dernier jalon : la frise s'arrête.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('dd/MM HH:mm');
    final color =
        msg.isUnread ? ArenaColors.signalBlue : ArenaColors.iceCyan;
    return Stack(
      children: [
        if (!last)
          Positioned(
            left: 21,
            top: 44,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: color.withValues(alpha: 0.35)),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: ArenaSpacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArenaIconTile(
                icon: Icons.shield_outlined,
                color: color,
                size: 44,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'ARENA',
                          style: ArenaText.section.copyWith(color: color),
                        ),
                        const SizedBox(width: ArenaSpacing.sm),
                        Expanded(
                          child: Text(
                            fmt.format(msg.sentAt.toLocal()),
                            style: ArenaText.mono
                                .copyWith(color: ArenaColors.silver),
                          ),
                        ),
                        if (msg.isUnread)
                          Icon(Icons.circle, size: 10, color: color),
                      ],
                    ),
                    const SizedBox(height: ArenaSpacing.xs),
                    AdminChatBubble(msg: msg, outgoing: false),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
