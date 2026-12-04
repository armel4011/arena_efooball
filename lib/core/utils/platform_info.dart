import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// `true` sur un téléphone Android (app native).
///
/// Sur le web, `Platform` de `dart:io` lève une exception dès qu'on
/// l'interroge : tout test de plateforme passe donc par ces helpers, qui
/// répondent `false` dans le navigateur (version web pour iPhone).
bool get isAndroidPlatform => !kIsWeb && Platform.isAndroid;

/// `true` dans le navigateur (version web, notamment pour iPhone).
bool get isWebPlatform => kIsWeb;
