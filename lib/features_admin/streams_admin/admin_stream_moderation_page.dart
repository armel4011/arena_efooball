import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/services/agora_multi_streaming_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_admin/streams_admin/admin_multi_stream_controller.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// PHASE 11 · A12 — multi-stream moderation grid avec vraies vidéos
/// live (multiplex via [AgoraMultiStreamingService] + `joinChannelEx`).
///
/// Reads live public streams via [activePublicStreamsProvider]. Pour
/// chaque match actif, [adminMultiStreamStatesProvider] join un canal
/// audience en parallèle et émet l'uid distant dès qu'il arrive — la
/// tuile affiche alors `AgoraVideoView`. L'audio est mute par défaut
/// (4 streams = bouillie) ; tap sur une tuile = focus audio (mute tous
/// les autres). Retap = mute global.
///
/// Le kill switch flip `streams.is_public = false`, audit log inchangé.
class AdminStreamModerationPage extends ConsumerWidget {
  const AdminStreamModerationPage({super.key});

  static const _capacity = 6;
  static const _gradients = <LinearGradient>[
    ArenaColors.streamSlot1Gradient,
    ArenaColors.streamSlot2Gradient,
    ArenaColors.streamSlot3Gradient,
    ArenaColors.streamSlot4Gradient,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streams = ref.watch(activePublicStreamsProvider);
    final tiles =
        ref.watch(adminMultiStreamStatesProvider).value ?? const {};

    return Scaffold(
      appBar: const ArenaAppBar(title: '🔴 STREAMS'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: streams.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              child: Text(
                'Erreur de chargement : $e',
                style: ArenaText.bodyMuted,
              ),
            ),
            data: (list) => ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                _SummaryCard(streams: list),
                const SizedBox(height: ArenaSpacing.md),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(ArenaSpacing.lg),
                    child: Text(
                      'Aucun stream public actif.',
                      style: ArenaText.bodyMuted,
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  GridView(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisExtent:
                          140 + MediaQuery.textScalerOf(context).scale(80),
                      crossAxisSpacing: ArenaSpacing.sm,
                      mainAxisSpacing: ArenaSpacing.sm,
                    ),
                    children: [
                      for (var i = 0; i < list.length; i++)
                        _StreamTile(
                          stream: list[i],
                          gradient: _gradients[i % _gradients.length],
                          tileState: tiles[list[i].matchId],
                        ),
                      if (list.length < _capacity)
                        _EmptySlot(
                          used: list.length,
                          total: _capacity,
                        ),
                    ],
                  ),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaNotice(
                  color: ArenaColors.statusWarn,
                  message:
                      '⚠ Couper un stream est journalisé dans admin_audit_log '
                      'avec ton ID admin. Tap une tuile = focus audio.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.streams});
  final List<MatchStream> streams;

  @override
  Widget build(BuildContext context) {
    final plural = streams.length > 1 ? 's' : '';
    return Row(
      children: [
        ArenaChromeText(
          '${streams.length}',
          style: ArenaText.display.copyWith(fontSize: 104),
        ),
        const SizedBox(width: ArenaSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (streams.isNotEmpty)
                const ArenaBadge(
                  label: 'LIVE',
                  variant: ArenaBadgeVariant.live,
                ),
              const SizedBox(height: ArenaSpacing.xs),
              Text(
                '${streams.length} stream$plural actif$plural',
                style: ArenaText.section,
              ),
              Text(
                'Sur ${AdminStreamModerationPage._capacity} max simultanés',
                style: ArenaText.body,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Row(
                children: [
                  for (var i = 0; i < AdminStreamModerationPage._capacity; i++)
                    Expanded(
                      child: Container(
                        height: 6,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: i < streams.length
                              ? Theme.of(context).colorScheme.primary
                              : ArenaColors.steel,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StreamTile extends ConsumerWidget {
  const _StreamTile({
    required this.stream,
    required this.gradient,
    required this.tileState,
  });

  final MatchStream stream;
  final LinearGradient gradient;
  final MultiTileState? tileState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ts = tileState;
    final audioFocused = ts is MultiTileJoined && ts.audioFocused;

    final accent =
        audioFocused ? ArenaColors.signalBlue : ArenaColors.neonRed;
    return Container(
      decoration: BoxDecoration(
        gradient: ArenaUltra.glass,
        borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
        boxShadow: audioFocused ? ArenaUltra.glow(accent) : ArenaUltra.relief,
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
        border: Border.all(
          color: accent.withValues(alpha: audioFocused ? 1 : 0.5),
          width: audioFocused ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () =>
                  context.push(AdminRoutes.streamWatchPath(stream.matchId)),
              onLongPress: () => ref
                  .read(agoraMultiStreamingServiceProvider)
                  .focusAudio(stream.matchId),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _TileMedia(state: ts, gradient: gradient),
                  const Positioned(
                    top: ArenaSpacing.sm,
                    left: ArenaSpacing.sm,
                    child: ArenaBadge(
                      label: 'LIVE',
                      variant: ArenaBadgeVariant.live,
                    ),
                  ),
                  Positioned(
                    top: ArenaSpacing.sm,
                    right: ArenaSpacing.sm,
                    child: ArenaIconTile(
                      icon: audioFocused ? Icons.volume_up : Icons.volume_off,
                      color: audioFocused ? accent : ArenaColors.bone,
                      size: 32,
                    ),
                  ),
                  Positioned(
                    bottom: ArenaSpacing.xs,
                    left: ArenaSpacing.xs,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ArenaSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: ArenaColors.blackPure.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(ArenaRadius.sm),
                      ),
                      child: Text(
                        'M-${stream.matchId.substring(0, 6)}',
                        style: ArenaText.mono,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(ArenaSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Streamer ${stream.playerId.substring(0, 6)}',
                    style: ArenaText.h3,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaButton(
                  label: '🔇 COUPER',
                  variant: ArenaButtonVariant.danger,
                  fullWidth: true,
                  onPressed: () => _cut(context, ref),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cut(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Couper ce stream ?'),
        content: const Text(
          'Le stream sera retiré de la liste publique et les viewers '
          'seront déconnectés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('ANNULER'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
            child: const Text('COUPER'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    try {
      await ref.read(matchStreamRepositoryProvider).setStreamingPublic(
            streamId: stream.id,
            isPublic: false,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'stream_cut',
        targetType: 'stream',
        targetId: stream.id,
        afterState: {'match_id': stream.matchId},
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Stream coupé.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : $e')),
      );
    }
  }
}

class _TileMedia extends ConsumerWidget {
  const _TileMedia({required this.state, required this.gradient});

  final MultiTileState? state;
  final LinearGradient gradient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    if (s is MultiTileJoined && s.remoteUid != null) {
      final engine = ref.watch(agoraMultiStreamingServiceProvider).engine;
      if (engine != null) {
        return AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: engine,
            canvas: VideoCanvas(uid: s.remoteUid),
            connection: s.connection,
          ),
        );
      }
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: gradient)),
        const ArenaVisual(asset: ArenaVisuals.live, veil: ArenaVeil.bottom, opaque: true),
        Center(
          child: switch (s) {
            MultiTileFailed() => Icon(
                Icons.error_outline,
                size: 20,
                color: ArenaColors.bone.withValues(alpha: 0.7),
              ),
            _ => const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          },
        ),
      ],
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.used, required this.total});

  final int used;
  final int total;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedPainter(),
      child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.md),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '+',
                style: ArenaText.bigNumber.copyWith(color: ArenaColors.silver),
              ),
              const SizedBox(height: 4),
              Text(
                'Slot libre',
                style: ArenaText.section,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 2),
              Text(
                '$used/$total utilisés',
                style: ArenaText.body,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Contour en pointillés d'un emplacement libre.
class _DashedPainter extends CustomPainter {
  const _DashedPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(ArenaUltra.cardRadius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = ArenaColors.silverDim;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, d + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) => false;
}
