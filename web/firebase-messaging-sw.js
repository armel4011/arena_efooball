// ARENA — service worker des notifications web (Firebase Cloud Messaging).
// Affiche les pushes reçus quand l'app n'est pas au premier plan et ouvre
// la bonne page au clic. Configuration PUBLIQUE, alignée avec
// lib/core/config/firebase_web_options.dart.

// Dossier de l'app (/app/ en production, / en local) = portée du worker.
const appBase = new URL(self.registration.scope).pathname;

// Clic : déclaré AVANT le SDK Firebase pour garder la main sur la navigation.
self.addEventListener('notificationclick', (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  const data = event.notification.data || {};
  const payload = data.FCM_MSG ? (data.FCM_MSG.data || {}) : data;
  const route = typeof payload.route === 'string' && payload.route.startsWith('/')
    ? payload.route
    : '/';
  const url = new URL(appBase + '#' + route, self.location.origin).href;
  event.waitUntil((async () => {
    const wins = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    for (const w of wins) {
      const u = new URL(w.url);
      if (u.origin === self.location.origin && u.pathname.startsWith(appBase)) {
        await w.focus();
        return w.navigate(url);
      }
    }
    return clients.openWindow(url);
  })());
});

importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyBacJ90A-TkOc8RrSSPwERRxN2jeNE4iZg',
  authDomain: 'arena-caf28.firebaseapp.com',
  projectId: 'arena-caf28',
  storageBucket: 'arena-caf28.firebasestorage.app',
  messagingSenderId: '77395278409',
  appId: '1:77395278409:web:481964aeae2b34a0151d98',
});

const messaging = firebase.messaging();

// Les messages avec bloc `notification` sont affichés par le SDK. Ici :
// messages DATA-only (rappels « appel » de match ; réclamations de preuve
// ignorées, sans objet sur le web).
messaging.onBackgroundMessage((message) => {
  if (message.notification) return;
  const d = message.data || {};
  if (d.notification_type !== 'call_invite') return;
  const isMatch = d.scope === 'match_reminder' || d.scope === 'match_activated';
  const route = isMatch && d.scope_id ? '/match/' + d.scope_id : '/';
  return self.registration.showNotification(d.caller_name || 'ARENA', {
    body: isMatch ? 'Ton match commence : ouvre ARENA.' : 'Appel entrant sur ARENA.',
    icon: appBase + 'icons/Icon-192.png',
    badge: appBase + 'icons/Icon-192.png',
    tag: d.call_id || undefined,
    data: { route },
  });
});
