import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran super-admin : publier la version proposée en MAJ in-app
/// (table `app_release_config`). L'app user lit cette config au démarrage.
class SuperAdminAppUpdate extends ConsumerStatefulWidget {
  const SuperAdminAppUpdate({super.key});

  @override
  ConsumerState<SuperAdminAppUpdate> createState() =>
      _SuperAdminAppUpdateState();
}

class _SuperAdminAppUpdateState extends ConsumerState<SuperAdminAppUpdate> {
  final _version = TextEditingController();
  final _build = TextEditingController();
  final _apkUrl = TextEditingController();
  final _apkSha = TextEditingController();
  final _apkShaAncien = TextEditingController();
  final _apkShaModerne = TextEditingController();
  final _changelog = TextEditingController();
  final _minSupported = TextEditingController();
  bool _mandatory = false;

  String? _rowId;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _version.dispose();
    _build.dispose();
    _apkUrl.dispose();
    _apkSha.dispose();
    _apkShaAncien.dispose();
    _apkShaModerne.dispose();
    _changelog.dispose();
    _minSupported.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row =
          await ref.read(appUpdateRepositoryProvider).fetchAndroidConfigRow();
      if (row != null) {
        _rowId = row['id'] as String?;
        _version.text = (row['latest_version'] as String?) ?? '';
        _build.text = ((row['latest_build'] as int?) ?? 0).toString();
        _apkUrl.text = (row['apk_url'] as String?) ?? '';
        _apkSha.text = (row['apk_sha256'] as String?) ?? '';
        _apkShaAncien.text = (row['apk_sha256_ancien'] as String?) ?? '';
        _apkShaModerne.text = (row['apk_sha256_moderne'] as String?) ?? '';
        _changelog.text = (row['changelog'] as String?) ?? '';
        _minSupported.text = (row['min_supported_version'] as String?) ?? '';
        _mandatory = (row['mandatory'] as bool?) ?? false;
      }
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_version.text.trim().isEmpty || _apkUrl.text.trim().isEmpty) {
      setState(() => _error = "Version et URL de l'APK sont obligatoires.");
      return;
    }
    final sha = _apkSha.text.trim().toLowerCase();
    final shaAncien = _apkShaAncien.text.trim().toLowerCase();
    final shaModerne = _apkShaModerne.text.trim().toLowerCase();
    final shaFormat = RegExp(r'^[0-9a-f]{64}$');
    if ([sha, shaAncien, shaModerne]
        .any((h) => h.isNotEmpty && !shaFormat.hasMatch(h))) {
      setState(() => _error = 'Empreinte SHA-256 invalide (64 caractères hexadécimaux).');
      return;
    }
    if (!isTrustedApkUrl(_apkUrl.text)) {
      setState(() => _error = "URL de l'APK refusée : https sur arena237.com ou le stockage Supabase.");
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(appUpdateRepositoryProvider).upsertAndroidConfig(
            id: _rowId,
            latestVersion: _version.text,
            latestBuild: int.tryParse(_build.text.trim()) ?? 0,
            apkUrl: _apkUrl.text,
            apkSha256: sha.isEmpty ? null : sha,
            apkSha256Ancien: shaAncien.isEmpty ? null : shaAncien,
            apkSha256Moderne: shaModerne.isEmpty ? null : shaModerne,
            changelog: _changelog.text,
            mandatory: _mandatory,
            minSupportedVersion: _minSupported.text.trim().isEmpty
                ? null
                : _minSupported.text,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Config de mise à jour publiée.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Échec : $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ArenaAppBar(title: 'MISE À JOUR APP'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(ArenaSpacing.lg),
                  children: [
                    const _UpdateEmblem(),
                    ValueListenableBuilder(
                      valueListenable: _version,
                      builder: (_, v, __) => v.text.trim().isEmpty
                          ? const SizedBox.shrink()
                          : ExcludeSemantics(
                              child: Center(
                                child: ArenaChromeText(
                                  v.text.trim(),
                                  style: ArenaText.display
                                      .copyWith(fontSize: 76),
                                  textAlign: TextAlign.center,
                                  fit: true,
                                ),
                              ),
                            ),
                    ),
                    Text(
                      'Publie la dernière version proposée aux utilisateurs '
                      '(distribution APK hors Play Store). '
                      "L'app compare son nom de version à « Version publiée ».",
                      style: ArenaText.body,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: ArenaSpacing.lg),
                    ArenaSurface(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label('Version publiée (ex 1.1.0)'),
                          ArenaTextField(
                            controller: _version,
                            hint: '1.1.0',
                          ),
                          const SizedBox(height: ArenaSpacing.md),
                          _label('Build (versionCode)'),
                          ArenaTextField(
                            controller: _build,
                            hint: '11',
                            keyboardType: TextInputType.number,
                          ),
                          const SizedBox(height: ArenaSpacing.md),
                          _label("URL de l'APK"),
                          ArenaTextField(
                            controller: _apkUrl,
                            prefixIcon: Icons.link,
                            hint: 'https://arena237.com/downloads/'
                                'arena-android-universel.apk',
                          ),
                          const SizedBox(height: ArenaSpacing.md),
                          _label("Empreinte SHA-256 de l'APK universel"),
                          ArenaTextField(
                            controller: _apkSha,
                            hint: 'certutil -hashfile arena.apk SHA256',
                          ),
                          const SizedBox(height: ArenaSpacing.md),
                          _label('Empreinte APK « moderne » (64 bits)'),
                          ArenaTextField(controller: _apkShaModerne),
                          const SizedBox(height: ArenaSpacing.md),
                          _label('Empreinte APK « ancien » (32 bits)'),
                          ArenaTextField(controller: _apkShaAncien),
                          const SizedBox(height: ArenaSpacing.md),
                          _label('Notes de version'),
                          ArenaTextField(
                            controller: _changelog,
                            hint: 'Nouveautés de cette version…',
                            minLines: 3,
                            maxLines: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ArenaSpacing.md),
                    ArenaSurface(
                      accent: _mandatory ? ArenaColors.neonRed : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _mandatory,
                            onChanged: (v) => setState(() => _mandatory = v),
                            title: Text(
                              'Mise à jour obligatoire',
                              style: ArenaText.h1.copyWith(fontSize: 24),
                            ),
                            subtitle: Text(
                              'Bloque les versions sous le « build minimum » '
                              'ci-dessous. Laisser OFF = simple suggestion.',
                              style: ArenaText.body,
                            ),
                          ),
                          if (_mandatory) ...[
                            const SizedBox(height: ArenaSpacing.sm),
                            _label('Version minimale supportée (ex 1.0.5)'),
                            ArenaTextField(
                              controller: _minSupported,
                              hint: '1.0.5',
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: ArenaSpacing.md),
                      ArenaNotice(
                        color: ArenaColors.neonRed,
                        icon: Icons.error_outline,
                        message: _error,
                      ),
                    ],
                    const SizedBox(height: ArenaSpacing.lg),
                    SuperSolidButton(
                      label: _saving ? 'PUBLICATION…' : 'PUBLIER',
                      icon: Icons.rocket_launch,
                      color: ArenaColors.signalBlue,
                      large: true,
                      onPressed: _saving ? null : _save,
                      isLoading: _saving,
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: ArenaText.inputLabel.copyWith(fontSize: 11),
        ),
      );
}

/// Pictogramme de mise à jour dans ses anneaux.
class _UpdateEmblem extends StatelessWidget {
  const _UpdateEmblem();

  static const _c = ArenaColors.signalBlue;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 210,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final (d, a) in const [(200.0, 0.18), (160.0, 0.35)])
                Container(
                  width: d,
                  height: d,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _c.withValues(alpha: a),
                      width: 2,
                    ),
                  ),
                ),
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  gradient: ArenaUltra.button(_c),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: ArenaUltra.glow(_c),
                ),
                child: const Icon(
                  Icons.system_update,
                  size: 56,
                  color: ArenaColors.bone,
                ),
              ),
            ],
          ),
        ),
      );
}
