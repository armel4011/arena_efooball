import 'dart:io';

import 'package:arena/core/services/resumable_download.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/safe_url.dart';
import 'package:arena/data/repositories/app_update_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

/// Dialog « Mise à jour disponible » (distribution APK hors Play Store).
///
/// Action « Mettre à jour » : tente un téléchargement + installation
/// in-app (permission REQUEST_INSTALL_PACKAGES → [ResumableDownloader],
/// qui reprend après une coupure → open_filex qui lance l'installateur
/// système). En cas de refus de permission ou
/// d'échec, repli automatique sur l'ouverture de l'URL de l'APK dans le
/// navigateur. Non bloquant par défaut (bouton « Plus tard ») ; bloquant
/// si `status.mandatory`.
class UpdateAvailableDialog extends StatefulWidget {
  const UpdateAvailableDialog({required this.status, super.key});

  final UpdateStatus status;

  static Future<void> show(BuildContext context, UpdateStatus status) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !status.mandatory,
      builder: (_) => UpdateAvailableDialog(status: status),
    );
  }

  @override
  State<UpdateAvailableDialog> createState() => _UpdateAvailableDialogState();
}

class _UpdateAvailableDialogState extends State<UpdateAvailableDialog> {
  bool _busy = false;
  bool _retrying = false;
  double? _progress;

  Future<void> _update() async {
    if (_busy) return;
    setState(() => _busy = true);
    final apk = widget.status.apk;
    final apkUrl = apk.url;
    if (!isTrustedApkUrl(apkUrl)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).updateFailed)),
      );
      setState(() => _busy = false);
      return;
    }
    final expectedSha = apk.sha256;
    try {
      // Sans empreinte publiée, rien ne prouve que le fichier est le bon :
      // pas d'installation in-app, le navigateur prend le relais.
      if (expectedSha == null || expectedSha.isEmpty) {
        await _openInBrowser(apkUrl);
        return;
      }
      // 1. Permission « installer des applis inconnues » (Android 8+).
      final status = await Permission.requestInstallPackages.request();
      if (!status.isGranted) {
        await _openInBrowser(apkUrl);
        return;
      }
      // 2. Téléchargement de l'APK dans le dossier temporaire.
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/arena-update.apk';
      await ResumableDownloader().download(
        apkUrl,
        path,
        onProgress: (received, total) {
          if (total > 0 && mounted) {
            setState(() {
              _progress = received / total;
              _retrying = false;
            });
          }
        },
        onRetry: (_) {
          if (mounted) setState(() => _retrying = true);
        },
      );
      // 3. Le fichier doit avoir exactement l'empreinte publiée.
      final file = File(path);
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != expectedSha) {
        await ResumableDownloader.discard(path);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).updateIntegrityFailed),
            ),
          );
        }
        return;
      }
      // 4. Lance l'installateur système.
      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done) {
        await _openInBrowser(apkUrl);
      } else if (mounted && !widget.status.mandatory) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      await _openInBrowser(apkUrl);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _retrying = false;
        });
      }
    }
  }

  /// Repli : ouvre l'URL de l'APK dans le navigateur (download manager).
  Future<void> _openInBrowser(String apkUrl) async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final uri = safeExternalUri(apkUrl);
    final ok = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.updateFailed)));
    } else if (!widget.status.mandatory) {
      // Obligatoire : le dialogue reste, l'app reste inutilisable tant que
      // la nouvelle version n'est pas installée.
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cfg = widget.status.config;
    final changelog = cfg.changelog?.trim();

    // Obligatoire : ni Retour ni toucher hors du dialogue ne le ferment.
    // Pendant le téléchargement non plus : la progression resterait cachée.
    return PopScope(
      canPop: !widget.status.mandatory && !_busy,
      child: _buildDialog(context, l10n, cfg, changelog),
    );
  }

  Widget _buildDialog(
    BuildContext context,
    AppLocalizations l10n,
    AppReleaseConfig cfg,
    String? changelog,
  ) {
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.updateTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.updateMessage(cfg.latestVersion),
            style: ArenaTypography.bodyMedium,
          ),
          if (changelog != null && changelog.isNotEmpty) ...[
            const SizedBox(height: ArenaSpacing.md),
            ArenaSurface(
              padding: const EdgeInsets.all(ArenaSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ArenaSectionTitle(l10n.updateChangelogLabel),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(changelog, style: ArenaText.body),
                ],
              ),
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: ArenaSpacing.lg),
            LinearProgressIndicator(
              value: _progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(ArenaRadius.round),
              backgroundColor: ArenaColors.void_,
            ),
            const SizedBox(height: 6),
            Text(
              _retrying
                  ? l10n.updateResuming
                  : _progress == null
                      ? l10n.updateDownloading
                      : '${l10n.updateDownloading} ${(_progress! * 100).round()}%',
              style: ArenaText.monoSmall,
            ),
          ],
        ],
      ),
      actions: [
        if (!widget.status.mandatory)
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.updateLater),
          ),
        ArenaButton(
          label: l10n.updateNow,
          onPressed: _busy ? null : _update,
          isLoading: _busy,
        ),
      ],
    );
  }
}
