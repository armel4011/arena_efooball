import 'dart:async';

import 'package:arena/core/config/firebase_web_options.dart';
import 'package:arena/core/services/web_push_token.dart';
import 'package:arena/core/utils/error_reporter.dart';
import 'package:arena/core/utils/platform_info.dart';
import 'package:arena/data/repositories/notification_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État des notifications sur la version web.
enum WebPushStatus {
  /// Pas sur le web, Firebase absent, ou navigateur sans Web Push (iPhone
  /// hors écran d'accueil, iOS < 16.4).
  unsupported,

  /// Supporté mais pas encore autorisé : il faut un geste de l'utilisateur
  /// (exigence iOS) → bouton « Activer ».
  needsPermission,

  /// Refusé par l'utilisateur (réglages du navigateur pour revenir).
  denied,

  /// Autorisé, jeton enregistré sur le profil.
  enabled,
}

/// Notifications web (PWA iPhone / navigateur) : jeton FCM web enregistré
/// dans `profiles.fcm_token`, comme sur Android ; l'affichage hors app et le
/// clic sont gérés par `web/firebase-messaging-sw.js`.
final webPushControllerProvider =
    AsyncNotifierProvider.autoDispose<WebPushController, WebPushStatus>(
  WebPushController.new,
);

class WebPushController extends AutoDisposeAsyncNotifier<WebPushStatus> {
  @override
  Future<WebPushStatus> build() async {
    final userId = ref.watch(currentSessionProvider)?.user.id;
    if (!isWebPlatform || userId == null || firebaseWebVapidKey.isEmpty) {
      return WebPushStatus.unsupported;
    }
    try {
      return switch (webPushPermission()) {
        'granted' => await _register(userId),
        'denied' => WebPushStatus.denied,
        'default' => WebPushStatus.needsPermission,
        _ => WebPushStatus.unsupported,
      };
    } catch (e, st) {
      unawaited(reportError(e, st, context: 'WebPush.build'));
      return WebPushStatus.unsupported;
    }
  }

  /// À appeler depuis un tap (iOS refuse la demande hors geste).
  Future<void> enable() async {
    final userId = ref.read(currentSessionProvider)?.user.id;
    if (userId == null) return;
    try {
      final permission = await requestWebPushPermission();
      state = AsyncData(
        permission == 'granted'
            ? await _register(userId)
            : permission == 'denied'
                ? WebPushStatus.denied
                : WebPushStatus.needsPermission,
      );
    } catch (e, st) {
      unawaited(reportError(e, st, context: 'WebPush.enable'));
      // Autorisation peut-être accordée : on relit l'état (nouvel essai).
      ref.invalidateSelf();
    }
  }

  Future<WebPushStatus> _register(String userId) async {
    // Juste après l'autorisation (ou au 1er chargement, service worker pas
    // encore actif), la demande de jeton peut échouer : jusqu'à 4 essais.
    String? token;
    for (var attempt = 1;; attempt++) {
      try {
        token = await requestWebPushToken(firebaseWebVapidKey);
        break;
      } catch (_) {
        if (attempt == 4) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
      }
    }
    if (token == null || token.isEmpty) return WebPushStatus.needsPermission;
    // Jeton relu à chaque ouverture : un renouvellement est donc repris.
    await ref
        .read(notificationRepositoryProvider)
        .saveFcmToken(userId: userId, token: token);
    return WebPushStatus.enabled;
  }
}
