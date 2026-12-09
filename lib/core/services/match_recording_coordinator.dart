import 'dart:async';

import 'package:arena/core/services/bring_to_front.dart';
import 'package:arena/core/services/native_lifecycle_events.dart';
import 'package:arena/core/services/recording_overlay_controller.dart';
import 'package:arena/core/services/recording_service.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_user/recording/overlay/recording_overlay_messages.dart'
    show OverlayScore;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// High-level state of an in-progress recorded match.
sealed class CoordinatorState {
  const CoordinatorState();
}

class CoordinatorIdle extends CoordinatorState {
  const CoordinatorIdle();
}

class CoordinatorRecording extends CoordinatorState {
  const CoordinatorRecording({required this.matchId, required this.playerId});
  final String matchId;
  final String playerId;
}

class CoordinatorPaused extends CoordinatorState {
  const CoordinatorPaused({
    required this.matchId,
    required this.playerId,
    required this.graceUntil,
  });
  final String matchId;
  final String playerId;
  final DateTime graceUntil;
}

class CoordinatorForfeited extends CoordinatorState {
  const CoordinatorForfeited({
    required this.matchId,
    required this.reason,
    this.endedAt,
  });
  final String matchId;
  final String reason;
  final DateTime? endedAt;
}

class CoordinatorStopped extends CoordinatorState {
  const CoordinatorStopped({
    required this.matchId,
    this.localRecordingPath,
    this.endedAt,
  });
  final String matchId;
  final String? localRecordingPath;
  final DateTime? endedAt;
}

/// Orchestrates a recorded match end-to-end.
///
/// Glues together:
///   * [RecordingService] — actual screen recorder + DB session,
///   * [RecordingOverlayController] — floating button + IPC actions,
///   * [MatchRepository] — forfeit / event logging,
///   * [BringToFront] — best-effort "tap-short → wake ARENA".
///
/// The pause grace window (Q5 = 2 min) is enforced here, not in
/// [RecordingService]: the recorder keeps running, but if the player
/// doesn't tap "Continuer" within the window we declare the forfeit
/// automatically.
class MatchRecordingCoordinator {
  MatchRecordingCoordinator({
    required RecordingService recording,
    required RecordingOverlayController overlay,
    required MatchRepository matchRepository,
    required BringToFront bringToFront,
    Duration pauseGrace = const Duration(minutes: 2),
    Stream<OverlayScore>? nativeScores,
    Stream<String>? nativeRoomCodes,
  })  : _recording = recording,
        _overlay = overlay,
        _matches = matchRepository,
        _bringToFront = bringToFront,
        _pauseGrace = pauseGrace,
        _nativeScores = nativeScores,
        _nativeRoomCodes = nativeRoomCodes;

  final RecordingService _recording;
  final RecordingOverlayController _overlay;
  final MatchRepository _matches;
  final BringToFront _bringToFront;
  final Duration _pauseGrace;
  // Score / code saisis dans la notification de contrôle (repli quand le
  // bouton flottant est bloqué). Écoutés ICI, au niveau de l'app, et non par
  // la page du match : la page peut être fermée pendant que eFootball est
  // devant (activité tuée par Android) — le score n'était alors jamais envoyé.
  final Stream<OverlayScore>? _nativeScores;
  final Stream<String>? _nativeRoomCodes;

  // Échec d'envoi d'un score (réseau) : la page l'affiche si elle est ouverte.
  final _scoreErrorController = StreamController<Object>.broadcast();
  Stream<Object> get scoreSubmitErrors => _scoreErrorController.stream;

  final _stateController = StreamController<CoordinatorState>.broadcast();
  CoordinatorState _state = const CoordinatorIdle();

  // Fires every time the overlay sends focusMain, so the main app can
  // open the actions sheet alongside the activity coming to front.
  final _focusController = StreamController<void>.broadcast();
  Stream<void> get focusRequests => _focusController.stream;

  // Fires when the overlay's mini "save & stop" button is tapped — main
  // app calls stopCleanly() + GalleryExporter and shows a snackbar.
  // The Future-returning local-path is published as the event so the
  // listener can call gallery.saveVideoToGallery without re-reading
  // coordinator state (which has already moved to Stopped).
  final _saveStopController = StreamController<String?>.broadcast();
  Stream<String?> get saveStopRequests => _saveStopController.stream;

  // Fires quand l'overlay envoie `ask_go_live` (5ᵉ mini). Le
  // coordinator a déjà fait stopCleanly() au moment où il push sur ce
  // stream — il appartient au listener côté `MatchRecordingLifecycle`
  // de récupérer le matchId et d'appeler `joinAsBroadcaster`.
  final _goLiveController = StreamController<String>.broadcast();
  Stream<String> get goLiveRequests => _goLiveController.stream;

  StreamSubscription<OverlayAction>? _actionsSub;
  // Plafond de durée atteint : arrêt PROPRE (fichier récupéré, preuve scellée).
  StreamSubscription<void>? _maxDurationSub;
  // Codes room saisis dans le bouton flottant (nouveau flux : le HOME envoie
  // son code depuis le bouton rouge, pendant l'enregistrement).
  StreamSubscription<String>? _roomCodeSub;
  StreamSubscription<String>? _nativeRoomCodeSub;
  StreamSubscription<OverlayScore>? _scoreSub;
  StreamSubscription<OverlayScore>? _nativeScoreSub;
  bool _scoreInFlight = false;
  Timer? _graceTimer;

  // Captured for the duration of a session — needed to call markForfeit.
  String? _matchId;
  String? _playerId;
  String? _opponentId;

  // Guard contre les `stopCleanly()` concurrents. Sans ça, l'overlay
  // « Enregistrer et arrêter » et le listener `mediaProjectionDied`
  // (déclenché par le teardown natif du recording lui-même) appellent
  // tous les deux stop() en parallèle ; le 2ᵉ trouve `RecordingService`
  // en état Stopping → retourne null → émet `CoordinatorStopped(path=null)`
  // qui écrase l'émission valide du 1ᵉʳ.
  Future<String?>? _stoppingInFlight;

  CoordinatorState get state => _state;
  Stream<CoordinatorState> get stateStream => _stateController.stream;

  /// Starts recording + shows the overlay + listens to overlay actions.
  Future<void> startForMatch({
    required String matchId,
    required String playerId,
    required String opponentId,
    // Rôle + code de salle transmis à la notif native DÈS le démarrage (le HOME
    // voit alors « Envoyer code » tout de suite, sans dépendre d'un update tardif).
    bool isHome = false,
    String? roomCode,
  }) async {
    if (_state is! CoordinatorIdle &&
        _state is! CoordinatorStopped &&
        _state is! CoordinatorForfeited) {
      throw StateError('Coordinator already active for $_matchId');
    }

    _matchId = matchId;
    _playerId = playerId;
    _opponentId = opponentId;

    await _recording.start(
      matchId: matchId,
      playerId: playerId,
      isHome: isHome,
      roomCode: roomCode,
    );
    // Transforme l'overlay code-sender du HOME s'il est déjà ouvert, sinon
    // affiche le bouton d'enregistrement (quirk MIUI #4 : pas de 2ᵉ show).
    //
    // BEST-EFFORT : le bouton flottant est du CONFORT, pas la preuve. Le bring-up
    // overlay peut lever `MissingPluginException` (canal `x-slayer/overlay` de
    // l'engine overlay indisponible selon l'état OEM). Sans cette garde,
    // l'exception ferait ÉCHOUER tout le démarrage de l'enregistrement (bannière
    // « Recording indisponible ») alors que la MediaProjection a bien démarré. On
    // avale donc l'échec overlay : l'enregistrement continue quoi qu'il arrive.
    try {
      await _overlay.startOrMorphToRecording(matchId: matchId);
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[coordinator] overlay bring-up failed (non-fatal): $e');
      }
    }

    await _actionsSub?.cancel();
    _actionsSub = _overlay.actions.listen(_onOverlayAction);

    await _maxDurationSub?.cancel();
    _maxDurationSub =
        _recording.maxDurationReached.listen((_) => unawaited(stopCleanly()));

    // Le HOME envoie son code eFootball depuis le bouton flottant → persiste
    // en base (room_code uniquement, sans toucher au statut in_progress).
    await _roomCodeSub?.cancel();
    _roomCodeSub = _overlay.roomCodeSubmissions.listen(_onRoomCodeSubmitted);
    await _nativeRoomCodeSub?.cancel();
    _nativeRoomCodeSub = _nativeRoomCodes?.listen(_onRoomCodeSubmitted);

    // Score saisi depuis le bouton flottant ou la notification de contrôle.
    await _scoreSub?.cancel();
    _scoreSub = _overlay.scoreSubmissions.listen(_onScoreSubmitted);
    await _nativeScoreSub?.cancel();
    _nativeScoreSub = _nativeScores?.listen(_onScoreSubmitted);

    _emit(CoordinatorRecording(matchId: matchId, playerId: playerId));
  }

  /// Score saisi pendant la capture. Mappe mon/adverse → joueur 1/2 selon la
  /// place du joueur, SOUMET le score puis scelle la preuve (`stopCleanly`).
  ///
  /// Ordre volontaire : on soumet AVANT d'arrêter la capture. Si l'envoi
  /// échoue (réseau), la capture CONTINUE pour permettre un nouvel essai — on
  /// ne scelle jamais une vidéo sur un score non enregistré.
  Future<void> _onScoreSubmitted(OverlayScore score) async {
    final matchId = _matchId;
    final selfId = _playerId;
    if (matchId == null || selfId == null || _scoreInFlight) return;
    _scoreInFlight = true;
    try {
      final match = await _matches.fetchById(matchId);
      if (match == null) return;
      final isPlayer1 = selfId == match.player1Id;
      // Tirs au but valides uniquement en élimination directe (pas de poule).
      final viaPen = score.viaPenalties && match.groupId == null;
      await _matches.submitScore(
        matchId: matchId,
        byProfileId: selfId,
        scoreP1: isPlayer1 ? score.my : score.opp,
        scoreP2: isPlayer1 ? score.opp : score.my,
        decidedByPenalties: viaPen,
        penaltyP1: viaPen ? (isPlayer1 ? score.myPen : score.oppPen) : null,
        penaltyP2: viaPen ? (isPlayer1 ? score.oppPen : score.myPen) : null,
      );
    } catch (e, st) {
      if (!_scoreErrorController.isClosed) {
        _scoreErrorController.add(e);
      }
      if (kDebugMode) {
        debugPrint('[coordinator] submitScore failed: $e $st');
      }
      return;
    } finally {
      _scoreInFlight = false;
    }

    // Score enregistré → sceller la preuve. ARENA n'est PAS ramenée au
    // premier plan (la recréer à froid derrière eFootball la faisait
    // redémarrer) : le joueur la rouvre quand il veut.
    if (_state is CoordinatorRecording || _state is CoordinatorPaused) {
      try {
        await stopCleanly();
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[coordinator] score stopCleanly failed: $e');
        }
      }
    }
  }

  Future<void> _onRoomCodeSubmitted(String code) async {
    final matchId = _matchId;
    if (matchId == null) return;
    try {
      await _matches.sendRoomCode(matchId: matchId, code: code);
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[coordinator] sendRoomCode failed: $e\n$st');
      }
    }
  }

  /// Normal stop — the match ended on its own (score validated, etc.).
  ///
  /// Returns the local path of the recorded file so the caller can
  /// hand it to `RecordingUploader`. Idempotent : un 2ᵉ appel concurrent
  /// attend le résultat du 1ᵉʳ au lieu de relancer un stop() qui
  /// retournerait null (RecordingService en état Stopping).
  Future<String?> stopCleanly() async {
    final pending = _stoppingInFlight;
    if (pending != null) return pending;
    if (_state is! CoordinatorRecording && _state is! CoordinatorPaused) {
      return null;
    }
    final future = _doStopCleanly();
    _stoppingInFlight = future;
    try {
      return await future;
    } finally {
      _stoppingInFlight = null;
    }
  }

  Future<String?> _doStopCleanly() async {
    final result = await _recording.stop();
    // Arrêt = DÉFINITIF pour ce match : plus de reprise. On FERME l'overlay (pas
    // d'état idle « Reprendre ») et on coupe les abonnements — un arrêt en cours
    // de match ne relance plus l'enregistrement.
    try {
      await _overlay.stop();
    } catch (_) {}
    _graceTimer?.cancel();
    _graceTimer = null;
    await _actionsSub?.cancel();
    _actionsSub = null;
    await _maxDurationSub?.cancel();
    _maxDurationSub = null;
    await _roomCodeSub?.cancel();
    _roomCodeSub = null;
    await _nativeRoomCodeSub?.cancel();
    _nativeRoomCodeSub = null;
    await _scoreSub?.cancel();
    _scoreSub = null;
    await _nativeScoreSub?.cancel();
    _nativeScoreSub = null;
    final matchId = _matchId ?? '';
    _emit(
      CoordinatorStopped(
        matchId: matchId,
        localRecordingPath: result?.localPath,
        endedAt: DateTime.now(),
      ),
    );
    _matchId = null;
    _playerId = null;
    _opponentId = null;
    return result?.localPath;
  }

  Future<void> dispose() async {
    _graceTimer?.cancel();
    // Fermeture RÉELLE de l'overlay (sortie de la salle de match) : l'idle le
    // gardait vivant pour permettre un redémarrage ; ici la salle disparaît.
    try {
      await _overlay.stop();
    } catch (_) {}
    await _actionsSub?.cancel();
    await _maxDurationSub?.cancel();
    await _roomCodeSub?.cancel();
    await _nativeRoomCodeSub?.cancel();
    await _scoreSub?.cancel();
    await _nativeScoreSub?.cancel();
    await _scoreErrorController.close();
    await _stateController.close();
    await _focusController.close();
    await _saveStopController.close();
    await _goLiveController.close();
  }

  // ─── Overlay action plumbing ───────────────────────────────────────────

  Future<void> _onOverlayAction(OverlayAction action) async {
    switch (action) {
      case OverlayAction.focusMain:
        await _bringToFront.bringArenaToFront();
        _focusController.add(null);
      case OverlayAction.resume:
        await _onResume();
      case OverlayAction.pause:
        await _onPause();
      case OverlayAction.forfeit:
        // Jamais de forfait en un appui depuis le bouton flottant : on ramène
        // l'app et on ouvre la feuille d'actions, où le forfait se confirme.
        await _bringToFront.bringArenaToFront();
        _focusController.add(null);
      case OverlayAction.saveAndStop:
        // Stop the recorder first (closes the file), then publish the
        // local path so the listener can hand it to GalleryExporter.
        // Using stopCleanly here also flips the coordinator state to
        // Stopped, which collapses the lifecycle banner.
        await _bringToFront.bringArenaToFront();
        try {
          final localPath = await stopCleanly();
          _saveStopController.add(localPath);
        } on PlatformException catch (e, st) {
          await Sentry.captureException(e, stackTrace: st);
          if (kDebugMode) {
            debugPrint('[coordinator] saveAndStop failed: $e\n$st');
          }
          _saveStopController.add(null);
        } catch (e, st) {
          await Sentry.captureException(e, stackTrace: st);
          if (kDebugMode) {
            debugPrint('[coordinator] saveAndStop failed: $e\n$st');
          }
          _saveStopController.add(null);
        }
      case OverlayAction.goLive:
        // Bascule recording → live stream. Sur Android 14+ on ne peut
        // pas tenir 2 MediaProjection simultanées (cf. mémoire
        // mediaprojection_constraints) donc on stoppe d'abord le
        // recording proprement puis on push le matchId au listener
        // qui appellera `joinAsBroadcaster`.
        await _bringToFront.bringArenaToFront();
        final matchIdForLive = _matchId;
        try {
          await stopCleanly();
          // Bascule Live : plus de bouton d'enregistrement → fermeture RÉELLE de
          // l'overlay (l'idle par défaut le garderait affiché pendant le live).
          await _overlay.stop();
        } catch (e, st) {
          await Sentry.captureException(e, stackTrace: st);
          if (kDebugMode) {
            debugPrint('[coordinator] goLive stopCleanly failed: $e\n$st');
          }
        }
        if (matchIdForLive != null && matchIdForLive.isNotEmpty) {
          _goLiveController.add(matchIdForLive);
        }
      case OverlayAction.unknown:
        if (kDebugMode) {
          debugPrint('[coordinator] received OverlayAction.unknown');
        }
    }
  }

  /// Public entry for the in-app actions sheet to pause the recording.
  /// Mirrors the overlay "Pause" tile.
  Future<void> pause() => _onPause();

  /// Public entry for the in-app actions sheet to resume from pause.
  /// Mirrors the overlay "Continuer" tile.
  Future<void> resume() => _onResume();

  /// Public entry for the in-app actions sheet to declare a forfeit.
  /// Mirrors the overlay "Arrêter (forfait)" tile.
  Future<void> declareForfeit() => _declareForfeit('user_chose_forfeit');

  Future<void> _onPause() async {
    final matchId = _matchId;
    final playerId = _playerId;
    if (matchId == null || playerId == null) return;
    _graceTimer?.cancel();
    final until = DateTime.now().add(_pauseGrace);
    _graceTimer = Timer(_pauseGrace, () {
      // Best-effort: ignore failures, the next layer will retry from a
      // dispute screen if needed.
      unawaited(_declareForfeit('pause_grace_expired'));
    });
    // Freeze the overlay chrono — without this the MM:SS keeps ticking
    // during the 2-min pause window, which made the user think their
    // pause was ignored.
    await _overlay.pause();
    _emit(
      CoordinatorPaused(
        matchId: matchId,
        playerId: playerId,
        graceUntil: until,
      ),
    );
  }

  Future<void> _onResume() async {
    final matchId = _matchId;
    final playerId = _playerId;
    if (matchId == null || playerId == null) return;
    _graceTimer?.cancel();
    _graceTimer = null;
    await _overlay.resume();
    _emit(CoordinatorRecording(matchId: matchId, playerId: playerId));
  }

  Future<void> _declareForfeit(String reason) async {
    final matchId = _matchId;
    final playerId = _playerId;
    final opponentId = _opponentId;
    if (matchId == null || playerId == null || opponentId == null) return;

    _graceTimer?.cancel();
    _graceTimer = null;

    // Stop the recorder *before* writing the forfeit so the file is
    // closed by the time the admin pulls it up for review.
    try {
      await _recording.stop();
    } on PlatformException catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[coordinator] recording.stop() failed: $e\n$st');
      }
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[coordinator] recording.stop() failed: $e\n$st');
      }
    }
    try {
      await _overlay.stop();
    } catch (e, st) {
      await Sentry.captureException(e, stackTrace: st);
      if (kDebugMode) {
        debugPrint('[coordinator] overlay.stop() failed: $e\n$st');
      }
    }
    await _roomCodeSub?.cancel();
    _roomCodeSub = null;

    await _matches.markForfeit(
      matchId: matchId,
      forfeitingPlayerId: playerId,
      opponentId: opponentId,
      reason: reason,
    );

    _emit(
      CoordinatorForfeited(
        matchId: matchId,
        reason: reason,
        endedAt: DateTime.now(),
      ),
    );

    _matchId = null;
    _playerId = null;
    _opponentId = null;
  }

  void _emit(CoordinatorState next) {
    _state = next;
    _stateController.add(next);
  }
}

final matchRecordingCoordinatorProvider =
    Provider<MatchRecordingCoordinator>((ref) {
  final coord = MatchRecordingCoordinator(
    recording: ref.watch(recordingServiceProvider),
    overlay: ref.watch(recordingOverlayControllerProvider),
    matchRepository: ref.watch(matchRepositoryProvider),
    bringToFront: ref.watch(bringToFrontProvider),
    nativeScores: ref.read(nativeLifecycleEventsProvider).scoreSubmitted,
    nativeRoomCodes: ref.read(nativeLifecycleEventsProvider).roomCodeSubmitted,
  );
  ref.onDispose(coord.dispose);
  return coord;
});

/// Une capture peut-elle démarrer pour [matchId] ? Non si une capture tourne
/// (un seul MediaProjection à la fois), ni si celle de CE match s'est déjà
/// arrêtée (un arrêt est définitif)… sauf si le match a été REJOUÉ depuis
/// ([replayedAt]) : la manche rejouée doit être filmée. Une capture terminée
/// pour un AUTRE match ne bloque rien : sans ça, le 2ᵉ match d'une même
/// session n'était jamais filmé.
bool recordingStartBlocked(
  CoordinatorState state,
  String matchId, {
  DateTime? replayedAt,
}) {
  bool endedForThisRound(String m, DateTime? endedAt) =>
      m == matchId &&
      (replayedAt == null || endedAt == null || endedAt.isAfter(replayedAt));
  return switch (state) {
    CoordinatorRecording() || CoordinatorPaused() => true,
    CoordinatorStopped(:final matchId, :final endedAt) =>
      endedForThisRound(matchId, endedAt),
    CoordinatorForfeited(:final matchId, :final endedAt) =>
      endedForThisRound(matchId, endedAt),
    CoordinatorIdle() => false,
  };
}
