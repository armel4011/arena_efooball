import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:arena/features_user/competitions/game_store_links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GameType.chess (catalogue)', () {
    test('valeur base + jeu in-app sans lien store', () {
      expect(GameType.fromValue('chess'), GameType.chess);
      expect(GameType.chess.value, 'chess');
      expect(GameType.chess.isInApp, isTrue);
      expect(GameType.chess.isExternal, isFalse);
      expect(gameStoreUrl(GameType.chess), isNull);
    });
  });

  group('ChessPosition', () {
    test('position initiale : pièces, trait, pas d\'échec', () {
      final p = ChessPosition.fromFen(kChessInitialFen);
      expect(p.turn, ChessSide.white);
      expect(p.inCheck, isFalse);
      expect(
        p.pieceAt('e1'),
        const ChessPiece(ChessPieceKind.king, ChessSide.white),
      );
      expect(
        p.pieceAt('d8'),
        const ChessPiece(ChessPieceKind.queen, ChessSide.black),
      );
      expect(p.pieceAt('e4'), isNull);
      expect(p.kingSquareOf(ChessSide.black), 'e8');
    });

    test('FEN invalide → position initiale (pas de crash)', () {
      expect(ChessPosition.fromFen('n importe quoi').fen, kChessInitialFen);
    });

    test('coups légaux du pion e2 et du cavalier g1', () {
      final p = ChessPosition.fromFen(kChessInitialFen);
      expect(
        p.legalMovesFrom('e2').map((m) => m.to).toSet(),
        {'e3', 'e4'},
      );
      expect(
        p.legalMovesFrom('g1').map((m) => m.to).toSet(),
        {'f3', 'h3'},
      );
      expect(p.legalMovesFrom('e7'), isEmpty); // pas son tour
    });

    test('play : applique un coup légal, refuse un coup illégal', () {
      final p = ChessPosition.fromFen(kChessInitialFen);
      final next = p.play(const ChessMoveIntent('e2', 'e4'));
      expect(next, isNotNull);
      expect(next!.turn, ChessSide.black);
      expect(next.pieceAt('e4')?.kind, ChessPieceKind.pawn);
      expect(p.play(const ChessMoveIntent('e2', 'e5')), isNull);
    });

    test('promotion : détectée, 4 choix, appliquée', () {
      final p = ChessPosition.fromFen('8/P6k/8/8/8/8/8/K7 w - - 0 1');
      expect(p.isPromotion('a7', 'a8'), isTrue);
      expect(
        p.legalMovesFrom('a7').map((m) => m.promotion).toSet(),
        {'q', 'r', 'b', 'n'},
      );
      final next = p.play(const ChessMoveIntent('a7', 'a8', promotion: 'n'));
      expect(next!.pieceAt('a8')?.kind, ChessPieceKind.knight);
    });

    test('mat du berger : échec et mat détecté', () {
      var p = ChessPosition.fromFen(kChessInitialFen);
      for (final uci in ['e2e4', 'e7e5', 'f1c4', 'b8c6', 'd1h5', 'g8f6', 'h5f7']) {
        p = p.play(ChessMoveIntent(uci.substring(0, 2), uci.substring(2)))!;
      }
      expect(p.inCheck, isTrue);
      expect(p.isCheckmate, isTrue);
    });

    test('ChessMoveIntent : uci et égalité', () {
      const a = ChessMoveIntent('a7', 'a8', promotion: 'q');
      expect(a.uci, 'a7a8q');
      expect(a, const ChessMoveIntent('a7', 'a8', promotion: 'q'));
      expect(a.hashCode, const ChessMoveIntent('a7', 'a8', promotion: 'q').hashCode);
    });
  });
}
