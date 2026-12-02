import 'package:arena/data/models/chess_game_row.dart';
import 'package:arena/data/repositories/chess_repository.dart';
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:functions_client/functions_client.dart';
import 'package:mocktail/mocktail.dart';

import '_supabase_mocks.dart';

class MockFunctionsClient extends Mock implements FunctionsClient {}

/// Repo échecs : lecture Realtime de la partie affichée, écriture UNIQUEMENT
/// via l'Edge Function `chess-game` (autorité serveur).
void main() {
  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
  });

  Map<String, dynamic> row({
    String id = 'g1',
    int gameNumber = 1,
    String status = 'active',
    Map<String, dynamic>? lastMove,
  }) =>
      {
        'id': id,
        'match_id': 'm1',
        'game_number': gameNumber,
        'white_id': 'w',
        'black_id': 'b',
        'current_turn': 'black',
        'fen': kChessInitialFen,
        'ply': 1,
        'status': status,
        'end_reason': status == 'active' ? null : 'checkmate',
        'white_clock_ms': 590000,
        'black_clock_ms': 600000,
        'last_move_at': '2026-12-02T10:00:00.000Z',
        'last_move': lastMove,
      };

  group('pickDisplayedChessGame', () {
    test('aucune partie → null', () {
      expect(pickDisplayedChessGame(const []), isNull);
    });

    test('mort subite : la partie active la plus récente', () {
      final g = pickDisplayedChessGame([
        row(id: 'g1', status: 'draw'),
        row(id: 'g2', gameNumber: 2),
      ]);
      expect(g!.id, 'g2');
      expect(g.gameNumber, 2);
    });

    test('match fini : la dernière partie ; parties rejouées (n° ≤ 0) ignorées',
        () {
      final g = pickDisplayedChessGame([
        row(id: 'old', gameNumber: -1, status: 'aborted'),
        row(id: 'g1', status: 'white_won'),
      ]);
      expect(g!.id, 'g1');
      expect(g.isActive, isFalse);
      expect(g.endReason, 'checkmate');
      expect(pickDisplayedChessGame([row(gameNumber: -1)]), isNull);
    });
  });

  group('ChessGameRow', () {
    test('mappe le dernier coup, le trait et les camps', () {
      final g = ChessGameRow.fromMap(
        row(lastMove: {'from': 'e2', 'to': 'e4', 'san': 'e4'}),
      );
      expect(g.turn, ChessSide.black);
      expect(g.lastMoveFrom, 'e2');
      expect(g.lastMoveTo, 'e4');
      expect(g.lastMoveSan, 'e4');
      expect(g.colorOf('w'), ChessSide.white);
      expect(g.colorOf('b'), ChessSide.black);
      expect(g.colorOf('x'), isNull);
      expect(g.toPosition().turn, ChessSide.white); // FEN initiale
    });
  });

  test('watchActiveGame : filtre le match et mappe la ligne', () async {
    final client = MockSupabaseClient();
    final probe = stubStream(client, 'chess_games', Stream.value([row()]));
    final g = await ChessRepository(client).watchActiveGame('m1').first;
    expect(g!.id, 'g1');
    expect(probe.primaryKey, ['id']);
    expect(probe.eqColumn, 'match_id');
    expect(probe.eqValue, 'm1');
  });

  group('actions (Edge Function)', () {
    late MockSupabaseClient client;
    late MockFunctionsClient functions;
    late ChessRepository repo;

    setUp(() {
      client = MockSupabaseClient();
      functions = MockFunctionsClient();
      when(() => client.functions).thenReturn(functions);
      repo = ChessRepository(client);
    });

    void stubInvoke(Object? data, {int status = 200}) {
      when(
        () => functions.invoke('chess-game', body: any(named: 'body')),
      ).thenAnswer((_) async => FunctionResponse(data: data, status: status));
    }

    Map<String, dynamic> capturedBody() {
      final captured = verify(
        () => functions.invoke('chess-game', body: captureAny(named: 'body')),
      ).captured;
      return (captured.last as Map).cast<String, dynamic>();
    }

    test('start / timeout / resign → action + matchId', () async {
      stubInvoke(<String, dynamic>{'ok': true});
      await repo.start('m1');
      expect(capturedBody(), {'action': 'start', 'matchId': 'm1'});
      await repo.claimTimeout('m1');
      expect(capturedBody()['action'], 'timeout');
      await repo.resign('m1');
      expect(capturedBody()['action'], 'resign');
    });

    test('move : from/to, promotion seulement si choisie', () async {
      stubInvoke(<String, dynamic>{'status': 'ongoing'});
      await repo.move('m1', const ChessMoveIntent('e2', 'e4'));
      expect(capturedBody()['move'], {'from': 'e2', 'to': 'e4'});
      await repo.move('m1', const ChessMoveIntent('a7', 'a8', promotion: 'q'));
      expect(
        capturedBody()['move'],
        {'from': 'a7', 'to': 'a8', 'promotion': 'q'},
      );
    });

    test('erreur serveur → ChessActionException(code)', () async {
      stubInvoke(<String, dynamic>{'error': 'illegal_move'}, status: 422);
      await expectLater(
        repo.move('m1', const ChessMoveIntent('e2', 'e5')),
        throwsA(
          isA<ChessActionException>()
              .having((e) => e.code, 'code', 'illegal_move'),
        ),
      );
    });

    test('FunctionException → code du corps de réponse', () async {
      when(
        () => functions.invoke('chess-game', body: any(named: 'body')),
      ).thenThrow(
        const FunctionException(
          status: 409,
          details: {'error': 'not_your_turn'},
        ),
      );
      await expectLater(
        repo.claimTimeout('m1'),
        throwsA(
          isA<ChessActionException>()
              .having((e) => e.code, 'code', 'not_your_turn')
              .having((e) => e.toString(), 'toString', contains('not_your')),
        ),
      );
    });
  });
}
