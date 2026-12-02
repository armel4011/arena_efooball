import 'dart:async';

import 'package:arena/core/services/sync_queue_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/arena_notification.dart';
import 'package:arena/data/repositories/notification_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// PHASE 10 — push & in-app notifications feed.
///
/// Reads `public.notifications` via [userNotificationsProvider] (Supabase
/// realtime). FCM dispatch lives in PHASE 12.5 — the rows themselves are
/// already inserted today by the Edge Functions that close matches /
/// validate scores, so the in-app feed lights up even without push.
///
/// Maps to screen #19 of `arena_v2.html`.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  _NotificationFilter _filter = _NotificationFilter.all;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final userId = profile?.id;

    return Scaffold(
      appBar: ArenaAppBar(
        title: l10n.notificationsTitle,
        actions: [
          UltraBarButton(
            tooltip: l10n.notificationsMarkAllReadTooltip,
            icon: Icons.done_all,
            onPressed: userId == null ? null : () => _markAllRead(userId),
          ),
        ],
      ),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: userId == null
              ? const _SignedOutPlaceholder()
              : _NotificationsList(
                  userId: userId,
                  filter: _filter,
                  onFilterChanged: (v) => setState(() => _filter = v),
                  onTap: _onTap,
                ),
        ),
      ),
    );
  }

  Future<void> _markAllRead(String userId) async {
    final repo = ref.read(notificationRepositoryProvider);
    try {
      await repo.markAllRead(userId);
    } catch (_) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.notificationsMarkAllReadError)),
      );
    }
  }

  Future<void> _onTap(ArenaNotification notif) async {
    if (notif.isUnread) {
      // Offline-aware : si reseau down, l'action est enqueue et rejouee
      // au retour online (cf. SyncQueueService).
      unawaited(
        ref
            .read(offlineAwareActionsProvider)
            .markNotificationRead(notif.id)
            .catchError(
              (Object e) => debugPrint('markRead failed for ${notif.id}: $e'),
            ),
      );
    }
    final route = notif.route;
    if (!mounted) return;
    if (route != null) {
      // `push` (et non `go`) : empile la cible au-dessus de la liste de notifs
      // — le back revient à la liste puis à l'accueil, au lieu de fermer l'app
      // (les routes sont de 1er niveau ; `go` viderait la pile). Cf. bug retour.
      unawaited(context.push(route));
    }
  }
}

class _NotificationsList extends ConsumerWidget {
  const _NotificationsList({
    required this.userId,
    required this.filter,
    required this.onFilterChanged,
    required this.onTap,
  });

  final String userId;
  final _NotificationFilter filter;
  final ValueChanged<_NotificationFilter> onFilterChanged;
  final ValueChanged<ArenaNotification> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final stream = ref.watch(userNotificationsProvider(userId));

    return stream.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: Text(
            '${l10n.notificationsLoadError}$e',
            textAlign: TextAlign.center,
            style: ArenaText.bodyMuted,
          ),
        ),
      ),
      data: (rows) {
        final filtered = rows
            .where((n) => filter.matches(_categorize(n)))
            .toList(growable: false);

        return ListView(
          padding: const EdgeInsets.fromLTRB(
            ArenaSpacing.lg,
            ArenaSpacing.sm,
            ArenaSpacing.lg,
            ArenaSpacing.lg,
          ),
          children: [
            _FilterChips(current: filter, onChanged: onFilterChanged),
            const SizedBox(height: ArenaSpacing.md),
            if (filtered.isEmpty)
              const _EmptyState()
            else
              for (var i = 0; i < filtered.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                  child: _NotificationCard(
                    notif: filtered[i],
                    featured: i == 0,
                    onTap: () => onTap(filtered[i]),
                  )
                      .animate(delay: (i * 60).ms)
                      .fadeIn(duration: ArenaDurations.medium)
                      .slideY(
                        begin: 0.05,
                        end: 0,
                        curve: Curves.easeOutCubic,
                      ),
                ),
          ],
        );
      },
    );
  }
}

class _SignedOutPlaceholder extends StatelessWidget {
  const _SignedOutPlaceholder();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Text(
          l10n.notificationsSignedOut,
          textAlign: TextAlign.center,
          style: ArenaText.bodyMuted,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return EmptyState(
      title: l10n.notificationsEmpty,
      icon: Icons.notifications_off_outlined,
    );
  }
}

enum _NotificationFilter {
  all,
  match,
  earning,
  system;

  String labelFor(AppLocalizations l10n) {
    switch (this) {
      case _NotificationFilter.all:
        return l10n.notificationsFilterAll;
      case _NotificationFilter.match:
        return l10n.notificationsFilterMatch;
      case _NotificationFilter.earning:
        return l10n.notificationsFilterEarning;
      case _NotificationFilter.system:
        return l10n.notificationsFilterSystem;
    }
  }

  bool matches(_NotificationCategory category) {
    if (this == _NotificationFilter.all) return true;
    return category.name == name;
  }
}

enum _NotificationCategory { match, earning, system }

/// Routes a row's `type` string to one of the three feed buckets shown
/// in the filter chips. Unknown types fall into `system`.
_NotificationCategory _categorize(ArenaNotification n) {
  switch (n.type) {
    case 'match_starting':
    case 'match_score_to_validate':
    case 'match_finished':
    case 'stream_live':
      return _NotificationCategory.match;
    case 'payout_received':
    case 'payout_available':
    case 'payout_paid':
    case 'payment_completed':
    case 'payment_refunded':
      return _NotificationCategory.earning;
    default:
      return _NotificationCategory.system;
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({required this.current, required this.onChanged});

  final _NotificationFilter current;
  final ValueChanged<_NotificationFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final f in _NotificationFilter.values)
            Padding(
              padding: const EdgeInsets.only(right: ArenaSpacing.sm),
              child: UltraPill(
                label: f.labelFor(l10n),
                active: f == current,
                onTap: () => onChanged(f),
              ),
            ),
        ],
      ),
    );
  }
}

/// Card d'une notification : pastille d'icône, titre Bebas, corps,
/// horodatage ; contour teinté et point si non lue. La première non lue
/// d'un match imminent est mise en avant sur le visuel de duel.
class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notif,
    required this.onTap,
    this.featured = false,
  });

  final ArenaNotification notif;
  final VoidCallback onTap;

  /// Tête de liste : peut prendre le format « affiche ».
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visual = _visualFor(notif);
    final poster =
        featured && notif.isUnread && notif.type == 'match_starting';
    final title = Text(
      notif.title,
      style: ArenaText.section.copyWith(fontSize: poster ? 28 : 20),
    );
    final time = Text(
      _formatTimestamp(notif.createdAt, l10n),
      style: ArenaText.mono.copyWith(
        color: ArenaColors.pearl,
      ),
    );
    final body = (notif.body ?? '').isEmpty
        ? null
        : Text(notif.body!, style: ArenaText.body.copyWith(fontSize: 13));
    final dot = notif.isUnread
        ? Icon(Icons.circle, size: 12, color: visual.color)
        : null;
    if (poster) {
      return ArenaSurface(
        accent: visual.color,
        image: ArenaVisuals.duel,
        glow: true,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Expanded(child: time), dot!]),
            const SizedBox(height: ArenaSpacing.xxxl * 2),
            title,
            if (body != null) body,
          ],
        ),
      );
    }
    final row = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ArenaIconTile(icon: visual.icon, color: visual.color, size: 48),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, if (body != null) body, time],
            ),
          ),
          if (dot != null) dot,
        ],
      );
    if (notif.isUnread) {
      return UltraEdgeCard(accent: visual.color, onTap: onTap, child: row);
    }
    return ArenaSurface(
      onTap: onTap,
      padding: const EdgeInsets.all(ArenaSpacing.md),
      child: row,
    );
  }
}

class _NotifVisual {
  const _NotifVisual({required this.icon, required this.color});
  final IconData icon;
  final Color color;
}

/// Mappe chaque type de notif à son couple (icône, couleur accent). Les
/// couleurs suivent la sémantique des cards de la maquette : warning
/// (gold) pour les rappels temps, success (vert) pour les
/// gains/validations, info (signalBlue) pour les nouveautés, neonRed
/// pour les litiges.
_NotifVisual _visualFor(ArenaNotification n) {
  switch (n.type) {
    case 'match_starting':
      return const _NotifVisual(icon: Icons.alarm, color: ArenaColors.statusWarn);
    case 'match_score_to_validate':
    case 'match_finished':
      return const _NotifVisual(icon: Icons.fact_check_outlined, color: ArenaColors.statusOk);
    case 'stream_live':
      return const _NotifVisual(icon: Icons.live_tv, color: ArenaColors.signalBlue);
    case 'competition_starting':
      return const _NotifVisual(icon: Icons.emoji_events, color: ArenaColors.tierGoldWarm);
    case 'competition_result':
      return const _NotifVisual(icon: Icons.military_tech, color: ArenaColors.tierGoldWarm);
    case 'payout_received':
    case 'payout_available':
    case 'payout_paid':
    case 'payment_completed':
    case 'payment_refunded':
      return const _NotifVisual(icon: Icons.payments_outlined, color: ArenaColors.statusOk);
    case 'dispute_opened':
      return const _NotifVisual(icon: Icons.warning_amber_rounded, color: ArenaColors.neonRed);
    case 'chat_message':
      return const _NotifVisual(icon: Icons.chat_bubble, color: ArenaColors.signalBlue);
    default:
      return const _NotifVisual(icon: Icons.notifications, color: ArenaColors.silver);
  }
}

/// French relative timestamp ("Il y a 5 min", "Hier", "3j"). Kept inline
/// because no other screen needs this exact format — every other clock
/// in the app shows absolute times.
String _formatTimestamp(DateTime? at, AppLocalizations l10n) {
  if (at == null) return '';
  final diff = DateTime.now().difference(at);
  if (diff.inMinutes < 1) return l10n.notificationsTimeJustNow;
  if (diff.inMinutes < 60) return l10n.notificationsTimeMinutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return l10n.notificationsTimeHoursAgo(diff.inHours);
  if (diff.inDays == 1) return l10n.notificationsTimeYesterday;
  if (diff.inDays < 7) return '${diff.inDays}j';
  return '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')}';
}
