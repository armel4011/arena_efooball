part of 'messages_inbox_page.dart';

class _MatchThreadRow extends StatelessWidget {
  const _MatchThreadRow({
    required this.match,
    required this.opponent,
    required this.highlighted,
    this.unread = 0,
  });

  final ArenaMatch match;
  final Profile? opponent;
  final bool highlighted;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final opponentName = opponent?.username ?? l10n.inboxOpponentWaiting;
    final initials = opponentName.isEmpty ? '?' : opponentName[0].toUpperCase();
    final color = _avatarFor(opponent?.avatarColor);
    final subtitle = _subtitleFor(match, l10n);
    final timeLabel = _timeLabelFor(match, l10n);

    return _ThreadRow(
      onTap: () => context.push(UserRoutes.matchChatPath(match.id)),
      accent: highlighted ? ArenaColors.signalBlue : null,
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          ArenaAvatar(
            initials: initials,
            color: color,
            size: ArenaAvatarSize.lg,
            imageUrl: opponent?.avatarUrl,
          ),
          // Dot vert : match « hot » (en cours ou imminent).
          if (highlighted)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: ArenaColors.statusOk,
                  shape: BoxShape.circle,
                  border: Border.all(color: ArenaColors.carbon2, width: 2),
                ),
              ),
            ),
        ],
      ),
      title: opponentName,
      subtitle: subtitle,
      time: timeLabel,
      unread: unread,
      strong: highlighted,
    );
  }

  static ArenaAvatarColor _avatarFor(String? hex) {
    if (hex == null) return ArenaAvatarColor.blue;
    final cleaned = hex.replaceAll('#', '').toUpperCase();
    if (cleaned.startsWith('FF')) return ArenaAvatarColor.red;
    if (cleaned.startsWith('69')) return ArenaAvatarColor.green;
    if (cleaned.startsWith('3B') || cleaned.startsWith('15')) {
      return ArenaAvatarColor.cyan;
    }
    if (cleaned.startsWith('F7')) return ArenaAvatarColor.orange;
    if (cleaned.startsWith('97') || cleaned.startsWith('84')) {
      return ArenaAvatarColor.purple;
    }
    return ArenaAvatarColor.blue;
  }

  static String _subtitleFor(ArenaMatch m, AppLocalizations l10n) {
    return switch (m.status) {
      MatchStatus.pending => l10n.inboxMatchPending,
      MatchStatus.scheduled => l10n.inboxMatchScheduled,
      MatchStatus.ready => l10n.inboxMatchReady,
      MatchStatus.inProgress => l10n.inboxMatchInProgress,
      MatchStatus.scorePending => l10n.inboxMatchScorePending,
      MatchStatus.awaitingValidation => l10n.inboxMatchAwaitingValidation,
      MatchStatus.disputed => l10n.inboxMatchDisputed,
      MatchStatus.completed => l10n.inboxMatchCompleted,
      MatchStatus.cancelled => l10n.inboxMatchCancelled,
      MatchStatus.forfeited => l10n.inboxMatchForfeited,
    };
  }

  static String _timeLabelFor(ArenaMatch m, AppLocalizations l10n) {
    final t = m.finishedAt ?? m.scheduledAt ?? m.createdAt;
    if (t == null) return '—';
    final diff = DateTime.now().difference(t);
    if (diff.isNegative) {
      final upcoming = -diff.inHours;
      if (upcoming < 1) return l10n.inboxTimeSoon;
      if (upcoming < 24) return 'Dans ${upcoming}h';
      final days = -diff.inDays;
      return 'Dans ${days}j';
    }
    if (diff.inMinutes < 60) return '${diff.inMinutes}min';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}j';
    return '${(diff.inDays / 7).floor()}sem';
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// COMPÉTITIONS — list des comp où le user est inscrit
// ──────────────────────────────────────────────────────────────────────────────
class _CompetitionsTab extends ConsumerWidget {
  const _CompetitionsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final registeredAsync = ref.watch(myRegisteredCompetitionIdsProvider);
    final compsAsync = ref.watch(competitionsListProvider(null));

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(competitionsListProvider(null));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      },
      child: registeredAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorList(message: '${l10n.inboxErrorPrefix}$e'),
        data: (ids) {
          if (ids.isEmpty) {
            return EmptyState(
              icon: Icons.emoji_events_outlined,
              title: l10n.inboxNoActiveCompTitle,
              description: l10n.inboxNoActiveCompDesc,
            );
          }
          return compsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _ErrorList(message: '${l10n.inboxErrorPrefix}$e'),
            data: (all) {
              final mine = [
                for (final c in all)
                  if (ids.contains(c.id)) c,
              ];
              if (mine.isEmpty) {
                return EmptyState(
                  icon: Icons.hourglass_empty,
                  title: l10n.inboxWaitingTitle,
                  description: l10n.inboxWaitingDesc,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  ArenaSpacing.lg,
                  0,
                  ArenaSpacing.lg,
                  ArenaSpacing.lg,
                ),
                itemCount: mine.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: ArenaSpacing.sm),
                itemBuilder: (ctx, i) =>
                    _CompetitionThreadRow(competition: mine[i]),
              );
            },
          );
        },
      ),
    );
  }
}

class _CompetitionThreadRow extends StatelessWidget {
  const _CompetitionThreadRow({required this.competition});
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = competition;
    final emoji = switch (c.game.value) {
      'efootball' => '⚽',
      'draughts' => '🔴',
      'ea_sports_fc' => '🎯',
      'chess' => '♟️',
      _ => '🏆',
    };
    final statusLabel = switch (c.status.value) {
      'registration_open' => l10n.inboxCompRegistrationOpen,
      'registration_closed' => l10n.inboxCompRegistrationClosed,
      'ongoing' => l10n.inboxCompOngoing,
      'completed' => l10n.inboxCompCompleted,
      'cancelled' => l10n.inboxCompCancelled,
      _ => l10n.inboxCompDraft,
    };
    return _ThreadRow(
      onTap: () => context.push(UserRoutes.competitionPath(c.id)),
      leading: SizedBox.square(
        dimension: 52,
        child: ArenaSurface(
          radius: 16,
          padding: EdgeInsets.zero,
          child: SizedBox.square(
            dimension: 52,
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 22)),
            ),
          ),
        ),
      ),
      title: c.name,
      subtitle: '${c.currentPlayers}/${c.maxPlayers} • $statusLabel',
      chevron: true,
    );
  }
}

class _ErrorList extends StatelessWidget {
  const _ErrorList({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(ArenaSpacing.lg),
      child: Text(
        message,
        style: ArenaText.body.copyWith(color: ArenaColors.danger),
      ),
    );
  }
}

/// Helper avatar mapping kept for backward compat with `chat_page.dart`
/// (imports `inboxAvatarFor` to pick a deterministic colour).
ArenaAvatarColor inboxAvatarFor(String seed) {
  if (seed.isEmpty) return ArenaAvatarColor.blue;
  final c = seed.codeUnitAt(0) % ArenaAvatarColor.values.length;
  return ArenaAvatarColor.values[c];
}

// ─── Inbox unified item (AMIS + MATCHS) ──────────────────────────────────────

enum _InboxItemKind { arenaTeam, header, friend, match, emptyHint }

class _InboxItem {
  const _InboxItem._({
    required this.kind,
    this.headerLabel,
    this.friend,
    this.match,
    this.peer,
    this.highlighted = false,
    this.unread = 0,
  });

  const _InboxItem.arenaTeam() : this._(kind: _InboxItemKind.arenaTeam);

  const _InboxItem.emptyHint() : this._(kind: _InboxItemKind.emptyHint);

  const _InboxItem.sectionHeader(String label)
      : this._(kind: _InboxItemKind.header, headerLabel: label);

  const _InboxItem.friend(
    ({String channelId, String friendshipId, String peerId}) friend,
    Profile? peer, {
    required int unread,
  }) : this._(
          kind: _InboxItemKind.friend,
          friend: friend,
          peer: peer,
          unread: unread,
        );

  const _InboxItem.match(
    ArenaMatch match,
    Profile? peer, {
    required bool highlighted,
    required int unread,
  }) : this._(
          kind: _InboxItemKind.match,
          match: match,
          peer: peer,
          highlighted: highlighted,
          unread: unread,
        );

  final _InboxItemKind kind;
  final String? headerLabel;
  final ({String channelId, String friendshipId, String peerId})? friend;
  final ArenaMatch? match;
  final Profile? peer;
  final bool highlighted;
  final int unread;
}

/// Row inbox pour un friend chat (Item 3 wave C — 2026-05-19).
/// Tap → /chat/friend/:friendshipId. Layout cohérent avec _MatchThreadRow.
class _FriendThreadRow extends StatelessWidget {
  const _FriendThreadRow({
    required this.friendshipId,
    required this.peer,
    this.unread = 0,
  });

  final String friendshipId;
  final Profile? peer;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final username = peer?.username ?? l10n.inboxFriendDefaultName;
    final initials = username.isEmpty ? '?' : username[0].toUpperCase();
    return _ThreadRow(
      onTap: () => context.push(UserRoutes.friendChatPath(friendshipId)),
      leading: ArenaAvatar(
        initials: initials,
        color: inboxAvatarFor(username),
        size: ArenaAvatarSize.lg,
        imageUrl: peer?.avatarUrl,
      ),
      title: username,
      subtitle: l10n.inboxChatWithFriend,
      unread: unread,
      chevron: true,
    );
  }
}

/// Conversation "Équipe ARENA" : pinned en tête de l'inbox DIRECT.
/// Stream realtime via `adminChatRepository.watchInbox` — preview du
/// dernier message + badge unread. Tap -> /admin-messages.
class _ArenaTeamRow extends ConsumerWidget {
  const _ArenaTeamRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final me = ref.watch(currentSessionProvider)?.user.id;
    final repo = ref.read(adminChatRepositoryProvider);
    return StreamBuilder<List<AdminChatMessage>>(
      stream: me == null ? const Stream.empty() : repo.watchInbox(me),
      builder: (context, snap) {
        final msgs = snap.data ?? const <AdminChatMessage>[];
        final last = msgs.isNotEmpty ? msgs.first : null;
        final unread = msgs.where((m) => m.isUnread).length;
        final preview = _previewOf(last, l10n);
        final timeLabel = last == null ? '' : _relativeTime(last.sentAt, l10n);
        return _ThreadRow(
          onTap: () => context.push(UserRoutes.adminMessages),
          accent: ArenaColors.signalBlue,
          leading: const ArenaIconTile(
            icon: Icons.support_agent_outlined,
            size: 52,
          ),
          title: l10n.inboxArenaTeam,
          chromeTitle: true,
          badge: l10n.inboxArenaOfficialBadge,
          subtitle: preview,
          time: timeLabel,
          unread: unread,
          chevron: true,
        );
      },
    );
  }

  static String _previewOf(AdminChatMessage? m, AppLocalizations l10n) {
    if (m == null) return l10n.inboxArenaPreviewDefault;
    if (m.caption != null && m.caption!.isNotEmpty) return m.caption!;
    if (m.text != null && m.text!.isNotEmpty) return m.text!;
    if (m.hasImage) return l10n.inboxArenaPreviewImage;
    return '';
  }

  static String _relativeTime(DateTime t, AppLocalizations l10n) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return l10n.inboxTimeJustNow;
    if (diff.inMinutes < 60) return '${diff.inMinutes}min';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}j';
    return '${(diff.inDays / 7).floor()}sem';
  }
}

/// Ligne de conversation : surface, tête, titre, aperçu, heure et non-lus.
class _ThreadRow extends StatelessWidget {
  const _ThreadRow({
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.accent,
    this.time = '',
    this.unread = 0,
    this.badge,
    this.chromeTitle = false,
    this.chevron = false,
    this.strong = false,
  });

  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String subtitle;
  final Color? accent;
  final String time;
  final int unread;
  final String? badge;
  final bool chromeTitle;

  /// Chevron affiché quand il n'y a pas de message non lu.
  final bool chevron;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      accent: accent ?? (unread > 0 ? ArenaColors.signalBlue : null),
      padding: const EdgeInsets.all(ArenaSpacing.md),
      onTap: onTap,
      child: Row(
        children: [
          leading,
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: ArenaSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (chromeTitle)
                      ArenaChromeText(title, style: ArenaText.h2, maxLines: 1)
                    else
                      Text(
                        title,
                        style: ArenaTypography.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (badge != null)
                      ArenaBadge(
                        label: badge!,
                        variant: ArenaBadgeVariant.info,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: strong || unread > 0
                      ? ArenaText.body
                      : ArenaTypography.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (time.isNotEmpty || unread > 0) ...[
            const SizedBox(width: ArenaSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (time.isNotEmpty) Text(time, style: ArenaText.monoSmall),
                if (time.isNotEmpty && unread > 0)
                  const SizedBox(height: ArenaSpacing.xs),
                if (unread > 0) _UnreadBadge(count: unread),
              ],
            ),
          ],
          if (chevron && unread == 0)
            const Icon(
              Icons.chevron_right,
              color: ArenaColors.silver,
              size: 20,
            ),
        ],
      ),
    );
  }
}

/// Fond révélé par le glissement « supprimer ».
class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) => const ArenaSurface(
        accent: ArenaColors.neonRed,
        child: Align(
          alignment: Alignment.centerRight,
          child: Icon(Icons.delete_outline, color: ArenaColors.bone),
        ),
      );
}

/// Badge "messages non-lus" style WhatsApp — bulle bleue avec compteur.
/// Affiche "99+" pour count >= 100.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count >= 100 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        gradient: ArenaUltra.button(ArenaColors.signalBlueDark),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: ArenaText.h3.copyWith(fontSize: 11),
      ),
    );
  }
}
