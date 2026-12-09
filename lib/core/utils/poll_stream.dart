import 'dart:async';

/// Stream qui émet le résultat de [fetch] toutes les [interval].
///
/// Pattern de downgrade Realtime → HTTP polling pour scaler.
/// 1 connexion WebSocket par client par stream Supabase devient
/// prohibitif au-delà de 50k users actifs concurrents (limite Pro plan
/// = 500 channels). À l'inverse, le polling reste linéaire avec les
/// requêtes/s — supporté par PostgREST sans plafond.
///
/// Le 1er fetch est immédiat ; chaque tick suivant attend [interval]
/// (cancel-safe via `await for` côté Riverpod).
Stream<T> pollStream<T>(
  Duration interval,
  Future<T> Function() fetch,
) async* {
  yield await fetch();
  while (true) {
    await Future<void>.delayed(interval);
    yield await fetch();
  }
}

/// Relaie [live] (Realtime) et le complète par [fetch] toutes les [interval].
///
/// Filet de sécurité quand le canal Realtime se fige sans erreur (réseau
/// mobile, mise en veille) : l'écran restait sur un état périmé. Une erreur
/// du flux Realtime n'est relayée que tant qu'aucune donnée n'a été reçue ;
/// ensuite la relecture périodique prend le relais. Les échecs de [fetch]
/// sont ignorés (nouvel essai au tick suivant).
Stream<T> withPeriodicRefresh<T>(
  Stream<T> live,
  Future<T> Function() fetch, {
  Duration interval = const Duration(seconds: 8),
}) {
  late final StreamController<T> controller;
  StreamSubscription<T>? sub;
  Timer? timer;
  var hasData = false;

  void emit(T value) {
    if (controller.isClosed) return;
    hasData = true;
    controller.add(value);
  }

  controller = StreamController<T>(
    onListen: () {
      sub = live.listen(
        emit,
        onError: (Object e, StackTrace st) {
          if (!hasData && !controller.isClosed) controller.addError(e, st);
        },
      );
      timer = Timer.periodic(interval, (_) async {
        try {
          emit(await fetch());
        } catch (_) {
          // Nouvel essai au prochain tick.
        }
      });
    },
    onCancel: () async {
      timer?.cancel();
      await sub?.cancel();
    },
  );
  return controller.stream;
}
