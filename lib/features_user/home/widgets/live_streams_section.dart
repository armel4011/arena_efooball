import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_user/home/widgets/home_error_row.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Section "LIVE NOW" : affiche le stream public le plus récent dans une
/// card hero (gradient game-themed) + compteur `+N autres` si plusieurs.
/// Le lien "View all" vers `/streams` est placé directement dans la
/// caption de section côté `home_page.dart`. Source :
/// `activePublicStreamsProvider`.
class LiveStreamsSection extends ConsumerWidget {
  const LiveStreamsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(activePublicStreamsProvider);
    return async.when(
      loading: () => const _LiveLoadingCard(),
      error: (e, _) =>
          HomeErrorRow(message: '${l10n.liveStreamsErrorPrefix}$e'),
      data: (streams) {
        if (streams.isEmpty) return const _LiveEmptyCard();
        return _LiveStreamCard(
          stream: streams.first,
          allCount: streams.length,
        );
      },
    );
  }
}

/// Card hero pour le stream le plus récent : visuel « live », badge LIVE
/// pulsant, compteur `+N autres` éventuel, titre géant.
class _LiveStreamCard extends StatelessWidget {
  const _LiveStreamCard({required this.stream, required this.allCount});

  final MatchStream stream;
  final int allCount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final matchId = stream.matchId;

    return ArenaSurface(
      accent: ArenaColors.neonRed,
      image: ArenaVisuals.live,
      onTap: () => context.push(UserRoutes.watchStreamPath(matchId)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: ArenaSpacing.sm,
            runSpacing: ArenaSpacing.xs,
            children: [
              ArenaBadge(
                label: l10n.liveStreamsBadgeLive,
                variant: ArenaBadgeVariant.live,
              ),
              if (allCount > 1)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: ArenaColors.void_.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(ArenaRadius.round),
                  ),
                  child: Text(
                    l10n.liveStreamsOthersCount(allCount - 1),
                    style: ArenaText.badge.copyWith(color: ArenaColors.bone),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 40),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ArenaChromeText(
                      'MATCH N°${matchId.substring(0, matchId.length > 8 ? 8 : matchId.length).toUpperCase()}',
                      style: ArenaText.h1,
                      fit: true,
                    ),
                    Text(
                      l10n.liveStreamsTapToWatch,
                      style: ArenaText.body,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: ArenaUltra.button(ArenaColors.neonRed),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: ArenaColors.bone,
                  size: 28,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// État loading : surface de même gabarit avec indicateur centré, pour
/// limiter le saut de mise en page au resolve.
class _LiveLoadingCard extends StatelessWidget {
  const _LiveLoadingCard();
  @override
  Widget build(BuildContext context) => const ArenaSurface(
        padding: EdgeInsets.symmetric(vertical: 44),
        child: Center(
          child: SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
}

/// État empty : "Aucun live en cours" centré, icône TV éteinte.
class _LiveEmptyCard extends StatelessWidget {
  const _LiveEmptyCard();
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaSurface(
      padding: const EdgeInsets.symmetric(
        horizontal: ArenaSpacing.lg,
        vertical: ArenaSpacing.xxl,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const ArenaIconTile(
            icon: Icons.tv_off_outlined,
            color: ArenaColors.silver,
          ),
          const SizedBox(width: ArenaSpacing.md),
          Flexible(
            child: Text(
              l10n.liveStreamsEmptyState,
              style: ArenaTypography.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
