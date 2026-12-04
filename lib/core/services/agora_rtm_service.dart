// Agora RTM (présence + « en train d'écrire » dans le chat de match).
// `agora_rtm` repose sur dart:ffi, absent du web : la version web est un
// service inerte (le chat reste fonctionnel, sans ces indications).
export 'agora_rtm_events.dart';
export 'agora_rtm_service_native.dart'
    if (dart.library.js_interop) 'agora_rtm_service_web.dart';
