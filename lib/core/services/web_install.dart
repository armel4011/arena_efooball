// Installation de la version web sur l'écran d'accueil (iPhone).
// Hors web : jamais concerné.
export 'web_install_stub.dart'
    if (dart.library.js_interop) 'web_install_web.dart';
