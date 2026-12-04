import 'package:firebase_core/firebase_core.dart';

/// Configuration Firebase de l'app Web « ARENA web » (projet arena-caf28).
/// Valeurs PUBLIQUES par nature (embarquées dans le JS servi au navigateur) ;
/// à garder alignées avec `web/firebase-messaging-sw.js`.
const firebaseWebOptions = FirebaseOptions(
  apiKey: 'AIzaSyBacJ90A-TkOc8RrSSPwERRxN2jeNE4iZg',
  appId: '1:77395278409:web:481964aeae2b34a0151d98',
  messagingSenderId: '77395278409',
  projectId: 'arena-caf28',
  authDomain: 'arena-caf28.firebaseapp.com',
  storageBucket: 'arena-caf28.firebasestorage.app',
);

/// Clé publique Web Push (VAPID) — onglet Cloud Messaging de la console.
const firebaseWebVapidKey =
    'BChmvy3rllhLAzGvQz5xaw7j01PsoGphHzDT9hdL-jFnL3zgjUS-t1Q1fa2y0wBvP15FLy07BAyw14N09wkp2w4';
