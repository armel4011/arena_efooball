String webPushPermission() => 'unsupported';

Future<String> requestWebPushPermission() =>
    throw UnsupportedError('Web Push : web uniquement');

Future<String?> requestWebPushToken(String vapidKey) =>
    throw UnsupportedError('Web Push : web uniquement');
