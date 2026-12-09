import 'package:arena/data/repositories/profile_repository.dart'
    show supabaseClientProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Décalage entre l'horloge du serveur et celle de l'appareil
/// (serveur − appareil), mesuré une fois via `server_now()`.
///
/// Les horloges des parties de dames/échecs décomptent depuis
/// `last_move_at` (heure serveur) : un téléphone en avance ou en retard
/// affichait un temps faux et réclamait la chute du drapeau trop tôt ou trop
/// tard. En cas d'échec de la mesure : aucun décalage (comportement d'avant).
final serverClockOffsetProvider = FutureProvider<Duration>((ref) async {
  try {
    final client = ref.watch(supabaseClientProvider);
    final sent = DateTime.now();
    final res = await client.rpc<dynamic>('server_now');
    final received = DateTime.now();
    final server = DateTime.parse(res as String);
    // Heure serveur rapportée au milieu de l'aller-retour.
    final midpoint = sent.add(received.difference(sent) ~/ 2);
    return server.difference(midpoint);
  } catch (_) {
    return Duration.zero;
  }
});

/// Heure « serveur » estimée sur l'appareil.
DateTime serverNow(Duration? offset) =>
    DateTime.now().add(offset ?? Duration.zero);
