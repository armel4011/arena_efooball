// ARENA — script de démarrage (fichier séparé : CSP sans 'unsafe-inline').
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('arena-loading');
  if (el) el.remove();
});

// Notifications : service worker installé dès le chargement, DANS le dossier
// de l'app (/app/ en production) — il est donc actif quand l'app demande le
// jeton. Firebase chercherait sinon /firebase-messaging-sw.js à la racine du
// domaine : le jeton est demandé ici avec CET enregistrement
// (appelé depuis lib/core/services/web_push_token_web.dart).
var arenaSw = 'serviceWorker' in navigator
  ? navigator.serviceWorker.register('firebase-messaging-sw.js', { scope: './' })
  : Promise.reject(new Error('service worker indisponible'));
arenaSw.catch(function () {});

// SDK Firebase chargé ici (gstatic, autorisé par la CSP) : en release, les
// modules de flutterfire ne sont pas exposés sur window. Configuration
// PUBLIQUE, alignée avec lib/core/config/firebase_web_options.dart.
var FB = 'https://www.gstatic.com/firebasejs/10.13.2/';
var arenaFirebaseConfig = {
  apiKey: 'AIzaSyBacJ90A-TkOc8RrSSPwERRxN2jeNE4iZg',
  authDomain: 'arena-caf28.firebaseapp.com',
  projectId: 'arena-caf28',
  storageBucket: 'arena-caf28.firebasestorage.app',
  messagingSenderId: '77395278409',
  appId: '1:77395278409:web:481964aeae2b34a0151d98',
};

// 'unsupported' (iPhone hors écran d'accueil, iOS < 16.4…), 'default',
// 'granted' ou 'denied'.
window.arenaPushPermission = function () {
  if (!('Notification' in window) || !('serviceWorker' in navigator) ||
      !('PushManager' in window)) {
    return 'unsupported';
  }
  return Notification.permission;
};

// À appeler depuis un tap (iOS refuse la demande hors geste).
window.arenaRequestPushPermission = function () {
  return Notification.requestPermission();
};

var arenaForegroundWired = false;

window.arenaGetPushToken = async function (vapidKey) {
  var reg = await arenaSw;
  await navigator.serviceWorker.ready;
  var core = await import(FB + 'firebase-app.js');
  var msg = await import(FB + 'firebase-messaging.js');
  var app = core.getApps().find(function (a) { return a.name === 'arena-push'; }) ||
    core.initializeApp(arenaFirebaseConfig, 'arena-push');
  var messaging = msg.getMessaging(app);
  if (!arenaForegroundWired) {
    arenaForegroundWired = true;
    // App ouverte : FCM ne passe pas par le service worker → on affiche.
    msg.onMessage(messaging, function (m) {
      var n = m.notification;
      if (!n) return;
      var route = m.data && typeof m.data.route === 'string' ? m.data.route : '/';
      reg.showNotification(n.title || 'ARENA', {
        body: n.body || '',
        icon: 'icons/Icon-192.png',
        data: { route: route },
      });
    });
  }
  return msg.getToken(messaging, {
    vapidKey: vapidKey,
    serviceWorkerRegistration: reg,
  });
};

// iPhone / iPad dans le navigateur (pas depuis l'icône de l'écran d'accueil) :
// l'app doit y être ajoutée pour les notifications (iOS 16.4+).
window.arenaIsIosBrowserTab = function () {
  var ua = navigator.userAgent || '';
  var ios = /iPhone|iPad|iPod/.test(ua) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  var standalone = navigator.standalone === true ||
    (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches);
  return ios && !standalone;
};
