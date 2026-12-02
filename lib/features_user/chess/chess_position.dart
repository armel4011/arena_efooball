// =============================================================================
// ARENA — Échecs : position côté client (aide au jeu, l'autorité est serveur).
// =============================================================================
// Enveloppe fine du paquet `chess` (port de chess.js, comme le moteur de
// l'Edge Function `chess-game`) : le plateau s'en sert pour afficher les
// pièces et proposer les coups légaux. Le serveur rejoue chaque coup.
// =============================================================================

import 'package:chess/chess.dart' as ch;
import 'package:meta/meta.dart';

enum ChessSide { white, black }

enum ChessPieceKind { pawn, knight, bishop, rook, queen, king }

@immutable
class ChessPiece {
  const ChessPiece(this.kind, this.side);
  final ChessPieceKind kind;
  final ChessSide side;

  @override
  bool operator ==(Object other) =>
      other is ChessPiece && other.kind == kind && other.side == side;

  @override
  int get hashCode => Object.hash(kind, side);
}

/// Coup proposé au serveur. `promotion` : 'q' | 'r' | 'b' | 'n'.
@immutable
class ChessMoveIntent {
  const ChessMoveIntent(this.from, this.to, {this.promotion});
  final String from;
  final String to;
  final String? promotion;

  String get uci => '$from$to${promotion ?? ''}';

  @override
  bool operator ==(Object other) =>
      other is ChessMoveIntent &&
      other.from == from &&
      other.to == to &&
      other.promotion == promotion;

  @override
  int get hashCode => Object.hash(from, to, promotion);
}

const String kChessInitialFen =
    'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

/// Colonnes a→h, rangées 1→8.
const List<String> kChessFiles = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];

String chessSquare(int file, int rank) => '${kChessFiles[file]}${rank + 1}';

class ChessPosition {
  ChessPosition._(this._game);

  /// Position depuis une FEN. Une FEN invalide retombe sur la position
  /// initiale (le serveur fait foi ; l'écran ne doit jamais planter).
  factory ChessPosition.fromFen(String fen) {
    final game = ch.Chess();
    if (!game.load(fen)) game.reset();
    return ChessPosition._(game);
  }

  final ch.Chess _game;

  String get fen => _game.fen;

  ChessSide get turn =>
      _game.turn == ch.Color.WHITE ? ChessSide.white : ChessSide.black;

  bool get inCheck => _game.in_check;
  bool get isCheckmate => _game.in_checkmate;

  ChessPiece? pieceAt(String square) {
    final p = _game.get(square);
    if (p == null) return null;
    return ChessPiece(
      _kindOf(p.type),
      p.color == ch.Color.WHITE ? ChessSide.white : ChessSide.black,
    );
  }

  /// Case du roi du camp au trait (surbrillance de l'échec).
  String? kingSquareOf(ChessSide side) {
    for (var r = 0; r < 8; r++) {
      for (var f = 0; f < 8; f++) {
        final sq = chessSquare(f, r);
        final p = pieceAt(sq);
        if (p != null && p.kind == ChessPieceKind.king && p.side == side) {
          return sq;
        }
      }
    }
    return null;
  }

  /// Coups légaux depuis `square` (une entrée par promotion possible).
  List<ChessMoveIntent> legalMovesFrom(String square) {
    final moves = _game.moves({'asObjects': true, 'square': square});
    return [
      for (final m in moves.cast<ch.Move>())
        ChessMoveIntent(
          m.fromAlgebraic,
          m.toAlgebraic,
          promotion: m.promotion?.name,
        ),
    ];
  }

  /// Le coup from→to est-il une promotion (choix de pièce requis) ?
  bool isPromotion(String from, String to) => legalMovesFrom(from)
      .any((m) => m.to == to && m.promotion != null);

  /// Position après le coup (affichage optimiste), ou null s'il est illégal.
  ChessPosition? play(ChessMoveIntent move) {
    final copy = _game.copy();
    final ok = copy.move(<String, String>{
      'from': move.from,
      'to': move.to,
      if (move.promotion != null) 'promotion': move.promotion!,
    });
    return ok ? ChessPosition._(copy) : null;
  }

  static ChessPieceKind _kindOf(ch.PieceType t) => switch (t.name) {
        'p' => ChessPieceKind.pawn,
        'n' => ChessPieceKind.knight,
        'b' => ChessPieceKind.bishop,
        'r' => ChessPieceKind.rook,
        'q' => ChessPieceKind.queen,
        _ => ChessPieceKind.king,
      };
}
