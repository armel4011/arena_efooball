// Notifications web via `web/arena_boot.js` (SDK Firebase JS chargé depuis
// gstatic, service worker de l'app dans /app/). Hors web : non disponible.
export 'web_push_token_stub.dart'
    if (dart.library.js_interop) 'web_push_token_web.dart';
