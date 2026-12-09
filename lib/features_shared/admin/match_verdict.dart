import 'package:arena/data/repositories/admin/admin_matches_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// L'admin a fermé le choix du qualifié sans trancher : rien n'est écrit.
class VerdictCancelled implements Exception {
  const VerdictCancelled();
}

/// Code de la garde serveur `guard_knockout_result` : un match à élimination
/// directe ne peut pas se terminer sans vainqueur.
const knockoutTieErrorCode = 'AR001';

/// Pose le verdict admin. Sur une égalité refusée par le serveur (élimination
/// directe), demande à l'admin qui se qualifie via [pickWinner] puis repose le
/// verdict avec ce vainqueur. Retourne le vainqueur effectivement enregistré.
///
/// Lève [VerdictCancelled] si l'admin ferme le choix sans trancher.
Future<String?> setVerdictWithKnockoutTieChoice({
  required AdminMatchesRepository repo,
  required String matchId,
  required int scoreP1,
  required int scoreP2,
  required String? winnerId,
  required Future<String?> Function() pickWinner,
}) async {
  try {
    await repo.setVerdict(
      matchId: matchId,
      scoreP1: scoreP1,
      scoreP2: scoreP2,
      winnerId: winnerId,
    );
    return winnerId;
  } on PostgrestException catch (e) {
    if (e.code != knockoutTieErrorCode || winnerId != null) rethrow;
    final picked = await pickWinner();
    if (picked == null) throw const VerdictCancelled();
    await repo.setVerdict(
      matchId: matchId,
      scoreP1: scoreP1,
      scoreP2: scoreP2,
      winnerId: picked,
    );
    return picked;
  }
}
