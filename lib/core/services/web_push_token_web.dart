import 'dart:js_interop';

@JS('arenaPushPermission')
external JSString _arenaPushPermission();

@JS('arenaRequestPushPermission')
external JSPromise<JSString> _arenaRequestPushPermission();

@JS('arenaGetPushToken')
external JSPromise<JSString?> _arenaGetPushToken(JSString vapidKey);

/// 'unsupported', 'default', 'granted' ou 'denied'.
String webPushPermission() => _arenaPushPermission().toDart;

/// Demande d'autorisation (à appeler depuis un tap).
Future<String> requestWebPushPermission() async =>
    (await _arenaRequestPushPermission().toDart).toDart;

/// Demande le jeton FCM avec l'enregistrement du service worker de l'app.
Future<String?> requestWebPushToken(String vapidKey) async {
  final token = await _arenaGetPushToken(vapidKey.toJS).toDart;
  return token?.toDart;
}
