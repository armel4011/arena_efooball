import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/services/match_viewers_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Lists every match an admin has flagged as a live Agora stream.
///
/// Streams appear automatically when the admin flips `is_public = true`
/// on the HOME's recording row, and disappear when they flip it back
/// or when the broadcaster ends the session. Backed by
/// [activePublicStreamsProvider] which uses Supabase realtime, so
/// the list updates live.
class LiveStreamsPage extends ConsumerWidget {
  const LiveStreamsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final streamsAsync = ref.watch(activePublicStreamsProvider);

    return Scaffold(
      backgroundColor: ArenaColors.void_,
      appBar: ArenaAppBar(title: l10n.liveStreamsAppBarTitle),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: streamsAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: ArenaColors.neonRed),
          ),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Text(
                '${l10n.liveStreamsErrorPrefixV2}$e',
                style: ArenaText.body.copyWith(color: ArenaColors.danger),
                textAlign: TextAlign.center,
              ),
            ),
          ),
          data: (streams) {
            if (streams.isEmpty) {
              return EmptyState(
                title: l10n.liveStreamsEmptyTitle,
                description: l10n.liveStreamsEmptyDescription,
                icon: Icons.live_tv_outlined,
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.only(bottom: ArenaSpacing.xl),
              itemCount: streams.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: ArenaSpacing.md),
              itemBuilder: (context, index) {
                final card = _LiveStreamCard(
                  stream: streams[index],
                  hero: index == 0,
                  count: streams.length,
                );
                if (index == 0) return card;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                  ),
                  child: card,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Pulsing red dot + "N STREAMS LIVE" caption — mirrors the magazine-
/// sport mockup header ("● 3 STREAMS LIVE").
class _LiveCounter extends StatelessWidget {
  const _LiveCounter({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => _LivePill(
        label: '$count STREAM${count > 1 ? 'S' : ''} LIVE',
      );
}

/// Hero stream card. The first one in the list gets `hero: true` for
/// a taller "lead story" feel; the rest are compact.
///
/// Watches [matchViewerCountProvider] for this match — counts are
/// streamed live from the Supabase presence channel, so they animate
/// without a refresh.
class _LiveStreamCard extends ConsumerWidget {
  const _LiveStreamCard({
    required this.stream,
    required this.count,
    this.hero = false,
  });
  final MatchStream stream;
  final int count;
  final bool hero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final viewerAsync = ref.watch(matchViewerCountProvider(stream.matchId));
    final viewers = viewerAsync.maybeWhen(data: (n) => n, orElse: () => 0);

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Le compteur global tient lieu de badge LIVE sur la une.
            if (hero)
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _LiveCounter(count: count),
                ),
              )
            else ...[
              const _LivePill(label: 'LIVE'),
              const Spacer(),
            ],
            const SizedBox(width: ArenaSpacing.sm),
            _ViewerPill(count: viewers),
          ],
        ),
        SizedBox(height: hero ? 130 : 48),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hero)
                    ArenaChromeText(
                      'MATCH #${stream.matchId.substring(0, 8).toUpperCase()}',
                      style: ArenaText.display.copyWith(fontSize: 46),
                    )
                  else
                    Text(
                      'MATCH #${stream.matchId.substring(0, 8).toUpperCase()}',
                      style: ArenaText.h1,
                    ),
                  const SizedBox(height: ArenaSpacing.xs),
                  Text(
                    '${l10n.liveStreamsBroadcastByPrefix}'
                    '${stream.playerId.substring(0, 8)}…',
                    style: ArenaText.body,
                  ),
                ],
              ),
            ),
            const SizedBox(width: ArenaSpacing.md),
            _PlayBadge(size: hero ? 68 : 48),
          ],
        ),
      ],
    );

    void open() => context.push(UserRoutes.watchStreamPath(stream.matchId));

    if (!hero) {
      return ArenaSurface(
        accent: ArenaColors.neonRed,
        image: ArenaVisuals.duel,
        onTap: open,
        child: content,
      );
    }
    return Stack(
      children: [
        const Positioned.fill(
          child: ArenaVisual(asset: ArenaVisuals.live, veil: ArenaVeil.bottom),
        ),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: open,
            child: Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: content,
            ),
          ),
        ),
      ],
    );
  }
}

/// Rond « lecture » (décoratif : toute la carte est tactile).
class _PlayBadge extends StatelessWidget {
  const _PlayBadge({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: ArenaUltra.button(ArenaColors.neonRed),
          boxShadow: ArenaUltra.glow(ArenaColors.neonRed),
        ),
        child: Icon(
          Icons.play_arrow_rounded,
          color: ArenaColors.bone,
          size: size * 0.6,
        ),
      );
}

/// LIVE pill — point pulsant + libellé, rouge en relief.
class _LivePill extends StatelessWidget {
  const _LivePill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: ArenaUltra.button(ArenaColors.neonRed),
        borderRadius: BorderRadius.circular(ArenaRadius.round),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _PulsingDot(color: ArenaColors.bone),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: ArenaText.badge.copyWith(color: ArenaColors.bone),
            ),
          ),
        ],
      ),
    );
  }
}

/// Eye icon + viewer count — translucent black pill, mono digits.
class _ViewerPill extends StatelessWidget {
  const _ViewerPill({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: ArenaUltra.glass,
        borderRadius: BorderRadius.circular(ArenaRadius.round),
        border: Border.all(color: ArenaColors.borderHi),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.remove_red_eye_outlined,
            size: 14,
            color: ArenaColors.bone,
          ),
          const SizedBox(width: 4),
          Text(
            '$count',
            style: ArenaText.monoSmall.copyWith(color: ArenaColors.bone),
          ),
        ],
      ),
    );
  }
}

/// Single-ticker pulsing dot — opacity 0.85↔1.0 over 1.5s with glow.
class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color});
  final Color color;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.85, end: 1).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Opacity(
        opacity: _anim.value,
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: widget.color, blurRadius: _anim.value * 8),
            ],
          ),
        ),
      ),
    );
  }
}
