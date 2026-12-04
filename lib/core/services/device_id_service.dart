import 'dart:math';

import 'package:android_id/android_id.dart';
import 'package:arena/core/utils/platform_info.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Empreinte d'appareil — anti-faux-comptes à l'inscription (max 5
/// comptes/appareil + blocage auto-parrainage, garde serveur
/// `guard_signup_fraud`).
///
/// - Android : Settings.Secure.ANDROID_ID, stable à travers les
///   réinstallations pour une même clé de signature.
/// - Web : identifiant aléatoire `web:…` gardé dans le stockage du
///   navigateur. Plus faible (navigation privée / effacement des données le
///   renouvellent) mais arrête l'abus ordinaire.
///
/// Renvoie `null` ailleurs ou si l'ID n'est pas disponible : dans ce cas
/// aucune garde n'est appliquée (on ne bloque jamais une inscription faute
/// d'empreinte — c'est un signal, pas un mur).
Future<String?> readDeviceId() async {
  if (isWebPlatform) return _readWebDeviceId();
  if (!isAndroidPlatform) return null;
  try {
    final id = await const AndroidId().getId();
    if (id == null || id.trim().isEmpty) return null;
    return id.trim();
  } catch (_) {
    return null;
  }
}

const _webDeviceIdKey = 'arena.web_device_id';

Future<String?> _readWebDeviceId() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_webDeviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final rng = Random.secure();
    final hex = List<String>.generate(
      16,
      (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final id = 'web:$hex';
    await prefs.setString(_webDeviceIdKey, id);
    return id;
  } catch (_) {
    return null;
  }
}
