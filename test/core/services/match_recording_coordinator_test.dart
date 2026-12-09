import 'dart:async';

import 'package:arena/core/services/bring_to_front.dart';
import 'package:arena/core/services/match_recording_coordinator.dart';
import 'package:arena/core/services/recording_overlay_controller.dart';
import 'package:arena/core/services/recording_service.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/models/match_stream.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_user/recording/overlay/recording_overlay_messages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRecording extends Mock implements RecordingService {}

class _MockOverlay extends Mock implements RecordingOverlayController {}

class _MockMatches extends Mock implements MatchRepository {}

class _MockBringer extends Mock implements BringToFront {}

const _stubSession = MatchStream(
  id: 'stream-1',
  matchId: 'match-1',
  playerId: 'player-1',
);

void main() {
  late _MockRecording recording;
  late _MockOverlay overlay;
  late _MockMatches matches;
  late _MockBringer bringer;
  late StreamController<OverlayAction> actions;
  late StreamController<String> roomCodes;
  late StreamController<OverlayScore> scores;
  late StreamController<OverlayScore> nativeScores;
  late StreamController<void> maxReached;
  late MatchRecordingCoordinator coordinator;

  setUp(() {
    recording = _MockRecording();
    overlay = _MockOverlay();
    matches = _MockMatches();
    bringer = _MockBringer();
    actions = StreamController<OverlayAction>.broadcast();
    roomCodes = StreamController<String>.broadcast();
    scores = StreamController<OverlayScore>.broadcast();
    nativeScores = StreamController<OverlayScore>.broadcast();
    maxReached = StreamController<void>.broadcast();
    when(() => recording.maxDurationReached)
        .thenAnswer((_) => maxReached.stream);

    when(() => overlay.actions).thenAnswer((_) => actions.stream);
    when(() => overlay.roomCodeSubmissions).thenAnswer((_) => roomCodes.stream);
    when(() => overlay.scoreSubmissions).thenAnswer((_) => scores.stream);
    when(
      () => recording.start(
        matchId: any(named: 'matchId'),
        playerId: any(named: 'playerId'),
        isHome: any(named: 'isHome'),
        roomCode: any(named: 'roomCode'),
      ),
    ).thenAnswer((_) async => _stubSession);
    when(() => recording.stop()).thenAnswer(
      (_) async => const RecordingResult(
        session: _stubSession,
        localPath: '/tmp/r.mp4',
        duration: Duration(seconds: 30),
      ),
    );
    when(() => overlay.start(matchId: any(named: 'matchId')))
        .thenAnswer((_) async {});
    when(
      () => overlay.startOrMorphToRecording(
        matchId: any(named: 'matchId'),
        simpleMode: any(named: 'simpleMode'),
      ),
    ).thenAnswer((_) async {});
    // `_doStopCleanly` FERME l'overlay (arrêt = définitif, plus de reprise).
    when(() => overlay.stop()).thenAnswer((_) async {});
    // L'overlay a aussi pause()/resume() pour figer le chrono pendant
    // une pause — les stubber empêche les appels de tomber dans le
    // mock null-default (qui throw silently et bloque la transition).
    when(() => overlay.pause()).thenAnswer((_) async {});
    when(() => overlay.resume()).thenAnswer((_) async {});
    when(
      () => matches.markForfeit(
        matchId: any(named: 'matchId'),
        forfeitingPlayerId: any(named: 'forfeitingPlayerId'),
        opponentId: any(named: 'opponentId'),
        reason: any(named: 'reason'),
      ),
    ).thenAnswer((_) async {});
    when(() => bringer.bringArenaToFront()).thenAnswer((_) async => true);
    when(
      () => matches.sendRoomCode(
        matchId: any(named: 'matchId'),
        code: any(named: 'code'),
      ),
    ).thenAnswer((_) async {});

    coordinator = MatchRecordingCoordinator(
      recording: recording,
      overlay: overlay,
      matchRepository: matches,
      bringToFront: bringer,
      pauseGrace: const Duration(milliseconds: 100),
      nativeScores: nativeScores.stream,
    );
  });

  tearDown(() async {
    await actions.close();
    await roomCodes.close();
    await scores.close();
    await nativeScores.close();
    await maxReached.close();
    await coordinator.dispose();
  });

  test('startForMatch boots both recording + overlay and goes Recording',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    verify(() => recording.start(
          matchId: 'match-1',
          playerId: 'player-1',
          isHome: any(named: 'isHome'),
          roomCode: any(named: 'roomCode'),
        ))
        .called(1);
    verify(() => overlay.startOrMorphToRecording(matchId: 'match-1')).called(1);
    expect(coordinator.state, isA<CoordinatorRecording>());
  });

  test('overlay bring-up qui throw NE bloque PAS le démarrage (best-effort)',
      () async {
    // À la reprise, l'engine de l'overlay peut être mort → resizeOverlay lève
    // MissingPluginException. Le bouton flottant est du CONFORT : l'échec ne
    // doit pas faire échouer le redémarrage de l'enregistrement.
    when(
      () => overlay.startOrMorphToRecording(
        matchId: any(named: 'matchId'),
        simpleMode: any(named: 'simpleMode'),
      ),
    ).thenThrow(
      MissingPluginException(
        'No implementation found for method resizeOverlay '
        'on channel x-slayer/overlay',
      ),
    );

    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    // Recording a bien démarré ET l'état est passé à Recording malgré l'overlay.
    verify(() => recording.start(
          matchId: 'match-1',
          playerId: 'player-1',
          isHome: any(named: 'isHome'),
          roomCode: any(named: 'roomCode'),
        ))
        .called(1);
    expect(coordinator.state, isA<CoordinatorRecording>());
  });

  test('un code room saisi dans le bouton → sendRoomCode(matchId, code)',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    roomCodes.add('ABC123');
    await Future<void>.delayed(const Duration(milliseconds: 10));

    verify(() => matches.sendRoomCode(matchId: 'match-1', code: 'ABC123'))
        .called(1);
  });

  group('score saisi pendant la capture', () {
    void stubMatch() {
      when(() => matches.fetchById('match-1')).thenAnswer(
        (_) async => const ArenaMatch(
          id: 'match-1',
          competitionId: 'c1',
          player1Id: 'player-2',
          player2Id: 'player-1',
          status: MatchStatus.inProgress,
        ),
      );
    }

    void stubSubmit() {
      when(
        () => matches.submitScore(
          matchId: any(named: 'matchId'),
          byProfileId: any(named: 'byProfileId'),
          scoreP1: any(named: 'scoreP1'),
          scoreP2: any(named: 'scoreP2'),
          decidedByPenalties: any(named: 'decidedByPenalties'),
          penaltyP1: any(named: 'penaltyP1'),
          penaltyP2: any(named: 'penaltyP2'),
        ),
      ).thenAnswer((_) async {});
    }

    test('bouton flottant : score mappé selon la place, puis preuve scellée',
        () async {
      stubMatch();
      stubSubmit();
      await coordinator.startForMatch(
        matchId: 'match-1',
        playerId: 'player-1',
        opponentId: 'player-2',
      );

      scores.add(const OverlayScore(my: 3, opp: 1));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // player-1 est joueur 2 du match : mon score → scoreP2.
      verify(
        () => matches.submitScore(
          matchId: 'match-1',
          byProfileId: 'player-1',
          scoreP1: 1,
          scoreP2: 3,
          decidedByPenalties: false,
        ),
      ).called(1);
      verify(() => recording.stop()).called(1);
      expect(coordinator.state, isA<CoordinatorStopped>());
    });

    test('notification : même traitement, sans la page du match', () async {
      stubMatch();
      stubSubmit();
      await coordinator.startForMatch(
        matchId: 'match-1',
        playerId: 'player-1',
        opponentId: 'player-2',
      );

      nativeScores.add(const OverlayScore(my: 2, opp: 2));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      verify(
        () => matches.submitScore(
          matchId: 'match-1',
          byProfileId: 'player-1',
          scoreP1: 2,
          scoreP2: 2,
          decidedByPenalties: false,
        ),
      ).called(1);
      expect(coordinator.state, isA<CoordinatorStopped>());
    });

    test("échec d'envoi : la capture continue et l'erreur est publiée",
        () async {
      stubMatch();
      when(
        () => matches.submitScore(
          matchId: any(named: 'matchId'),
          byProfileId: any(named: 'byProfileId'),
          scoreP1: any(named: 'scoreP1'),
          scoreP2: any(named: 'scoreP2'),
          decidedByPenalties: any(named: 'decidedByPenalties'),
          penaltyP1: any(named: 'penaltyP1'),
          penaltyP2: any(named: 'penaltyP2'),
        ),
      ).thenThrow(Exception('offline'));
      await coordinator.startForMatch(
        matchId: 'match-1',
        playerId: 'player-1',
        opponentId: 'player-2',
      );
      final errors = <Object>[];
      final sub = coordinator.scoreSubmitErrors.listen(errors.add);

      scores.add(const OverlayScore(my: 1, opp: 0));
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(errors, hasLength(1));
      verifyNever(() => recording.stop());
      expect(coordinator.state, isA<CoordinatorRecording>());
      await sub.cancel();
    });
  });

  test('focusMain action invokes BringToFront', () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    actions.add(OverlayAction.focusMain);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    verify(() => bringer.bringArenaToFront()).called(1);
    // No state transition for focus.
    expect(coordinator.state, isA<CoordinatorRecording>());
  });

  test('pause flips state to Paused with graceUntil ≈ now + grace', () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    actions.add(OverlayAction.pause);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(coordinator.state, isA<CoordinatorPaused>());
    final paused = coordinator.state as CoordinatorPaused;
    expect(paused.graceUntil.isAfter(DateTime.now()), isTrue);
  });

  test('resume cancels pause grace and returns to Recording', () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    actions.add(OverlayAction.pause);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(coordinator.state, isA<CoordinatorPaused>());

    actions.add(OverlayAction.resume);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(coordinator.state, isA<CoordinatorRecording>());

    // Wait long enough that the original grace timer would have fired
    // — markForfeit must NOT have been called.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    verifyNever(
      () => matches.markForfeit(
        matchId: any(named: 'matchId'),
        forfeitingPlayerId: any(named: 'forfeitingPlayerId'),
        opponentId: any(named: 'opponentId'),
        reason: any(named: 'reason'),
      ),
    );
  });

  test('pause grace expiry declares forfeit with pause_grace_expired',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    actions.add(OverlayAction.pause);
    await Future<void>.delayed(const Duration(milliseconds: 200));

    verify(
      () => matches.markForfeit(
        matchId: 'match-1',
        forfeitingPlayerId: 'player-1',
        opponentId: 'player-2',
        reason: 'pause_grace_expired',
      ),
    ).called(1);
    expect(coordinator.state, isA<CoordinatorForfeited>());
    final f = coordinator.state as CoordinatorForfeited;
    expect(f.reason, 'pause_grace_expired');
  });

  test('forfait depuis le bouton flottant : ramène l’app, ne déclare rien',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );
    final focus = coordinator.focusRequests.first;

    actions.add(OverlayAction.forfeit);
    await focus.timeout(const Duration(seconds: 1));

    verifyNever(
      () => matches.markForfeit(
        matchId: any(named: 'matchId'),
        forfeitingPlayerId: any(named: 'forfeitingPlayerId'),
        opponentId: any(named: 'opponentId'),
        reason: any(named: 'reason'),
      ),
    );
    expect(coordinator.state, isA<CoordinatorRecording>());
  });

  test('declareForfeit (confirmé dans l’app) stoppe et marque le forfait',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    await coordinator.declareForfeit();

    verify(() => recording.stop()).called(1);
    verify(() => overlay.stop()).called(1);
    verify(
      () => matches.markForfeit(
        matchId: 'match-1',
        forfeitingPlayerId: 'player-1',
        opponentId: 'player-2',
        reason: 'user_chose_forfeit',
      ),
    ).called(1);
    expect(coordinator.state, isA<CoordinatorForfeited>());
  });

  test('plafond de 25 min : arrêt propre, chemin du fichier conservé',
      () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );
    final stopped = coordinator.stateStream
        .firstWhere((s) => s is CoordinatorStopped)
        .timeout(const Duration(seconds: 1));

    maxReached.add(null);

    final s = await stopped as CoordinatorStopped;
    expect(s.localRecordingPath, '/tmp/r.mp4');
    expect(s.matchId, 'match-1');
    verify(() => recording.stop()).called(1);
  });

  test('un match terminé ne bloque pas la capture du match suivant', () {
    const other = 'match-2';
    expect(recordingStartBlocked(const CoordinatorIdle(), other), isFalse);
    expect(
      recordingStartBlocked(
        const CoordinatorStopped(matchId: 'match-1', localRecordingPath: 'x'),
        other,
      ),
      isFalse,
    );
    expect(
      recordingStartBlocked(
        const CoordinatorForfeited(matchId: 'match-1', reason: 'r'),
        other,
      ),
      isFalse,
    );
    // Même match : un arrêt est définitif.
    expect(
      recordingStartBlocked(
        const CoordinatorStopped(matchId: other),
        other,
      ),
      isTrue,
    );
    // Une capture en cours bloque tout (un seul MediaProjection).
    expect(
      recordingStartBlocked(
        const CoordinatorRecording(matchId: 'match-1', playerId: 'p'),
        other,
      ),
      isTrue,
    );
  });

  test('rejeu : la manche rejouée peut être filmée, pas l’ancienne reprise',
      () {
    final stoppedAt = DateTime(2026, 12, 3, 10);
    final stopped = CoordinatorStopped(matchId: 'm', endedAt: stoppedAt);
    // Pas de rejeu : arrêt définitif.
    expect(recordingStartBlocked(stopped, 'm'), isTrue);
    // Rejeu décidé APRÈS l'arrêt : nouvelle manche, capture permise.
    expect(
      recordingStartBlocked(
        stopped,
        'm',
        replayedAt: stoppedAt.add(const Duration(minutes: 5)),
      ),
      isFalse,
    );
    // Arrêt survenu APRÈS le rejeu (manche rejouée déjà filmée) : bloqué.
    expect(
      recordingStartBlocked(
        stopped,
        'm',
        replayedAt: stoppedAt.subtract(const Duration(minutes: 5)),
      ),
      isTrue,
    );
  });

  test('2e match : startForMatch repart après un match arrêté', () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );
    await coordinator.stopCleanly();
    await coordinator.startForMatch(
      matchId: 'match-2',
      playerId: 'player-1',
      opponentId: 'player-3',
    );
    expect(coordinator.state, isA<CoordinatorRecording>());
    expect((coordinator.state as CoordinatorRecording).matchId, 'match-2');
  });

  test('stopCleanly returns local path and emits Stopped', () async {
    await coordinator.startForMatch(
      matchId: 'match-1',
      playerId: 'player-1',
      opponentId: 'player-2',
    );

    final path = await coordinator.stopCleanly();

    expect(path, '/tmp/r.mp4');
    verify(() => recording.stop()).called(1);
    // Arrêt = définitif (plus de reprise) → le stop propre FERME l'overlay.
    verify(() => overlay.stop()).called(1);
    verifyNever(
      () => matches.markForfeit(
        matchId: any(named: 'matchId'),
        forfeitingPlayerId: any(named: 'forfeitingPlayerId'),
        opponentId: any(named: 'opponentId'),
        reason: any(named: 'reason'),
      ),
    );
    expect(coordinator.state, isA<CoordinatorStopped>());
  });
}
