import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/chess_game_row.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/chess_repository.dart';
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:arena/features_user/chess/ui/chess_board_view.dart';
import 'package:arena/features_user/chess/ui/chess_match_view.dart';
import 'package:arena/features_user/match_room/match_player_presence.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockChessRepository extends Mock implements ChessRepository {}

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(child: SizedBox(width: 300, child: child)),
          ),
        ),
      ),
    );

void main() {
  setUpAll(() {
    registerFallbackValue(const ChessMoveIntent('a1', 'a2'));
  });

  group('ChessBoardView', () {
    Widget board(
      ChessPosition p,
      List<ChessMoveIntent> played, {
      bool interactive = true,
      bool flip = false,
    }) =>
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              height: 400,
              child: ChessBoardView(
                position: p,
                interactive: interactive,
                flip: flip,
                lastMoveFrom: 'e7',
                lastMoveTo: 'e5',
                onMove: played.add,
              ),
            ),
          ),
        );

    testWidgets('sélection puis case cible → coup envoyé', (tester) async {
      final played = <ChessMoveIntent>[];
      await tester.pumpWidget(
        board(ChessPosition.fromFen(kChessInitialFen), played),
      );
      expect(find.byKey(const ValueKey('sq-a1')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('sq-e2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-e4')));
      await tester.pump();
      expect(played, [const ChessMoveIntent('e2', 'e4')]);
    });

    testWidgets('pièce adverse / case vide : rien n\'est joué', (tester) async {
      final played = <ChessMoveIntent>[];
      await tester.pumpWidget(
        board(ChessPosition.fromFen(kChessInitialFen), played, flip: true),
      );
      await tester.tap(find.byKey(const ValueKey('sq-e7')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-e5')));
      await tester.pump();
      // Sélection puis désélection d'une pièce à soi.
      await tester.tap(find.byKey(const ValueKey('sq-g1')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-g1')));
      await tester.pump();
      expect(played, isEmpty);
    });

    testWidgets('non interactif : aucun coup', (tester) async {
      final played = <ChessMoveIntent>[];
      await tester.pumpWidget(
        board(
          ChessPosition.fromFen(kChessInitialFen),
          played,
          interactive: false,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('sq-e2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-e4')));
      await tester.pump();
      expect(played, isEmpty);
    });

    testWidgets('promotion : choix de la pièce', (tester) async {
      final played = <ChessMoveIntent>[];
      await tester.pumpWidget(
        board(ChessPosition.fromFen('8/P6k/8/8/8/8/8/K7 w - - 0 1'), played),
      );
      await tester.tap(find.byKey(const ValueKey('sq-a7')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-a8')));
      await tester.pumpAndSettle();
      expect(find.text('Promotion'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('promote-n')));
      await tester.pumpAndSettle();
      expect(played, [const ChessMoveIntent('a7', 'a8', promotion: 'n')]);
    });

    testWidgets('échec : le roi en échec est signalé sans erreur',
        (tester) async {
      await tester.pumpWidget(
        board(
          ChessPosition.fromFen('4k3/8/8/8/8/8/8/4R1K1 b - - 0 1'),
          [],
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('libellés', () {
    test('fins de partie et erreurs', () {
      expect(chessEndLabel('checkmate'), 'Échec et mat');
      expect(chessEndLabel('threefold'), contains('nulle'));
      expect(chessEndLabel(null), isNull);
      expect(chessErrorMessage('illegal_move'), 'Coup illégal');
      expect(chessErrorMessage('???'), 'Coup refusé');
    });
  });

  group('ChessMatchView', () {
    const match = ArenaMatch(
      id: 'm1',
      competitionId: 'c1',
      player1Id: 'w',
      player2Id: 'b',
      status: MatchStatus.inProgress,
    );

    ChessGameRow game({
      String turn = 'white',
      String status = 'active',
      String? endReason,
      int gameNumber = 1,
    }) =>
        ChessGameRow.fromMap({
          'id': 'g1',
          'match_id': 'm1',
          'game_number': gameNumber,
          'white_id': 'w',
          'black_id': 'b',
          'current_turn': turn,
          'fen': kChessInitialFen,
          'ply': 0,
          'status': status,
          'end_reason': endReason,
          'white_clock_ms': 600000,
          'black_clock_ms': 600000,
          'last_move_at': DateTime.now().toUtc().toIso8601String(),
        });

    List<Override> overrides(
      ChessRepository repo,
      Stream<ChessGameRow?> games,
    ) =>
        [
          chessRepositoryProvider.overrideWithValue(repo),
          chessActiveGameProvider('m1').overrideWith((ref) => games),
          matchPlayersProvider('m1').overrideWith(
            (ref) async => const MatchPlayers(p1: null, p2: null),
          ),
          matchPresentUserIdsProvider((matchId: 'm1', selfId: 'w'))
              .overrideWith((ref) => Stream.value({'w', 'b'})),
        ];

    testWidgets('partie démarrée quand les deux joueurs sont là',
        (tester) async {
      final repo = _MockChessRepository();
      when(() => repo.start('m1')).thenAnswer((_) async {});
      await tester.pumpWidget(
        _app(
          const ChessMatchView(match: match, selfId: 'w'),
          overrides: overrides(repo, Stream.value(null)),
        ),
      );
      await tester.pump();
      await tester.pump();
      verify(() => repo.start('m1')).called(1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('mon tour : coup envoyé, puis abandon confirmé',
        (tester) async {
      final repo = _MockChessRepository();
      when(() => repo.move('m1', any())).thenAnswer((_) async => {});
      when(() => repo.resign('m1')).thenAnswer((_) async {});
      await tester.pumpWidget(
        _app(
          const ChessMatchView(match: match, selfId: 'w'),
          overrides: overrides(repo, Stream.value(game())),
        ),
      );
      await tester.pump();
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('sq-d2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-d4')));
      await tester.pump();
      verify(() => repo.move('m1', const ChessMoveIntent('d2', 'd4')))
          .called(1);

      await tester.ensureVisible(find.byKey(const ValueKey('chess-resign')));
      await tester.tap(find.byKey(const ValueKey('chess-resign')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chess-resign-confirm')));
      await tester.pumpAndSettle();
      verify(() => repo.resign('m1')).called(1);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('coup refusé → message', (tester) async {
      final repo = _MockChessRepository();
      when(() => repo.move('m1', any()))
          .thenThrow(const ChessActionException('not_your_turn'));
      await tester.pumpWidget(
        _app(
          const ChessMatchView(match: match, selfId: 'w'),
          overrides: overrides(repo, Stream.value(game())),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-e2')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sq-e4')));
      await tester.pump();
      expect(find.text("Ce n'est pas votre tour"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('partie terminée : motif affiché, pas d\'abandon',
        (tester) async {
      final repo = _MockChessRepository();
      await tester.pumpWidget(
        _app(
          const ChessMatchView(match: match, selfId: 'w'),
          overrides: overrides(
            repo,
            Stream.value(
              game(status: 'white_won', endReason: 'checkmate', gameNumber: 2),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Échec et mat'), findsOneWidget);
      expect(find.textContaining('Partie 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('chess-resign')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('spectateur : lecture seule', (tester) async {
      final repo = _MockChessRepository();
      await tester.pumpWidget(
        _app(
          const ChessMatchView(match: match, selfId: 'x', spectator: true),
          overrides: overrides(repo, Stream.value(game(turn: 'black'))),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Vous regardez la partie'), findsOneWidget);
      verifyNever(() => repo.start(any()));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('salle d\'attente : bouton actif avec les deux joueurs',
        (tester) async {
      final repo = _MockChessRepository();
      await tester.pumpWidget(
        _app(
          const ChessLobbyView(match: match, selfId: 'w'),
          overrides: overrides(repo, Stream.value(null)),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text("Partie d'échecs"), findsWidgets);
      expect(find.text('Démarrer la partie'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
