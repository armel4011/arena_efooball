part of 'chat_page.dart';

class _ChatAppBar extends StatelessWidget {
  const _ChatAppBar({
    required this.matchId,
    required this.opponent,
    required this.peerTyping,
    required this.peerOnline,
    required this.onBack,
  });

  final String matchId;
  final Profile? opponent;
  final bool peerTyping;
  final bool peerOnline;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final username = opponent?.username ?? l10n.chatAppBarUsernameFallback;
    final initials = username.isEmpty ? '?' : username[0].toUpperCase();
    // Hiérarchie : typing > online > offline. Le typing implique online
    // mais on garde le label dédié pour le feedback live.
    final subtitle = peerTyping
        ? l10n.chatAppBarTyping
        : peerOnline
            ? l10n.chatAppBarOnline
            : l10n.chatAppBarOffline;
    final subtitleColor =
        peerOnline ? ArenaColors.statusOk : ArenaColors.silver;

    return ChatHeader(
      title: username,
      subtitle: subtitle,
      subtitleStyle: ArenaText.bodyMuted.copyWith(
        color: subtitleColor,
        fontStyle: peerTyping ? FontStyle.italic : FontStyle.normal,
      ),
      onBack: onBack,
      // Phase 13 — tap sur l'identité du peer ouvre son profil public.
      onIdentityTap: opponent == null
          ? null
          : () => context.push(
                UserRoutes.publicProfilePath(opponent!.username),
              ),
      avatar: Stack(
        children: [
          ArenaAvatar(
            initials: initials,
            color: inboxAvatarFor(username),
            imageUrl: opponent?.avatarUrl,
          ),
          if (peerOnline)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: ArenaColors.statusOk,
                  shape: BoxShape.circle,
                  border: Border.all(color: ArenaColors.void_, width: 2),
                ),
              ),
            ),
        ],
      ),
      onCall: () {
        final peer = opponent;
        if (peer == null) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => CallScreen(
              scope: 'match',
              id: matchId,
              calleeId: peer.id,
              peerName: peer.username,
            ),
            fullscreenDialog: true,
          ),
        );
      },
    );
  }
}

/// Petit avatar posé à gauche des bulles du correspondant.
class ChatPeerAvatar extends StatelessWidget {
  const ChatPeerAvatar({required this.peer, super.key});

  final Profile peer;

  @override
  Widget build(BuildContext context) => ArenaAvatar(
        initials: peer.username.isEmpty ? '?' : peer.username[0].toUpperCase(),
        color: inboxAvatarFor(peer.username),
        size: ArenaAvatarSize.sm,
        imageUrl: peer.avatarUrl,
      );
}

/// Bubble unitaire d'un message — partagée entre [ChatPage] (match) et
/// `FriendChatPage`. Long-press déclenche [onLongPress] (typiquement
/// "supprimer mon message").
class ChatBubble extends ConsumerWidget {
  const ChatBubble({
    required this.message,
    required this.isSelf,
    this.onLongPress,
    this.avatar,
    super.key,
  });

  final ChatMessage message;
  final bool isSelf;
  final VoidCallback? onLongPress;

  /// Avatar affiché à gauche de la bulle (messages du correspondant).
  final Widget? avatar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (message.type == 'room_code') {
      return _RoomCodeBubble(message: message);
    }

    final isDeleted = message.deletedAt != null;
    final hasMedia = !isDeleted && message.mediaUrl != null;

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: isSelf
              ? ArenaUltra.edge(ArenaColors.signalBlue)
              : ArenaUltra.glassEdge,
          radius: 18,
        ),
        child: DecoratedBox(
          // Self → bleu plein ; correspondant → verre sombre (lisible
          // au-dessus du visuel de fond).
          decoration: BoxDecoration(
            gradient: isSelf
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      ArenaColors.signalBlue,
                      ArenaColors.signalBlueDark,
                    ],
                  )
                : ArenaUltra.glass,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: hasMedia
                ? const EdgeInsets.all(ArenaSpacing.xs)
                : const EdgeInsets.fromLTRB(
                    ArenaSpacing.lg,
                    ArenaSpacing.md,
                    ArenaSpacing.lg,
                    ArenaSpacing.sm,
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (isDeleted)
                  Text(
                    l10n.chatMessageDeleted,
                    style: ArenaTypography.bodyMedium.copyWith(
                      color: isSelf
                          ? ArenaColors.bone.withValues(alpha: 0.7)
                          : ArenaColors.silver,
                      fontStyle: FontStyle.italic,
                    ),
                  )
                else ...[
                  if (hasMedia)
                    _MediaPreview(
                      pathInBucket: message.mediaUrl!,
                      mediaType: message.mediaType,
                    ),
                  if (message.content.isNotEmpty)
                    Padding(
                      padding: hasMedia
                          ? const EdgeInsets.fromLTRB(
                              ArenaSpacing.sm,
                              ArenaSpacing.xs,
                              ArenaSpacing.sm,
                              0,
                            )
                          : EdgeInsets.zero,
                      child: Text(
                        message.content,
                        style: ArenaTypography.bodyMedium.copyWith(
                          color: ArenaColors.bone,
                        ),
                      ),
                    ),
                ],
                Padding(
                  padding: hasMedia
                      ? const EdgeInsets.symmetric(
                          horizontal: ArenaSpacing.sm,
                          vertical: 2,
                        )
                      : const EdgeInsets.only(top: 2),
                  child: Text(
                    _formatTimestamp(message.createdAt, isSelf: isSelf),
                    style: ArenaText.monoSmall.copyWith(
                      color: isSelf ? ArenaColors.bone : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return GestureDetector(
      onLongPress: isDeleted ? null : onLongPress,
      child: Align(
        alignment: isSelf ? Alignment.centerRight : Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.xs),
          child: avatar == null
              ? bubble
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: ArenaSpacing.xs),
                      child: avatar,
                    ),
                    const SizedBox(width: ArenaSpacing.sm),
                    Flexible(child: bubble),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Charge l'image media via signed URL Storage (expire 1h). Le
/// `FutureBuilder` est keyé sur le path pour ne pas re-fetcher quand
/// la bubble est juste re-rendue.
class _MediaPreview extends ConsumerWidget {
  const _MediaPreview({required this.pathInBucket, required this.mediaType});

  final String pathInBucket;
  final String? mediaType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (mediaType != null && mediaType != 'image') {
      // V1: seules les images sont rendues. Video/audio en V1.5.
      return Container(
        height: 80,
        width: 200,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: ArenaColors.carbon,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '${l10n.chatMediaUnsupported}$mediaType (V1.5)',
          style: ArenaText.small,
        ),
      );
    }
    return FutureBuilder<String>(
      key: ValueKey('media_$pathInBucket'),
      future: ref.read(chatRepositoryProvider).signedMediaUrl(pathInBucket),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(
            width: 220,
            height: 160,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ArenaColors.carbon,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (snap.hasError || snap.data == null) {
          return Container(
            width: 220,
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ArenaColors.carbon,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.broken_image_outlined,
              color: ArenaColors.silver,
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedNetworkImage(
            imageUrl: snap.data!,
            fit: BoxFit.cover,
            width: 240,
            errorWidget: (_, __, ___) => Container(
              width: 220,
              height: 80,
              alignment: Alignment.center,
              color: ArenaColors.carbon,
              child: const Icon(
                Icons.broken_image_outlined,
                color: ArenaColors.silver,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RoomCodeBubble extends StatelessWidget {
  const _RoomCodeBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: message.content));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.chatRoomCodeCopied),
              duration: const Duration(seconds: 1),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.sm),
          child: ArenaSurface(
            accent: ArenaColors.gameEfoot,
            glow: true,
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.xl,
              vertical: ArenaSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.copy_outlined,
                      size: 18,
                      color: ArenaColors.gameEfoot,
                    ),
                    const SizedBox(width: ArenaSpacing.sm),
                    Flexible(
                      child: Text(message.content, style: ArenaText.roomCode),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(l10n.chatRoomCodeTapToCopy, style: ArenaText.bodyMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatTimestamp(DateTime? created, {required bool isSelf}) {
  if (created == null) return isSelf ? '✓✓' : '';
  final h = created.hour.toString().padLeft(2, '0');
  final m = created.minute.toString().padLeft(2, '0');
  return isSelf ? '$h:$m ✓✓' : '$h:$m';
}

/// Composer du chat (input texte + emoji + attach). Partagé entre
/// [ChatPage] (match) et `FriendChatPage`.
class ChatMessageInput extends StatelessWidget {
  const ChatMessageInput({
    required this.controller,
    required this.sending,
    required this.emojiActive,
    required this.onSend,
    required this.onToggleEmoji,
    required this.onAttach,
    super.key,
  });

  final TextEditingController controller;
  final bool sending;
  final bool emojiActive;
  final VoidCallback onSend;
  final VoidCallback onToggleEmoji;
  final VoidCallback onAttach;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.sm,
        vertical: ArenaSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: ArenaSurface(
              radius: 26,
              padding: const EdgeInsets.only(
                left: ArenaSpacing.xs,
                right: ArenaSpacing.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _ComposerIcon(
                    tooltip: emojiActive
                        ? l10n.chatInputTooltipKeyboard
                        : l10n.chatInputTooltipEmoji,
                    icon: emojiActive
                        ? Icons.keyboard_outlined
                        : Icons.emoji_emotions_outlined,
                    active: emojiActive,
                    onPressed: sending ? null : onToggleEmoji,
                  ),
                  _ComposerIcon(
                    tooltip: l10n.chatInputTooltipAttach,
                    icon: Icons.photo_camera_outlined,
                    onPressed: sending ? null : onAttach,
                  ),
                  Expanded(
                    // Champ sans cadre : c'est la surface qui le porte.
                    child: Theme(
                      data: Theme.of(context).copyWith(
                        inputDecorationTheme: const InputDecorationTheme(
                          border: InputBorder.none,
                          hintStyle: TextStyle(color: ArenaColors.silver),
                          contentPadding: EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                      child: ArenaTextField(
                        controller: controller,
                        hint: l10n.chatInputHint,
                        enabled: !sending,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 2000,
                        textInputAction: TextInputAction.newline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: ArenaUltra.button(
                sending ? ArenaColors.steel : ArenaColors.signalBlue,
              ),
              boxShadow:
                  sending ? null : ArenaUltra.glow(ArenaColors.signalBlue),
            ),
            child: IconButton(
              onPressed: sending ? null : onSend,
              color: ArenaColors.bone,
              constraints: const BoxConstraints.tightFor(width: 52, height: 52),
              icon: sending
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ),
        ],
      ),
    );
  }
}

class _ComposerIcon extends StatelessWidget {
  const _ComposerIcon({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 44, height: 52),
        icon: Icon(
          icon,
          color: active ? ArenaColors.signalBlue : ArenaColors.silver,
        ),
      );
}
