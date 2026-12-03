// Mise à jour intégrée : comparaison par build, adresses autorisées.
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:flutter_test/flutter_test.dart';

AppReleaseConfig _cfg({String version = '1.0.16', int build = 0}) =>
    AppReleaseConfig(
      latestVersion: version,
      apkUrl: 'https://arena237.com/downloads/arena.apk',
      latestBuild: build,
    );

void main() {
  group('isUpdateAvailable', () {
    test('build plus récent, même nom de version : proposée', () {
      expect(
        isUpdateAvailable(
          config: _cfg(version: '1.0.15', build: 4070),
          installedVersion: '1.0.15',
          installedBuild: 4066,
        ),
        isTrue,
      );
    });

    test('le millier (type d APK) est ignoré', () {
      // APK 64 bits installé (5049), universel publié (4050) : plus récent.
      expect(
        isUpdateAvailable(
          config: _cfg(build: 4050),
          installedVersion: '1.0.15',
          installedBuild: 5049,
        ),
        isTrue,
      );
      // Ancienne config (build 14) face à un build 4066 : rien à proposer.
      expect(
        isUpdateAvailable(
          config: _cfg(version: '1.0.13', build: 14),
          installedVersion: '1.0.15',
          installedBuild: 4066,
        ),
        isFalse,
      );
    });

    test('build inconnu : repli sur le nom de version', () {
      expect(
        isUpdateAvailable(
          config: _cfg(version: '1.0.16'),
          installedVersion: '1.0.15',
          installedBuild: 4066,
        ),
        isTrue,
      );
    });
  });

  test('isTrustedApkUrl : https et domaines Arena seulement', () {
    expect(isTrustedApkUrl('https://arena237.com/downloads/a.apk'), isTrue);
    expect(
      isTrustedApkUrl(
        'https://mamfuexzadeejtjrtzrq.supabase.co/storage/v1/object/a.apk',
      ),
      isTrue,
    );
    expect(isTrustedApkUrl('http://arena237.com/a.apk'), isFalse);
    expect(isTrustedApkUrl('https://arena237.com.evil.io/a.apk'), isFalse);
    expect(isTrustedApkUrl('pas une url'), isFalse);
  });

  test('fromJson lit l empreinte en minuscules', () {
    final c = AppReleaseConfig.fromJson({
      'latest_version': '1.0.16',
      'apk_url': 'https://arena237.com/a.apk',
      'apk_sha256': 'AB' * 32,
    });
    expect(c.apkSha256, 'ab' * 32);
  });

  group('resolveApk : la variante du téléphone', () {
    const cfg = AppReleaseConfig(
      latestVersion: '1.0.16',
      apkUrl: 'https://arena237.com/downloads/arena-android-universel.apk',
      latestBuild: 4071,
      apkSha256: 'u',
      apkSha256Ancien: 'a',
      apkSha256Moderne: 'm',
    );

    test('universel installé → universel', () {
      final a = resolveApk(cfg, 4070);
      expect(a.url, endsWith('arena-android-universel.apk'));
      expect(a.sha256, 'u');
    });

    test('64 bits installé (6070) → moderne', () {
      final a = resolveApk(cfg, 6070);
      expect(a.url, endsWith('arena-android-moderne.apk'));
      expect(a.sha256, 'm');
    });

    test('32 bits installé (5049) → ancien', () {
      final a = resolveApk(cfg, 5049);
      expect(a.url, endsWith('arena-android-ancien.apk'));
      expect(a.sha256, 'a');
    });

    test('URL non standard : pas de devinette, pas d empreinte', () {
      const other = AppReleaseConfig(
        latestVersion: '1.0.16',
        apkUrl: 'https://arena237.com/downloads/autre.apk',
        latestBuild: 4071,
        apkSha256: 'u',
      );
      final a = resolveApk(other, 6070);
      expect(a.url, endsWith('autre.apk'));
      expect(a.sha256, isNull);
    });
  });
}
