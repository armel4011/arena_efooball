// Démarrage d'une partie jouée dans l'app (dames, échecs).
//
// L'écran se reconstruit toutes les 500 ms (horloges) et relançait la
// création de la partie à chaque fois qu'elle échouait : ~4 requêtes par
// seconde et toujours le même message générique (incident du 2026-12-08).
// Ce contrôleur espace les nouvelles tentatives et garde le motif lisible du
// dernier échec, affiché en clair sous le spinner.

/// Délai entre deux tentatives de création de la partie après un échec.
const kInAppStartRetryDelay = Duration(seconds: 5);

/// Motif lisible d'un refus de démarrage, à partir du code de l'Edge
/// Function. [scheduledAt] sert à annoncer l'heure de la partie.
String inAppStartErrorMessage(String? code, DateTime? scheduledAt) {
  switch (code) {
    case 'match_not_started_yet':
      if (scheduledAt == null) return "La partie n'est pas encore ouverte";
      final t = scheduledAt.toLocal();
      final hh = t.hour.toString().padLeft(2, '0');
      final mm = t.minute.toString().padLeft(2, '0');
      return 'La partie commence à $hh:$mm';
    case 'match_not_in_progress':
      return "Le match n'est plus en cours";
    default:
      return 'Démarrage impossible pour le moment, nouvel essai…';
  }
}

/// Espace les tentatives de démarrage (au plus une toutes les
/// [kInAppStartRetryDelay]) et retient le motif du dernier échec.
class InAppStartController {
  InAppStartController({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  bool _inFlight = false;
  DateTime? _retryAt;

  /// Motif du dernier échec (null : aucun échec ou dernier essai réussi).
  String? lastError;

  /// Vrai si une nouvelle tentative peut partir maintenant.
  bool get canAttempt =>
      !_inFlight && (_retryAt == null || !_clock().isBefore(_retryAt!));

  /// Lance [start] si c'est le moment ; ne fait rien sinon.
  Future<void> attempt(
    Future<void> Function() start, {
    required String? Function(Object error) codeOf,
    DateTime? scheduledAt,
  }) async {
    if (!canAttempt) return;
    _inFlight = true;
    try {
      await start();
      lastError = null;
    } catch (e) {
      lastError = inAppStartErrorMessage(codeOf(e), scheduledAt);
    } finally {
      // Même après un succès : la partie arrive par Realtime, pas de nouvel
      // appel à chaque reconstruction en attendant. Si elle n'arrive pas
      // (socket figé), le prochain essai renvoie la partie existante.
      _retryAt = _clock().add(kInAppStartRetryDelay);
      _inFlight = false;
    }
  }
}
