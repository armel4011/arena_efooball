import 'dart:js_interop';

@JS('arenaIsIosBrowserTab')
external JSBoolean? _arenaIsIosBrowserTab();

/// `true` sur iPhone/iPad quand l'app web est ouverte dans le navigateur
/// (pas depuis l'icône de l'écran d'accueil). Voir `web/arena_boot.js`.
bool isIosBrowserTab() {
  try {
    return _arenaIsIosBrowserTab()?.toDart ?? false;
  } catch (_) {
    return false;
  }
}
