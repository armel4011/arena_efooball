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
    this.apkSha256Ancien,
    this.apkSha256Moderne,
  });

  factory AppReleaseConfig.fromJson(Map<String, dynamic> json) =>
      AppReleaseConfig(
        latestVersion: json['latest_version'] as String,
        apkUrl: json['apk_url'] as String,
        latestBuild: (json['latest_build'] as int?) ?? 0,
        changelog: json['changelog'] as String?,
        mandatory: (json['mandatory'] as bool?) ?? false,
        minSupportedVersion: json['min_supported_version'] as String?,
        apkSha256: _sha(json['apk_sha256']),
        apkSha256Ancien: _sha(json['apk_sha256_ancien']),
        apkSha256Moderne: _sha(json['apk_sha256_moderne']),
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

  /// Empreintes des APK par architecture (32 bits « ancien », 64 bits
  /// « moderne »), publiés à côté de l'universel.
  final String? apkSha256Ancien;
  final String? apkSha256Moderne;

  static String? _sha(Object? v) {
    final t = (v as String?)?.trim().toLowerCase();
    return (t == null || t.isEmpty) ? null : t;
  }
}

/// Variante d'APK publiée sur le site. Le build split-per-abi ajoute
/// 1000 × l'ABI au numéro de build de l'universel (32 bits +1000, 64 bits
/// +2000) : un téléphone ne peut installer que SA variante, sinon Android
/// refuse un numéro plus petit (retour en arrière).
enum ApkVariant { universel, ancien, moderne }

ApkVariant apkVariantFor({required int installedBuild, required int latestBuild}) {
  if (installedBuild <= 0 || latestBuild <= 0) return ApkVariant.universel;
  return switch (installedBuild ~/ 1000 - latestBuild ~/ 1000) {
    1 => ApkVariant.ancien,
    2 => ApkVariant.moderne,
    _ => ApkVariant.universel,
  };
}

/// APK à télécharger pour ce téléphone et son empreinte attendue (null :
/// pas d'installation in-app, renvoi vers le navigateur).
class ResolvedApk {
  const ResolvedApk(this.url, this.sha256);
  final String url;
  final String? sha256;
}

const _universelApkName = 'arena-android-universel.apk';

ResolvedApk resolveApk(AppReleaseConfig cfg, int installedBuild) {
  final variant =
      apkVariantFor(installedBuild: installedBuild, latestBuild: cfg.latestBuild);
  if (variant == ApkVariant.universel) {
    return ResolvedApk(cfg.apkUrl, cfg.apkSha256);
  }
  if (!cfg.apkUrl.contains(_universelApkName)) {
    // URL non standard : on ne devine pas la variante.
    return ResolvedApk(cfg.apkUrl, null);
  }
  return ResolvedApk(
    cfg.apkUrl.replaceFirst(_universelApkName, 'arena-android-${variant.name}.apk'),
    variant == ApkVariant.ancien ? cfg.apkSha256Ancien : cfg.apkSha256Moderne,
  );
}

/// Résultat de la vérification de MAJ (null = à jour / pas de config).
class UpdateStatus {
  const UpdateStatus({
    required this.config,
    required this.currentVersion,
    required this.mandatory,
    ResolvedApk? apk,
  }) : _apk = apk;

  final AppReleaseConfig config;
  final ResolvedApk? _apk;

  /// APK adapté à ce téléphone (universel par défaut).
  ResolvedApk get apk => _apk ?? ResolvedApk(config.apkUrl, config.apkSha256);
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
    String? apkSha256Ancien,
    String? apkSha256Moderne,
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
      if (apkSha256Ancien != null)
        'apk_sha256_ancien': apkSha256Ancien.trim().toLowerCase(),
      if (apkSha256Moderne != null)
        'apk_sha256_moderne': apkSha256Moderne.trim().toLowerCase(),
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
    final installedBuild = int.tryParse(info.buildNumber) ?? 0;
    final available = isUpdateAvailable(
      config: cfg,
      installedVersion: info.version,
      installedBuild: installedBuild,
    );
    if (!available) return null;
    final mustForce = cfg.mandatory &&
        cfg.minSupportedVersion != null &&
        isNewerVersion(cfg.minSupportedVersion!, info.version);
    return UpdateStatus(
      config: cfg,
      currentVersion: info.version,
      mandatory: mustForce,
      apk: resolveApk(cfg, installedBuild),
    );
  } catch (_) {
    return null;
  }
});
