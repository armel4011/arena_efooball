import 'package:arena/data/repositories/profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Config de release publiée par les super-admins (table
/// `app_release_config`). Sert à proposer une mise à jour in-app (l'app
/// est distribuée en APK direct, hors Play Store).
class AppReleaseConfig {
  const AppReleaseConfig({
    required this.latestVersion,
    required this.apkUrl,
    this.latestBuild = 0,
    this.changelog,
    this.mandatory = false,
    this.minSupportedVersion,
    this.apkSha256,
  });

  factory AppReleaseConfig.fromJson(Map<String, dynamic> json) =>
      AppReleaseConfig(
        latestVersion: json['latest_version'] as String,
        apkUrl: json['apk_url'] as String,
        latestBuild: (json['latest_build'] as int?) ?? 0,
        changelog: json['changelog'] as String?,
        mandatory: (json['mandatory'] as bool?) ?? false,
        minSupportedVersion: json['min_supported_version'] as String?,
        apkSha256: (json['apk_sha256'] as String?)?.trim().toLowerCase(),
      );

  final String latestVersion;
  final String apkUrl;
  final int latestBuild;
  final String? changelog;
  final bool mandatory;
  final String? minSupportedVersion;

  /// Empreinte SHA-256 attendue de l'APK (hex minuscules). Sans elle, pas
  /// d'installation in-app : renvoi vers le navigateur.
  final String? apkSha256;
}

/// Résultat de la vérification de MAJ (null = à jour / pas de config).
class UpdateStatus {
  const UpdateStatus({
    required this.config,
    required this.currentVersion,
    required this.mandatory,
  });

  final AppReleaseConfig config;
  final String currentVersion;

  /// `true` si la version installée est sous le `min_supported_version`
  /// déclaré ET que la config est marquée obligatoire (force-update).
  final bool mandatory;
}

class AppUpdateRepository {
  const AppUpdateRepository(this._client);

  final SupabaseClient _client;
  static const _table = 'app_release_config';

  /// Lit la config Android active (ou null).
  Future<AppReleaseConfig?> fetchActiveAndroidConfig() async {
    final row = await _client
        .from(_table)
        .select()
        .eq('platform', 'android')
        .eq('is_active', true)
        .maybeSingle();
    if (row == null) return null;
    return AppReleaseConfig.fromJson(row);
  }

  /// **Admin** : lit la row brute (avec `id`) de la config Android active.
  Future<Map<String, dynamic>?> fetchAndroidConfigRow() async {
    return _client
        .from(_table)
        .select()
        .eq('platform', 'android')
        .eq('is_active', true)
        .maybeSingle();
  }

  /// **Admin** : publie / met à jour la config Android (RLS : is_admin).
  Future<void> upsertAndroidConfig({
    required String latestVersion,
    required String apkUrl,
    String? id,
    int latestBuild = 0,
    String? changelog,
    bool mandatory = false,
    String? minSupportedVersion,
    String? apkSha256,
  }) async {
    final payload = <String, dynamic>{
      'platform': 'android',
      'latest_version': latestVersion.trim(),
      'latest_build': latestBuild,
      'apk_url': apkUrl.trim(),
      'changelog': changelog?.trim(),
      'mandatory': mandatory,
      'min_supported_version': minSupportedVersion?.trim(),
      'is_active': true,
      'updated_by': _client.auth.currentUser?.id,
      // Clé absente tant que la colonne n'existe pas partout.
      if (apkSha256 != null) 'apk_sha256': apkSha256.trim().toLowerCase(),
    };
    if (id != null) {
      await _client.from(_table).update(payload).eq('id', id);
    } else {
      await _client.from(_table).insert(payload);
    }
  }
}

final appUpdateRepositoryProvider = Provider<AppUpdateRepository>((ref) {
  return AppUpdateRepository(ref.watch(supabaseClientProvider));
});

/// Compare deux noms de version sémantiques (« 1.2.3 »). Renvoie `true` si
/// [candidate] est STRICTEMENT plus récent que [current]. Tolère des
/// suffixes non numériques (ignorés) et des longueurs différentes.
bool isNewerVersion(String candidate, String current) {
  int cmp(String a, String b) {
    final pa = _versionParts(a);
    final pb = _versionParts(b);
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  return cmp(candidate, current) > 0;
}

List<int> _versionParts(String v) {
  // Garde la partie avant un éventuel '+' (build) ou '-' (pré-release).
  final core = v.split(RegExp('[+-]')).first.trim();
  return core
      .split('.')
      .map((p) => int.tryParse(p.replaceAll(RegExp('[^0-9]'), '')) ?? 0)
      .toList();
}

/// Hôtes d'où l'app accepte de télécharger un APK de mise à jour (https
/// uniquement). Une config pointant ailleurs n'est jamais proposée.
const kTrustedApkHosts = <String>{
  'arena237.com',
  'www.arena237.com',
  'mamfuexzadeejtjrtzrq.supabase.co',
};

bool isTrustedApkUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null &&
      uri.scheme == 'https' &&
      kTrustedApkHosts.contains(uri.host.toLowerCase());
}

/// Séquence de build : le millier du versionCode distingue le type d'APK
/// (universel, 64 bits…), la séquence est le reste.
int buildSequence(int versionCode) => versionCode % 1000;

/// Une MAJ est-elle à proposer ? Par numéro de build quand les deux sont
/// connus (un nom de version peut rester identique d'un build à l'autre),
/// sinon par nom de version.
bool isUpdateAvailable({
  required AppReleaseConfig config,
  required String installedVersion,
  required int installedBuild,
}) {
  if (config.latestBuild > 0 && installedBuild > 0) {
    return buildSequence(config.latestBuild) > buildSequence(installedBuild);
  }
  return isNewerVersion(config.latestVersion, installedVersion);
}

/// Vérifie s'il existe une MAJ proposable pour la version installée.
/// Renvoie `null` si l'app est à jour, s'il n'y a pas de config, ou hors
/// Android. Best-effort : toute erreur réseau est avalée (→ null).
final updateStatusProvider = FutureProvider.autoDispose<UpdateStatus?>((ref) async {
  try {
    final cfg = await ref.watch(appUpdateRepositoryProvider).fetchActiveAndroidConfig();
    if (cfg == null || !isTrustedApkUrl(cfg.apkUrl)) return null;
    final info = await PackageInfo.fromPlatform();
    final available = isUpdateAvailable(
      config: cfg,
      installedVersion: info.version,
      installedBuild: int.tryParse(info.buildNumber) ?? 0,
    );
    if (!available) return null;
    final mustForce = cfg.mandatory &&
        cfg.minSupportedVersion != null &&
        isNewerVersion(cfg.minSupportedVersion!, info.version);
    return UpdateStatus(
      config: cfg,
      currentVersion: info.version,
      mandatory: mustForce,
    );
  } catch (_) {
    return null;
  }
});
