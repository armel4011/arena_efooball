import 'dart:async';

import 'package:arena/core/config/firebase_web_options.dart';
import 'package:arena/core/utils/error_reporter.dart';
import 'package:arena/core/utils/platform_info.dart';
import 'package:arena/data/repositories/notification_repository.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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
  StreamSubscription<String>? _refreshSub;

  @override
  Future<WebPushStatus> build() async {
    ref.onDispose(() => _refreshSub?.cancel());
    final userId = ref.watch(currentSessionProvider)?.user.id;
    if (!isWebPlatform || userId == null || firebaseWebVapidKey.isEmpty) {
      return WebPushStatus.unsupported;
    }
    try {
      if (Firebase.apps.isEmpty) return WebPushStatus.unsupported;
      final messaging = FirebaseMessaging.instance;
      if (!await messaging.isSupported()) return WebPushStatus.unsupported;
      final settings = await messaging.getNotificationSettings();
      return switch (settings.authorizationStatus) {
        AuthorizationStatus.authorized ||
        AuthorizationStatus.provisional =>
          await _register(userId),
        AuthorizationStatus.denied => WebPushStatus.denied,
        AuthorizationStatus.notDetermined => WebPushStatus.needsPermission,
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
      final settings = await FirebaseMessaging.instance.requestPermission();
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      state = AsyncData(
        granted ? await _register(userId) : WebPushStatus.denied,
      );
    } catch (e, st) {
      unawaited(reportError(e, st, context: 'WebPush.enable'));
    }
  }

  Future<WebPushStatus> _register(String userId) async {
    final messaging = FirebaseMessaging.instance;
    final repo = ref.read(notificationRepositoryProvider);
    String? token;
    try {
      token = await messaging.getToken(vapidKey: firebaseWebVapidKey);
    } catch (_) {
      // 1er appel : le service worker peut ne pas être encore actif.
      await Future<void>.delayed(const Duration(seconds: 2));
      token = await messaging.getToken(vapidKey: firebaseWebVapidKey);
    }
    if (token == null || token.isEmpty) return WebPushStatus.needsPermission;
    await repo.saveFcmToken(userId: userId, token: token);
    await _refreshSub?.cancel();
    _refreshSub = messaging.onTokenRefresh.listen((t) {
      if (t.isEmpty) return;
      unawaited(
        repo.saveFcmToken(userId: userId, token: t).catchError(
              (Object e, StackTrace st) =>
                  reportError(e, st, context: 'WebPush.onTokenRefresh'),
            ),
      );
    });
    return WebPushStatus.enabled;
  }
}
