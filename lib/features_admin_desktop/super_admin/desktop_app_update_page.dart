import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran super-admin desktop : publie la config de MAJ in-app
/// (`app_release_config`). Équivalent Fluent de SuperAdminAppUpdate.
class DesktopAppUpdatePage extends ConsumerStatefulWidget {
  const DesktopAppUpdatePage({super.key});

  @override
  ConsumerState<DesktopAppUpdatePage> createState() =>
      _DesktopAppUpdatePageState();
}

class _DesktopAppUpdatePageState extends ConsumerState<DesktopAppUpdatePage> {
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
  String? _success;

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
      _error = '$e';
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
      _success = null;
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
      if (mounted) setState(() => _success = 'Config publiée.');
    } catch (e) {
      if (mounted) setState(() => _error = 'Échec : $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: 'MISE À JOUR APP',
      child: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: kDeskListPadding,
              children: [
                Text(
                  'Publie la dernière version proposée aux utilisateurs '
                  '(distribution APK hors Play Store).',
                  style: deskMuted,
                ),
                const SizedBox(height: ArenaSpacing.xl),
                DeskSplit(
                  leftFlex: 3,
                  rightFlex: 4,
                  left: _versionCard(),
                  right: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: _field(
                              'Version publiée (ex 1.1.0)',
                              _version,
                              '1.1.0',
                            ),
                          ),
                          const SizedBox(width: ArenaSpacing.md),
                          Expanded(
                            child: _field(
                              'Build (versionCode)',
                              _build,
                              '11',
                            ),
                          ),
                        ],
                      ),
                      _field(
                        "URL de l'APK",
                        _apkUrl,
                        'https://arena237.com/downloads/arena-android-universel.apk',
                      ),
                      _field(
                        "Empreinte SHA-256 de l'APK universel",
                        _apkSha,
                        'certutil -hashfile arena.apk SHA256',
                      ),
                      _field(
                        'Empreinte APK « moderne » (64 bits)',
                        _apkShaModerne,
                        'scripts/release_android.sh l’affiche',
                      ),
                      _field(
                        'Empreinte APK « ancien » (32 bits)',
                        _apkShaAncien,
                        'scripts/release_android.sh l’affiche',
                      ),
                      _field(
                        'Notes de version',
                        _changelog,
                        'Nouveautés…',
                        minLines: 4,
                        maxLines: 6,
                      ),
                      _mandatoryCard(),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        InfoBar(
                          title: const Text('Erreur'),
                          content: Text(_error!),
                          severity: InfoBarSeverity.error,
                        ),
                      ],
                      if (_success != null) ...[
                        const SizedBox(height: 12),
                        InfoBar(
                          title: const Text('OK'),
                          content: Text(_success!),
                          severity: InfoBarSeverity.success,
                        ),
                      ],
                      const SizedBox(height: ArenaSpacing.lg),
                      DeskButton(
                        label: _saving ? 'Publication…' : 'Publier',
                        icon: FluentIcons.rocket,
                        color: ArenaColors.signalBlue,
                        large: true,
                        expand: true,
                        onPressed: _saving ? null : _save,
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// Aperçu de la version saisie, en très grand.
  Widget _versionCard() {
    const accent = ArenaColors.signalBlue;
    return DesktopUltraCard(
      accent: accent,
      child: SizedBox(
        height: 400,
        width: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 240,
              height: 240,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: 0.35)),
              ),
              child: Container(
                width: 172,
                height: 172,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: accent.withValues(alpha: 0.7)),
                ),
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    gradient: ArenaUltra.button(accent),
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: ArenaUltra.glow(accent),
                  ),
                  child: const Icon(
                    FluentIcons.cell_phone,
                    size: 52,
                    color: ArenaColors.bone,
                  ),
                ),
              ),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _version,
              builder: (_, v, __) => ArenaChromeText(
                v.text.trim().isEmpty ? '—' : v.text.trim(),
                style: ArenaText.display.copyWith(fontSize: 104),
                textAlign: TextAlign.center,
                fit: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mandatoryCard() {
    return DesktopUltraCard(
      accent: _mandatory ? ArenaColors.neonRed : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ToggleSwitch(
            checked: _mandatory,
            onChanged: (v) => setState(() => _mandatory = v),
            content: Text(
              'Mise à jour obligatoire',
              style: ArenaText.section.copyWith(fontSize: 24),
            ),
          ),
          if (_mandatory) ...[
            const SizedBox(height: ArenaSpacing.md),
            _field(
              'Version minimale supportée (ex 1.0.5)',
              _minSupported,
              '1.0.5',
              gap: 0,
            ),
          ],
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController ctrl,
    String placeholder, {
    int minLines = 1,
    int maxLines = 1,
    double gap = ArenaSpacing.lg,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: InfoLabel(
        label: label,
        labelStyle: deskMuted,
        child: TextBox(
          padding: kDesktopFieldPadding,
          decoration: kDesktopFieldDecoration,
          foregroundDecoration: kDesktopFieldBorder,
          controller: ctrl,
          placeholder: placeholder,
          maxLines: maxLines,
          minLines: minLines,
        ),
      ),
    );
  }
}
