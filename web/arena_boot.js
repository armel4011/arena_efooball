// ARENA — script de démarrage (fichier séparé : CSP sans 'unsafe-inline').
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('arena-loading');
  if (el) el.remove();
});
// Notifications : service worker installé dès le chargement, pour qu'il
// soit actif quand l'app demande le jeton (sinon le 1er essai échoue).
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('/firebase-messaging-sw.js', {
    scope: '/firebase-cloud-messaging-push-scope',
  }).catch(function () {});
}
