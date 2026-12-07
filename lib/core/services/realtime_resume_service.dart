import 'dart:async';
import 'dart:math';

import 'package:arena/data/repositories/admin_chat_repository.dart';
import 'package:arena/data/repositories/friends_repository.dart';
import 'package:arena/data/repositories/notification_repository.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Filet de sécurité du temps réel au retour au premier plan.
///
/// **Ce que fait déjà le SDK** (supabase_flutter 2.12) : au passage en
/// arrière-plan (`paused`) il ferme le WebSocket Realtime — la connexion ne
/// compte donc plus dans le quota de connexions simultanées — puis, au
/// retour (`resumed`), il rouvre le socket et rejoint chaque canal
/// (`forceRejoin`). Les flux `.stream()` rechargent alors leurs données
/// d'eux-mêmes (`_getPostgrestData` à chaque nouvel abonnement), ce qui
/// rattrape les événements manqués pendant l'absence.
///
/// **Ce que fait ce service** : rien dans le cas normal. Il attend quelques
/// secondes après le retour (avec un délai aléatoire, pour que des centaines
/// de téléphones revenus en même temps — début d'un tour de tournoi — ne
/// vérifient pas tous à la même seconde), puis contrôle que le socket est
/// rouvert et que tous les canaux sont rejoints. Seulement si ce n'est pas
/// le cas, il recrée les flux critiques (notifications, messages admin,
/// amis) pour ne pas laisser l'écran figé.
///
/// Avant, ces 6 flux étaient recréés à CHAQUE retour : comme le SDK ferme
/// le socket en arrière-plan, la garde « socket encore ouvert » ne jouait
/// jamais, et chaque retour coûtait 6 départs + 6 jointures + 6 lectures en
/// plus de la reprise faite par le SDK — autant de charge inutile au
/// démarrage d'un tour, quand tous les joueurs rouvrent l'app ensemble.
///
/// **Comment l'activer** : `ref.watch(realtimeResumeServiceProvider)` dans
/// un widget racine (MainLayout). Le provider est keep-alive.
class RealtimeResumeService extends WidgetsBindingObserver {
  RealtimeResumeService(
    this._ref, {
    bool Function()? isRealtimeHealthy,
    void Function()? repair,
    Random? random,
    this.baseDelay = const Duration(seconds: 4),
    this.maxJitter = const Duration(seconds: 3),
  })  : _isRealtimeHealthy = isRealtimeHealthy ?? _sdkRealtimeHealthy,
        _repairOverride = repair,
        _random = random ?? Random();

  final Ref _ref;
  final bool Function() _isRealtimeHealthy;
  final void Function()? _repairOverride;
  final Random _random;

  /// Délai minimal laissé au SDK pour rouvrir le socket et rejoindre.
  final Duration baseDelay;

  /// Étalement aléatoire ajouté à [baseDelay] (0 → [maxJitter]).
  final Duration maxJitter;

  bool _attached = false;
  Timer? _check;

  void attach() {
    if (_attached) return;
    WidgetsBinding.instance.addObserver(this);
    _attached = true;
  }

  void detach() {
    _check?.cancel();
    _check = null;
    if (!_attached) return;
    WidgetsBinding.instance.removeObserver(this);
    _attached = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _check?.cancel();
        _check = Timer(_delay(), _verify);
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        // Reparti en arrière-plan avant le contrôle : il sera refait au
        // prochain retour.
        _check?.cancel();
        _check = null;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        break;
    }
  }

  Duration _delay() {
    final jitterMs = maxJitter.inMilliseconds;
    final extra = jitterMs > 0 ? _random.nextInt(jitterMs + 1) : 0;
    return baseDelay + Duration(milliseconds: extra);
  }

  void _verify() {
    _check = null;
    if (_isRealtimeHealthy()) return;
    final override = _repairOverride;
    if (override != null) {
      override();
      return;
    }
    _ref
      ..invalidate(userNotificationsProvider)
      ..invalidate(userAdminMessagesProvider)
      ..invalidate(incomingFriendRequestsProvider)
      ..invalidate(outgoingFriendRequestsProvider)
      ..invalidate(acceptedFriendsProvider)
      ..invalidate(incomingFriendRequestsCountProvider);
  }

  /// Socket ouvert et chaque canal rejoint (ou en cours de jointure).
  static bool _sdkRealtimeHealthy() {
    final realtime = Supabase.instance.client.realtime;
    if (!realtime.isConnected) return false;
    for (final channel in realtime.channels) {
      // Même accès que supabase_flutter pour sa propre reprise.
      // ignore: invalid_use_of_internal_member
      final joined = channel.isJoined;
      // ignore: invalid_use_of_internal_member
      final joining = channel.isJoining;
      if (!joined && !joining) return false;
    }
    return true;
  }
}

/// Service singleton — keep-alive sur toute la session. A watcher dans
/// un widget racine (MainLayout) pour que l'observer reste attache.
final realtimeResumeServiceProvider = Provider<RealtimeResumeService>((ref) {
  final svc = RealtimeResumeService(ref)..attach();
  ref.onDispose(svc.detach);
  return svc;
});
