import 'dart:io';

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/promo_banner.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/data/repositories/promo_banner_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_totp_gate.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

typedef _InternalPage = ({String label, String route});

/// Super-admin · Espace publicitaire (desktop) — gestion de la bannière
/// promo affichée sur la home utilisateur.
///
/// Équivalent Fluent UI de l'écran mobile SuperAdminPromoBanner.
/// Utilise file_picker pour la sélection d'image côté Windows.
class DesktopPromoBannerPage extends ConsumerStatefulWidget {
  const DesktopPromoBannerPage({super.key});

  @override
  ConsumerState<DesktopPromoBannerPage> createState() =>
      _DesktopPromoBannerPageState();
}

class _DesktopPromoBannerPageState
    extends ConsumerState<DesktopPromoBannerPage> {
  static const List<_InternalPage> _internalPages = [
    (label: 'Streams en direct', route: '/streams'),
    (label: 'Notifications', route: '/notifications'),
    (label: 'Messagerie', route: '/messages'),
    (label: 'Amis', route: '/friends'),
    (label: 'Paramètres', route: '/settings'),
    (label: 'Historique des paiements', route: '/payments/history'),
  ];

  final _webCtrl = TextEditingController();
  final _whatsappCtrl = TextEditingController();

  PromoRedirectType _type = PromoRedirectType.internalPage;
  String _selectedRoute = _internalPages.first.route;

  File? _pickedFile;
  String? _uploadedImageUrl;
  bool _uploadingImage = false;
  bool _saving = false;

  @override
  void dispose() {
    _webCtrl.dispose();
    _whatsappCtrl.dispose();
    super.dispose();
  }

  String get _target => switch (_type) {
        PromoRedirectType.internalPage => _selectedRoute,
        PromoRedirectType.webLink => _webCtrl.text.trim(),
        PromoRedirectType.whatsapp => _whatsappCtrl.text.trim(),
      };

  bool get _canSave {
    if (_saving || _uploadingImage) return false;
    if (_uploadedImageUrl == null) return false;
    return _target.isNotEmpty;
  }

  Future<void> _pickAndUploadImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.first;
    if (picked.path == null) return;
    final file = File(picked.path!);
    setState(() {
      _pickedFile = file;
      _uploadingImage = true;
      _uploadedImageUrl = null;
    });
    try {
      final client = ref.read(supabaseClientProvider);
      final ext = (picked.extension ?? 'jpg').toLowerCase();
      final mime = switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'gif' => 'image/gif',
        _ => 'image/jpeg',
      };
      final path =
          'promo_banner/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await client.storage.from('notification_images').upload(
            path,
            file,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );
      final url =
          client.storage.from('notification_images').getPublicUrl(path);
      if (!mounted) return;
      setState(() {
        _uploadingImage = false;
        _uploadedImageUrl = url;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadingImage = false;
        _pickedFile = null;
      });
      if (mounted) {
        await _showResult(
          context,
          'Upload image échoué : ${arenaErrorMessage(e)}',
          isError: true,
        );
      }
    }
  }

  Future<void> _publish() async {
    if (!_canSave) return;
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Publier une bannière publicitaire sur la home',
    );
    if (!totpOk || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(promoBannerRepositoryProvider).saveActive(
            imageUrl: _uploadedImageUrl!,
            redirectType: _type,
            redirectTarget: _target,
            updatedBy: adminId,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: 'promo_banner_published',
        targetType: 'promo_banner',
        targetId: null,
        afterState: {
          'redirect_type': _type.wire,
          'redirect_target': _target,
        },
      );
      ref.invalidate(currentPromoBannerProvider);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _pickedFile = null;
        _uploadedImageUrl = null;
        _webCtrl.clear();
        _whatsappCtrl.clear();
      });
      await _showResult(context, 'Bannière publiée sur la home.', isError: false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _removeCurrent() async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Retirer la bannière ?'),
        content: const Text(
          'La bannière sera retirée de la home utilisateur. '
          'Elle restera dans la base pour consultation.',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    final totpOk = await showDesktopTotpGate(
      context,
      ref,
      reason: 'Retirer la bannière publicitaire de la home',
    );
    if (!totpOk || !mounted) return;

    setState(() => _saving = true);
    try {
      await ref.read(promoBannerRepositoryProvider).deactivate();
      await ref.read(adminAuditLogRepositoryProvider).record(
            adminId: adminId,
            action: 'promo_banner_removed',
            targetType: 'promo_banner',
            targetId: null,
            afterState: {},
          );
      ref.invalidate(currentPromoBannerProvider);
      if (!mounted) return;
      setState(() => _saving = false);
      await _showResult(context, 'Bannière retirée de la home.', isError: false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentAsync = ref.watch(currentPromoBannerProvider);

    return DeskPage(
      title: 'ESPACE PUBLICITAIRE',
      child: SingleChildScrollView(
        padding: kDeskListPadding,
        child: DeskSplit(
          leftFlex: 4,
          rightFlex: 3,
          // ─── Bannière actuelle ───────────────────────────────────
          left: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ArenaSectionTitle(
                'BANNIÈRE ACTUELLE',
                color: ArenaColors.statusOk,
              ),
              const SizedBox(height: ArenaSpacing.md),
              currentAsync.when(
                loading: () => const Center(child: ProgressRing()),
                error: (e, _) => InfoBar(
                  title: const Text('Erreur'),
                  content: Text('$e'),
                  severity: InfoBarSeverity.error,
                ),
                data: (banner) => _CurrentBannerCard(
                  banner: banner,
                  saving: _saving,
                  onRemove: _saving ? null : _removeCurrent,
                ),
              ),
            ],
          ),
          // ─── Nouvelle bannière ───────────────────────────────────
          right: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const ArenaSectionTitle(
                'NOUVELLE BANNIÈRE',
                color: ArenaColors.neonRed,
              ),
              const SizedBox(height: ArenaSpacing.md),

              // Image
              _ImagePickerCard(
                pickedFile: _pickedFile,
                uploadedUrl: _uploadedImageUrl,
                uploading: _uploadingImage,
                onPick: _uploadingImage ? null : _pickAndUploadImage,
                onClear: _uploadingImage
                    ? null
                    : () => setState(() {
                          _pickedFile = null;
                          _uploadedImageUrl = null;
                        }),
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Text(
                'Image (PNG / JPG / WebP — format 16:9 conseillé)',
                style: deskMuted,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: ArenaSpacing.lg),

              // Type de redirection
              InfoLabel(
                label: 'Redirection au clic',
                child: ComboBox<PromoRedirectType>(
                  value: _type,
                  isExpanded: true,
                  items: const [
                    ComboBoxItem(
                      value: PromoRedirectType.internalPage,
                      child: Text("Page interne de l'app"),
                    ),
                    ComboBoxItem(
                      value: PromoRedirectType.webLink,
                      child: Text('Lien web externe'),
                    ),
                    ComboBoxItem(
                      value: PromoRedirectType.whatsapp,
                      child: Text('WhatsApp'),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (v) => v == null ? null : setState(() => _type = v),
                ),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              _targetField(),
              const SizedBox(height: ArenaSpacing.xl),
              DeskButton(
                label: 'Publier la bannière',
                icon: FluentIcons.rocket,
                color: ArenaColors.signalBlue,
                large: true,
                expand: true,
                loading: _saving,
                onPressed: _canSave ? _publish : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetField() {
    switch (_type) {
      case PromoRedirectType.internalPage:
        return InfoLabel(
          label: 'Page cible',
          child: ComboBox<String>(
            value: _selectedRoute,
            isExpanded: true,
            items: [
              for (final p in _internalPages)
                ComboBoxItem(value: p.route, child: Text(p.label)),
            ],
            onChanged: _saving
                ? null
                : (v) => v == null ? null : setState(() => _selectedRoute = v),
          ),
        );
      case PromoRedirectType.webLink:
        return InfoLabel(
          label: 'URL web',
          child: TextBox(
            padding: kDesktopFieldPadding,
            decoration: kDesktopFieldDecoration,
            foregroundDecoration: kDesktopFieldBorder,
            controller: _webCtrl,
            placeholder: 'https://exemple.com/promo',
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
          ),
        );
      case PromoRedirectType.whatsapp:
        return InfoLabel(
          label: 'Numéro WhatsApp',
          child: TextBox(
            padding: kDesktopFieldPadding,
            decoration: kDesktopFieldDecoration,
            foregroundDecoration: kDesktopFieldBorder,
            controller: _whatsappCtrl,
            placeholder: 'Ex. +237 6XX XX XX XX',
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
          ),
        );
    }
  }
}



class _CurrentBannerCard extends StatelessWidget {
  const _CurrentBannerCard({
    required this.banner,
    required this.saving,
    required this.onRemove,
  });

  final PromoBanner? banner;
  final bool saving;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    if (banner == null || !banner!.isActive) {
      return const DesktopUltraCard(
        child: DeskEmpty(
          icon: FluentIcons.photo2,
          message:
              'Aucune bannière active — la section pub est masquée sur la home.',
        ),
      );
    }

    final b = banner!;
    final typeLabel = switch (b.redirectType) {
      PromoRedirectType.internalPage => 'Page interne',
      PromoRedirectType.webLink => 'Lien web',
      PromoRedirectType.whatsapp => 'WhatsApp',
    };
    return DesktopUltraCard(
      accent: ArenaColors.statusOk,
      glow: true,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: b.imageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(
                    color: ArenaColors.carbon2,
                    alignment: Alignment.center,
                    child: const Icon(
                      FluentIcons.photo_error,
                      color: ArenaColors.silver,
                      size: 32,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 18,
                left: 18,
                child: DeskBadge(
                  'Active  ·  $typeLabel',
                  color: ArenaColors.statusOk,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(ArenaSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: Text(b.redirectTarget, style: ArenaText.mono),
                ),
                const SizedBox(width: ArenaSpacing.md),
                DeskButton(
                  label: 'Retirer de la home',
                  loading: saving,
                  onPressed: onRemove,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImagePickerCard extends StatelessWidget {
  const _ImagePickerCard({
    required this.pickedFile,
    required this.uploadedUrl,
    required this.uploading,
    required this.onPick,
    required this.onClear,
  });

  final File? pickedFile;
  final String? uploadedUrl;
  final bool uploading;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    if (pickedFile == null) {
      return DeskDropZone(
        label: 'Sélectionner une image…',
        height: 170,
        onPressed: onPick,
      );
    }

    return DesktopUltraCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(ArenaRadius.sm),
            child: Image.file(pickedFile!, height: 120, fit: BoxFit.cover),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                uploading
                    ? FluentIcons.upload
                    : (uploadedUrl != null
                        ? FluentIcons.check_mark
                        : FluentIcons.error),
                color: uploading
                    ? ArenaColors.silver
                    : (uploadedUrl != null
                        ? ArenaColors.statusOk
                        : ArenaColors.neonRed),
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  uploading
                      ? 'Upload en cours…'
                      : (uploadedUrl != null
                          ? 'Image prête'
                          : "Échec d'upload"),
                  style: deskMuted,
                ),
              ),
              DeskButton(
                label: 'Retirer',
                solid: false,
                onPressed: uploading ? null : onClear,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}
