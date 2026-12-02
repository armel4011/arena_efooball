// Dames : un joueur peut abandonner la partie en cours (après confirmation) ;
// un observateur ne voit pas le bouton.
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/draughts_game_row.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/draughts_repository.dart';
import 'package:arena/features_user/draughts/ui/draughts_match_view.dart';
import 'package:arena/features_user/match_room/match_player_presence.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDraughtsRepository extends Mock implements DraughtsRepository {}

const _match = ArenaMatch(
  id: 'm1',
  competitionId: 'c1',
  player1Id: 'w',
  player2Id: 'b',
  status: MatchStatus.inProgress,
);

DraughtsGameRow _game({String status = 'active'}) => DraughtsGameRow.fromMap({
      'id': 'g1',
      'match_id': 'm1',
      'game_number': 1,
      'white_id': 'w',
      'black_id': 'b',
      'current_turn': 'black',
      'board_fen': 'W:W31,32,33,34,35:B16,17,18,19,20',
      'ply': 0,
      'sterile_plies': 0,
      'status': status,
      'white_clock_ms': 600000,
      'black_clock_ms': 600000,
      'last_move_at': DateTime.now().toUtc().toIso8601String(),
    });

Widget _app(
  DraughtsRepository repo,
  DraughtsGameRow game, {
  bool spectator = false,
}) =>
    ProviderScope(
      overrides: [
        draughtsRepositoryProvider.overrideWithValue(repo),
        draughtsActiveGameProvider('m1').overrideWith((ref) => Stream.value(game)),
        matchPlayersProvider('m1').overrideWith(
          (ref) async => const MatchPlayers(p1: null, p2: null),
        ),
        matchPresentUserIdsProvider((matchId: 'm1', selfId: 'w'))
            .overrideWith((ref) => Stream.value({'w', 'b'})),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 320,
                child: DraughtsMatchView(
                  match: _match,
                  selfId: spectator ? null : 'w',
                  spectator: spectator,
                ),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  final resign = find.byKey(const ValueKey('draughts-resign'));
  final confirm = find.byKey(const ValueKey('draughts-resign-confirm'));

  testWidgets('abandon : rien sans confirmation, puis envoyé au serveur',
      (t) async {
    final repo = _MockDraughtsRepository();
    when(() => repo.resign('m1')).thenAnswer((_) async {});
    await t.pumpWidget(_app(repo, _game()));
    await t.pump();
    await t.pump();

    // Pas au trait : l'abandon reste possible.
    await t.ensureVisible(resign);
    await t.tap(resign);
    await t.pumpAndSettle();
    await t.tap(find.text('Continuer'));
    await t.pumpAndSettle();
    verifyNever(() => repo.resign(any()));

    await t.tap(resign);
    await t.pumpAndSettle();
    await t.tap(confirm);
    await t.pumpAndSettle();
    verify(() => repo.resign('m1')).called(1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('partie déjà close : message clair', (t) async {
    final repo = _MockDraughtsRepository();
    when(() => repo.resign('m1'))
        .thenThrow(const DraughtsActionException('move_conflict'));
    await t.pumpWidget(_app(repo, _game()));
    await t.pump();
    await t.pump();
    await t.ensureVisible(resign);
    await t.tap(resign);
    await t.pumpAndSettle();
    await t.tap(confirm);
    await t.pumpAndSettle();
    expect(find.text('La partie est déjà terminée'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('pas de bouton pour un observateur ni partie finie', (t) async {
    final repo = _MockDraughtsRepository();
    await t.pumpWidget(_app(repo, _game(), spectator: true));
    await t.pump();
    await t.pump();
    expect(resign, findsNothing);
    // Nouveau ProviderScope : sinon l'ancien flux de partie resterait en place.
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(_app(repo, _game(status: 'white_won')));
    await t.pump();
    await t.pump();
    expect(resign, findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
