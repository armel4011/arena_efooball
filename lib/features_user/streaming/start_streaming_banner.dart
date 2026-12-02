import 'package:arena/core/services/agora_streaming_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Inline banner displayed inside `MatchRoomPage` when the admin has
/// flipped the HOME's recording row to `is_public = true`.
///
/// Behavior:
///   * if no public stream row exists for the match → renders nothing,
///   * if the public row's owner is the current user → renders the
///     "Démarrer la diffusion live" CTA,
///   * otherwise (the OPPONENT is the broadcaster) → renders a passive
///     "Match diffusé en direct" indicator without a CTA.
class StartStreamingBanner extends ConsumerWidget {
  const StartStreamingBanner({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final streamsAsync = ref.watch(matchStreamsByMatchProvider(matchId));
    final myId = ref.watch(currentSessionProvider)?.user.id;

    return streamsAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (streams) {
        final publicStream = streams.where((s) => s.isPublic && s.isActive);
        if (publicStream.isEmpty) return const SizedBox.shrink();

        final stream = publicStream.first;
        final isMine = myId != null && stream.playerId == myId;

        // Affiche "Tu diffuses ce match en direct" plutôt que "Démarrer"
        // une fois qu'Agora a joint le channel. Empêche le user de
        // re-tapper sur Démarrer (qui throw "already joined").
        final agoraState =
            ref.watch(agoraSessionStateProvider).valueOrNull;
        final alreadyStreaming =
            agoraState is AgoraJoining || agoraState is AgoraJoined;

        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ArenaSpacing.md,
            vertical: ArenaSpacing.sm,
          ),
          child: ArenaSurface(
            accent: ArenaColors.danger,
            glow: true,
            padding: const EdgeInsets.all(ArenaSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const ArenaIconTile(
                      icon: Icons.live_tv,
                      color: ArenaColors.danger,
                      size: 44,
                    ),
                    const SizedBox(width: ArenaSpacing.md),
                    Expanded(
                      child: Text(
                        isMine
                            ? (alreadyStreaming
                                ? l10n.startStreamingAlreadyLive
                                : l10n.startStreamingSelected)
                            : l10n.startStreamingOpponentLive,
                        style: ArenaText.h3,
                      ),
                    ),
                  ],
                ),
                if (isMine && !alreadyStreaming) ...[
                  const SizedBox(height: ArenaSpacing.md),
                  ArenaButton(
                    fullWidth: true,
                    label: l10n.startStreamingStartButton,
                    onPressed: () async {
                      final svc = ref.read(agoraStreamingServiceProvider);
                      try {
                        await svc.joinAsBroadcaster(matchId: matchId);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(l10n.startStreamingStartedSnack),
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.startStreamingErrorSnack(e))),
                        );
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
