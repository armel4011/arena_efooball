import 'package:arena/core/services/match_recording_coordinator.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Modal bottom sheet with every recording action available from the
/// match room (PHASE 8 fallback when the floating overlay is killed by
/// the OEM or the user can't reach it). The same widget is reachable
/// from the floating button itself (tap → focusMain → autoShow this
/// sheet) so the two surfaces stay in sync.
class MatchRecordingActionsSheet extends ConsumerWidget {
  const MatchRecordingActionsSheet({super.key});

  static Future<void> show(BuildContext context) {
    // isScrollControlled: true so the sheet can grow past the default 50%
    // cap when the device has chunky bottom system bars (MIUI gesture nav
    // adds ~30 dp, which overflowed the 4-tile column on Android 15).
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const MatchRecordingActionsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final asyncState = ref.watch(coordinatorStateProvider);
    final state = asyncState.value ?? const CoordinatorIdle();
    final coord = ref.read(matchRecordingCoordinatorProvider);

    final isPaused = state is CoordinatorPaused;
    final isLive = state is CoordinatorRecording || state is CoordinatorPaused;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ArenaSectionTitle(
              _stateLabel(state, l10n),
              leading: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: _stateDotColor(state),
                  shape: BoxShape.circle,
                  boxShadow: ArenaUltra.glow(_stateDotColor(state)),
                ),
              ),
            ),
            const SizedBox(height: ArenaSpacing.md),
            if (isLive)
              ArenaRowGroup(
                indent: 48,
                children: [
                  if (isPaused)
                    _ActionTile(
                      icon: Icons.play_arrow,
                      color: ArenaColors.success,
                      label: l10n.recordingActionResume,
                      onTap: () {
                        coord.resume();
                        Navigator.of(context).pop();
                      },
                    )
                  else
                    _ActionTile(
                      icon: Icons.pause,
                      color: ArenaColors.warning,
                      label: l10n.recordingActionPause,
                      onTap: () {
                        coord.pause();
                        Navigator.of(context).pop();
                      },
                    ),
                  _ActionTile(
                    icon: Icons.save_alt,
                    color: ArenaColors.success,
                    label: l10n.recordingActionSaveStop,
                    onTap: () => _onStopAndExport(context, coord),
                  ),
                  _ActionTile(
                    icon: Icons.stop_circle_outlined,
                    color: ArenaColors.danger,
                    label: l10n.recordingActionForfeit,
                    onTap: () async {
                      final ok = await confirmForfeit(context);
                      if (!ok || !context.mounted) return;
                      Navigator.of(context).pop();
                      await coord.declareForfeit();
                    },
                  ),
                ],
              )
            else
              Text(
                l10n.recordingNoRecordingInProgress,
                style: ArenaText.bodyMuted.copyWith(fontSize: 13),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _onStopAndExport(
    BuildContext context,
    MatchRecordingCoordinator coord,
  ) async {
    Navigator.of(context).pop();
    try {
      await coord.stopCleanly();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[recording] stopAndExport stopCleanly failed: $e\n$st');
      }
    }
  }

  Color _stateDotColor(CoordinatorState s) => switch (s) {
        CoordinatorRecording() => ArenaColors.danger,
        CoordinatorPaused() => ArenaColors.warning,
        CoordinatorForfeited() => ArenaColors.danger,
        CoordinatorStopped() => ArenaColors.silver,
        CoordinatorIdle() => ArenaColors.silver,
      };

  String _stateLabel(CoordinatorState s, AppLocalizations l10n) => switch (s) {
        CoordinatorRecording() => l10n.recordingStateRecording,
        CoordinatorPaused() => l10n.recordingStatePaused,
        CoordinatorForfeited() => l10n.recordingStateForfeited,
        CoordinatorStopped() => l10n.recordingStateStopped,
        CoordinatorIdle() => l10n.recordingStateIdle,
      };
}

/// Le forfait donne la victoire à l'adversaire : toujours confirmé.
Future<bool> confirmForfeit(BuildContext context) async {
  final l10n = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.recordingForfeitConfirmTitle, style: ArenaText.section),
      content: Text(l10n.recordingForfeitConfirmBody, style: ArenaText.body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l10n.recordingForfeitConfirmCancel),
        ),
        TextButton(
          key: const ValueKey('forfeit-confirm'),
          style: TextButton.styleFrom(foregroundColor: ArenaColors.danger),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(l10n.recordingForfeitConfirmOk),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ArenaListRow(
      icon: icon,
      color: color,
      title: label,
      onTap: onTap,
    );
  }
}

/// Stream of the coordinator's current state. Exposed here so the
/// match-room banner and the actions sheet share the same source of
/// truth without redeclaring a private provider in each file.
final coordinatorStateProvider = StreamProvider<CoordinatorState>((ref) {
  final coord = ref.watch(matchRecordingCoordinatorProvider);
  return coord.stateStream;
});

/// Emits each time the overlay sends a focusMain — used by the match
/// room widget to auto-open the actions sheet right after ARENA comes
/// back to front from a tap on the floating button.
final coordinatorFocusRequestsProvider = StreamProvider<void>((ref) {
  final coord = ref.watch(matchRecordingCoordinatorProvider);
  return coord.focusRequests;
});

/// Emits when the overlay's mini "save & stop" button is tapped — the
/// match-room widget exports the just-finished MP4 via GalleryExporter
/// and shows a snackbar. Carries the local file path (or null on
/// stop failure).
final coordinatorSaveStopRequestsProvider = StreamProvider<String?>((ref) {
  final coord = ref.watch(matchRecordingCoordinatorProvider);
  return coord.saveStopRequests;
});

/// Emits le matchId quand l'overlay envoie `ask_go_live` (5ᵉ mini) :
/// le recording a déjà été stoppé par le coordinator, le listener
/// dans `MatchRecordingLifecycle` doit appeler `joinAsBroadcaster`.
/// Échecs d'envoi du score saisi pendant la capture (bouton flottant ou
/// notification) : la salle de match les affiche si elle est ouverte.
final coordinatorScoreErrorsProvider = StreamProvider<Object>((ref) {
  final coord = ref.watch(matchRecordingCoordinatorProvider);
  return coord.scoreSubmitErrors;
});

final coordinatorGoLiveRequestsProvider = StreamProvider<String>((ref) {
  final coord = ref.watch(matchRecordingCoordinatorProvider);
  return coord.goLiveRequests;
});
