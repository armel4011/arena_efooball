// =============================================================================
// ARENA — Repository du jeu d'échecs (Realtime + Edge Function d'autorité).
// =============================================================================
// Lecture : stream Realtime de la partie active (`chess_games`).
// Écriture : AUCUNE directe (RLS) — tout passe par l'Edge Function
// `chess-game` (start / move / timeout / resign), qui valide et fait foi.
// =============================================================================

import 'package:arena/core/utils/poll_stream.dart';
import 'package:arena/data/models/chess_game_row.dart';
import 'package:arena/data/repositories/profile_repository.dart'
    show supabaseClientProvider;
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Erreur renvoyée par l'Edge Function (code stable côté serveur).
class ChessActionException implements Exception {
  const ChessActionException(this.code);
  final String code;
  @override
  String toString() => 'ChessActionException($code)';
}

/// Partie à afficher parmi les lignes d'un match : l'active (la plus récente
/// en mort subite), sinon la dernière jouée.
ChessGameRow? pickDisplayedChessGame(List<Map<String, dynamic>> rows) {
  final current = rows.where((r) => (r['game_number'] as num) > 0).toList();
  if (current.isEmpty) return null;
  current.sort(
    (a, b) => (b['game_number'] as num).compareTo(a['game_number'] as num),
  );
  final active = current.firstWhere(
    (r) => r['status'] == 'active',
    orElse: () => current.first,
  );
  return ChessGameRow.fromMap(active);
}

class ChessRepository {
  const ChessRepository(this._client);

  final SupabaseClient _client;

  Stream<ChessGameRow?> watchActiveGame(String matchId) {
    return _client
        .from('chess_games')
        .stream(primaryKey: ['id'])
        .eq('match_id', matchId)
        .map(pickDisplayedChessGame);
  }

  /// Relecture directe (hors Realtime) de la partie à afficher.
  Future<ChessGameRow?> fetchActiveGame(String matchId) async {
    final rows =
        await _client.from('chess_games').select().eq('match_id', matchId);
    return pickDisplayedChessGame((rows as List).cast<Map<String, dynamic>>());
  }

  Future<void> start(String matchId) => _invoke('start', matchId);

  Future<Map<String, dynamic>> move(String matchId, ChessMoveIntent m) =>
      _invoke(
        'move',
        matchId,
        move: {
          'from': m.from,
          'to': m.to,
          if (m.promotion != null) 'promotion': m.promotion,
        },
      );

  Future<void> claimTimeout(String matchId) => _invoke('timeout', matchId);

  Future<void> resign(String matchId) => _invoke('resign', matchId);

  Future<Map<String, dynamic>> _invoke(
    String action,
    String matchId, {
    Map<String, dynamic>? move,
  }) async {
    final FunctionResponse res;
    try {
      res = await _client.functions.invoke(
        'chess-game',
        body: {
          'action': action,
          'matchId': matchId,
          if (move != null) 'move': move,
        },
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? details['error'] as String? : null;
      throw ChessActionException(code ?? 'http_${e.status}');
    }
    final data = (res.data as Map?)?.cast<String, dynamic>() ?? const {};
    if (res.status != 200) {
      throw ChessActionException(
        (data['error'] as String?) ?? 'http_${res.status}',
      );
    }
    return data;
  }
}

final chessRepositoryProvider = Provider<ChessRepository>((ref) {
  return ChessRepository(ref.watch(supabaseClientProvider));
});

/// Partie active d'un match (Realtime). Se joue en ligne : pas de cache.
final chessActiveGameProvider =
    StreamProvider.family.autoDispose<ChessGameRow?, String>((ref, matchId) {
  final repo = ref.watch(chessRepositoryProvider);
  // Relecture périodique si le canal Realtime se fige.
  return withPeriodicRefresh(
    repo.watchActiveGame(matchId),
    () => repo.fetchActiveGame(matchId),
  );
});
