{{flutter_js}}
{{flutter_build_config}}

// ARENA : pas de service worker Flutter (obsolète). Le sien se désinscrit à
// l'activation en emportant celui des notifications (même dossier /app/) :
// seul firebase-messaging-sw.js est enregistré (voir arena_boot.js).
_flutter.loader.load();
