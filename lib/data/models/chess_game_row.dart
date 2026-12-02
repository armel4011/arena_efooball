// =============================================================================
// ARENA — Modèle d'une ligne `chess_games` (état serveur d'une partie).
// =============================================================================

import 'package:arena/features_user/chess/chess_position.dart';

class ChessGameRow {
  const ChessGameRow({
    required this.id,
    required this.matchId,
    required this.gameNumber,
    required this.whiteId,
    required this.blackId,
    required this.currentTurn,
    required this.fen,
    required this.ply,
    required this.status,
    required this.whiteClockMs,
    required this.blackClockMs,
    required this.lastMoveAt,
    this.endReason,
    this.lastMoveFrom,
    this.lastMoveTo,
    this.lastMoveSan,
  });

  factory ChessGameRow.fromMap(Map<String, dynamic> m) {
    final last = (m['last_move'] as Map?)?.cast<String, dynamic>();
    return ChessGameRow(
      id: m['id'] as String,
      matchId: m['match_id'] as String,
      gameNumber: (m['game_number'] as num).toInt(),
      whiteId: m['white_id'] as String,
      blackId: m['black_id'] as String,
      currentTurn: m['current_turn'] as String,
      fen: m['fen'] as String,
      ply: (m['ply'] as num).toInt(),
      status: m['status'] as String,
      endReason: m['end_reason'] as String?,
      whiteClockMs: (m['white_clock_ms'] as num?)?.toInt(),
      blackClockMs: (m['black_clock_ms'] as num?)?.toInt(),
      lastMoveAt: DateTime.parse(m['last_move_at'] as String),
      lastMoveFrom: last?['from'] as String?,
      lastMoveTo: last?['to'] as String?,
      lastMoveSan: last?['san'] as String?,
    );
  }

  final String id;
  final String matchId;
  final int gameNumber;
  final String whiteId;
  final String blackId;
  final String currentTurn; // 'white' | 'black'
  final String fen;
  final int ply;
  final String status; // active | white_won | black_won | draw | aborted
  final String? endReason;
  final int? whiteClockMs;
  final int? blackClockMs;
  final DateTime lastMoveAt;
  final String? lastMoveFrom;
  final String? lastMoveTo;
  final String? lastMoveSan;

  bool get isActive => status == 'active';
  ChessSide get turn =>
      currentTurn == 'white' ? ChessSide.white : ChessSide.black;

  /// Camp du joueur `uid`, ou null s'il ne joue pas cette partie.
  ChessSide? colorOf(String? uid) {
    if (uid == whiteId) return ChessSide.white;
    if (uid == blackId) return ChessSide.black;
    return null;
  }

  ChessPosition toPosition() => ChessPosition.fromFen(fen);
}
