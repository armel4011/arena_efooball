import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:arena/core/services/agora_multi_streaming_service.dart';
import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/match_stream_repository.dart';
import 'package:arena/features_admin/streams_admin/admin_multi_stream_controller.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// VAGUE 5 · Modération des streams live (desktop).
///
/// Porte `AdminStreamModerationPage` (mobile) vers Fluent UI. Réutilise
/// tels quels les providers mobiles : [activePublicStreamsProvider] pour
/// la liste des streams publics actifs et [adminMultiStreamStatesProvider]
/// pour joindre en parallèle chaque canal Agora en audience et émettre
/// l'uid distant.
///
/// La logique Agora (service [AgoraMultiStreamingService] + token client)
/// est strictement audience : aucune publication caméra/micro, donc aucune
/// permission Android/iOS n'est requise et le code fonctionne tel quel sur
/// Windows. Le widget [AgoraVideoView] de `agora_rtc_engine` rend la vidéo
/// distante sur Windows avec la même API que mobile.
///
/// Chaque tuile : aperçu vidéo (ou placeholder), identifiant du match,
/// streamer, bouton « Regarder » → `/streams/watch/<matchId>` et bouton
/// « Couper le stream » (modération `is_public = false` + audit log).
class DesktopStreamModerationPage extends ConsumerWidget {
  const DesktopStreamModerationPage({super.key});

  /// Construit l'URL `/streams/watch/<matchId>`.
  ///
  /// Le pattern de route correspondant (`/streams/watch/:matchId`) sera
  /// branché côté router lorsque la Vague 5 sera intégrée ; ce helper
  /// reste local pour ne pas modifier `AdminDesktopRoutes`.
  static String watchPath(String matchId) => '/streams/watch/$matchId';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streamsAsync = ref.watch(activePublicStreamsProvider);
    // Souscrit aux états multi-tuiles : déclenche les joins Agora en
    // audience pour chaque stream public actif (sync via ref.listen
    // interne au provider).
    final tiles = ref.watch(adminMultiStreamStatesProvider).value ?? const {};

    return DeskPage(
      title: 'STREAMS LIVE',
      actions: [
        DeskRefresh(
          onPressed: () => ref.invalidate(activePublicStreamsProvider),
        ),
      ],
      child: streamsAsync.when(
        loading: () => const Center(child: ProgressRing()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(ArenaDesktop.pagePadding),
          child: InfoBar(
            title: const Text('Impossible de charger les streams'),
            content: Text('$e'),
            severity: InfoBarSeverity.error,
          ),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const _EmptyState();
          }
          return ListView(
            padding: kDeskListPadding,
            children: [
              _ModerationNotice(count: list.length),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  // 2 à 4 colonnes selon la largeur disponible.
                  final columns = constraints.maxWidth >= 1500
                      ? 4
                      : constraints.maxWidth >= 1100
                          ? 3
                          : 2;
                  final tileWidth = (constraints.maxWidth -
                          (columns - 1) * ArenaDesktop.cardGap) /
                      columns;
                  return Wrap(
                    spacing: ArenaDesktop.cardGap,
                    runSpacing: ArenaDesktop.cardGap,
                    children: [
                      for (final stream in list)
                        SizedBox(
                          width: tileWidth,
                          child: _StreamTile(
                            stream: stream,
                            tileState: tiles[stream.matchId],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Widgets privés
// ─────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ArenaOrb(asset: ArenaVisuals.live),
            const DeskTitle('Aucun stream en cours', size: 40),
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              'Les streams publics des matchs en cours apparaîtront ici.',
              style: deskMuted,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModerationNotice extends StatelessWidget {
  const _ModerationNotice({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return ArenaNotice(
      color: ArenaColors.neonRed,
      icon: FluentIcons.streaming,
      title: '$count stream${count > 1 ? 's' : ''} '
          'public${count > 1 ? 's' : ''} actif${count > 1 ? 's' : ''}',
      message: 'Couper un stream est journalisé dans admin_audit_log avec '
          'votre identifiant admin.',
    );
  }
}

class _StreamTile extends ConsumerWidget {
  const _StreamTile({required this.stream, required this.tileState});

  final MatchStream stream;
  final MultiTileState? tileState;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DeskCard(
      fill: false,
      accent: ArenaColors.neonRed,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── Aperçu vidéo ──────────────────────────────────────────
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _TilePreview(state: tileState),
                const Positioned(
                  top: 14,
                  left: 14,
                  child: DeskBadge('LIVE', color: ArenaColors.neonRed),
                ),
                Positioned(
                  top: 14,
                  right: 14,
                  child: _MatchTag(matchId: stream.matchId),
                ),
              ],
            ),
          ),
          // ─── Infos + actions ───────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DeskTitle('Match ${_short(stream.matchId)}', size: 40),
                Text(
                  'Streamer ${_short(stream.playerId)}',
                  style: deskBody,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DeskButton(
                        label: 'Regarder',
                        icon: FluentIcons.play_solid,
                        color: ArenaColors.signalBlue,
                        expand: true,
                        onPressed: () => context.go(
                          DesktopStreamModerationPage.watchPath(stream.matchId),
                        ),
                      ),
                    ),
                    const SizedBox(width: ArenaSpacing.md),
                    Expanded(
                      flex: 2,
                      child: Tooltip(
                        message: 'Couper le stream',
                        child: DeskButton(
                          label: 'Couper',
                          expand: true,
                          onPressed: () => _confirmCut(context, ref),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _short(String id) =>
      id.length <= 8 ? id : id.substring(0, 8);

  Future<void> _confirmCut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Couper ce stream ?'),
        content: const Text(
          'Le stream sera retiré de la liste publique et les viewers '
          'seront déconnectés. Cette action est journalisée.',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.all(ArenaColors.neonRed),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Couper'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _cut(context, ref);
  }

  Future<void> _cut(BuildContext context, WidgetRef ref) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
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
        afterState: {'match_id': stream.matchId, 'from': 'desktop_grid'},
      );
      if (!context.mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: const Text('Stream coupé'),
          severity: InfoBarSeverity.success,
          onClose: close,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: const Text('Échec de la coupure'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
          onClose: close,
        ),
      );
    }
  }
}

/// Aperçu de la tuile : `AgoraVideoView` si le flux distant est arrivé,
/// sinon un placeholder (chargement ou échec).
class _TilePreview extends ConsumerWidget {
  const _TilePreview({required this.state});

  final MultiTileState? state;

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
        const ArenaVisual(asset: ArenaVisuals.live, veil: ArenaVeil.screen),
        Center(
          child: switch (s) {
            MultiTileFailed() => const Icon(
                FluentIcons.error_badge,
                size: 30,
                color: ArenaColors.silver,
              ),
            MultiTileJoined() => Text('Attente du flux…', style: deskBody),
            _ => const ProgressRing(),
          },
        ),
      ],
    );
  }
}

class _MatchTag extends StatelessWidget {
  const _MatchTag({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context) {
    final short = matchId.length <= 6 ? matchId : matchId.substring(0, 6);
    return DeskTag('M-$short');
  }
}
