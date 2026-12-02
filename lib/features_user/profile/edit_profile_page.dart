import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_shared/avatar_palette.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

/// Lets the player tweak their public-ish profile bits (PHASE 9.1).
///
/// Editable: `username`, `avatar_color`, `country_code`, `whatsapp_number`.
/// Email + password changes live behind `SettingsPage` since they go
/// through Supabase auth rather than a `profiles` UPDATE. La liste pays
/// + indicatifs vient du module partagé `core/utils/supported_countries`.
class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _whatsappCtrl;
  late String _avatarColor;
  late String _countryCode;
  bool _saving = false;
  String? _error;

  final ImagePicker _picker = ImagePicker();
  bool _avatarBusy = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(currentProfileProvider).valueOrNull;
    _usernameCtrl = TextEditingController(text: profile?.username ?? '');
    _avatarColor = profile?.avatarColor ?? AvatarPalette.colors.first;
    _countryCode = profile?.countryCode ?? 'CM';
    final inList = kSupportedCountries.any((c) => c.code == _countryCode);
    if (!inList) _countryCode = 'CM';
    _whatsappCtrl = TextEditingController(
      text: stripDialCode(profile?.whatsappNumber, _countryCode),
    );
    _whatsappCtrl.addListener(_onWhatsappChanged);
  }

  void _onWhatsappChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _whatsappCtrl
      ..removeListener(_onWhatsappChanged)
      ..dispose();
    _usernameCtrl.dispose();
    super.dispose();
  }

  bool get _isWhatsappValid =>
      _whatsappCtrl.text.isEmpty || isLocalPhoneValid(_whatsappCtrl.text);

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_isWhatsappValid) {
      setState(() => _error = l10n.editProfileWhatsappInvalidError);
      return;
    }
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final patch = <String, dynamic>{
        'username': _usernameCtrl.text.trim(),
        'avatar_color': _avatarColor,
        'country_code': _countryCode,
      };
      // Seuls les utilisateurs qui veulent vraiment fixer leur WhatsApp
      // écrivent la colonne — on ne l'écrase pas avec une chaîne vide.
      if (_whatsappCtrl.text.trim().isNotEmpty) {
        patch['whatsapp_number'] = buildE164Phone(
          countryCode: _countryCode,
          local: _whatsappCtrl.text,
        );
      }
      await ref.read(profileRepositoryProvider).update(profile.id, patch);
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.editProfileUpdatedSnack)),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _saving = false;
        });
      }
    }
  }

  /// Bottom sheet de choix de source (galerie / caméra / retirer).
  Future<void> _openAvatarSheet() async {
    final l10n = AppLocalizations.of(context);
    final profile = ref.read(currentProfileProvider).valueOrNull;
    final hasPhoto =
        profile?.avatarUrl != null && profile!.avatarUrl!.isNotEmpty;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(
                Icons.photo_library_outlined,
                color: ArenaColors.signalBlue,
              ),
              title: Text(
                l10n.editProfileAvatarFromGallery,
                style: ArenaText.body,
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _changeAvatar(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.photo_camera_outlined,
                color: ArenaColors.signalBlue,
              ),
              title: Text(
                l10n.editProfileAvatarFromCamera,
                style: ArenaText.body,
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _changeAvatar(ImageSource.camera);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: ArenaColors.danger,
                ),
                title: Text(
                  l10n.editProfileAvatarRemove,
                  style: ArenaText.body.copyWith(color: ArenaColors.danger),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _removeAvatar();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _changeAvatar(ImageSource source) async {
    final l10n = AppLocalizations.of(context);
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      setState(() => _avatarBusy = true);
      final ext = _avatarExt(picked);
      await ref.read(profileRepositoryProvider).uploadAvatar(
            profileId: profile.id,
            filePath: picked.path,
            fileExt: ext,
            contentType: _contentType(ext),
          );
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.editProfileAvatarUpdatedSnack)),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _removeAvatar() async {
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (profile == null) return;
    setState(() => _avatarBusy = true);
    try {
      await ref.read(profileRepositoryProvider).removeAvatar(profile.id);
      ref.invalidate(currentProfileProvider);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  String _avatarExt(XFile f) {
    final name = f.name.toLowerCase();
    if (name.endsWith('.png')) return 'png';
    if (name.endsWith('.webp')) return 'webp';
    return 'jpg';
  }

  String _contentType(String ext) => switch (ext) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final avatarColor = AvatarPalette.colorFromHex(_avatarColor);
    final photoUrl = profile?.avatarUrl;

    return Scaffold(
      appBar: ArenaAppBar(
        title: l10n.editProfileAppBarTitle,
        actions: [
          UltraBarButton(
            icon: Icons.check,
            tooltip: l10n.editProfileSaveTooltip,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                // Aperçu géant : reflète en direct la couleur choisie plus bas.
                _AvatarStage(
                  color: avatarColor,
                  name: profile?.username ?? '',
                  photoUrl: photoUrl,
                  busy: _avatarBusy,
                  label: l10n.editProfileAvatarChangeHint,
                  onTap: _avatarBusy ? null : _openAvatarSheet,
                ),
                const SizedBox(height: ArenaSpacing.xl),
                _Caption(l10n.editProfileUsernameCaption),
                const SizedBox(height: ArenaSpacing.xs),
                ArenaTextField(
                  controller: _usernameCtrl,
                  maxLength: 20,
                  textInputAction: TextInputAction.next,
                  validator: (v) {
                    final value = v?.trim() ?? '';
                    if (value.length < 3) {
                      return l10n.editProfileUsernameMinError;
                    }
                    if (value.length > 20) {
                      return l10n.editProfileUsernameMaxError;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: ArenaSpacing.lg),
                _Caption(l10n.editProfileCountryCaption),
                const SizedBox(height: ArenaSpacing.xs),
                InputDecorator(
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: ArenaSpacing.lg,
                      vertical: 2,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _countryCode,
                      isExpanded: true,
                      dropdownColor: ArenaColors.surface,
                      style: ArenaTypography.bodyLarge,
                      items: [
                        for (final c in kSupportedCountries)
                          DropdownMenuItem(
                            value: c.code,
                            child: Text('${c.flag}  ${c.name}'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _countryCode = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: ArenaSpacing.lg),
                _Caption(l10n.editProfileAvatarColorCaption),
                const SizedBox(height: ArenaSpacing.xs),
                _ColorPicker(
                  selected: _avatarColor,
                  onChanged: (v) => setState(() => _avatarColor = v),
                ),
                const SizedBox(height: ArenaSpacing.lg),
                _Caption(l10n.editProfileWhatsappCaption(dialCodeFor(_countryCode))),
                const SizedBox(height: ArenaSpacing.xs),
                ArenaTextField(
                  hint: l10n.editProfileWhatsappHint,
                  helper: l10n.editProfileWhatsappHelper(dialCodeFor(_countryCode)),
                  controller: _whatsappCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d\s]')),
                  ],
                  errorText:
                      _isWhatsappValid ? null : l10n.editProfileWhatsappInvalidErrorText,
                ),
                if (_error != null) ...[
                  const SizedBox(height: ArenaSpacing.md),
                  ArenaNotice(
                    color: ArenaColors.danger,
                    icon: Icons.error_outline,
                    message: _error,
                  ),
                ],
                const SizedBox(height: ArenaSpacing.xl),
                ArenaButton(
                  label: l10n.editProfileSaveButton,
                  isLoading: _saving,
                  size: ArenaButtonSize.large,
                  fullWidth: true,
                  onPressed: _saving ? null : _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Scène de l'avatar : photo plein cadre (ou disque géant), bouton photo.
class _AvatarStage extends StatelessWidget {
  const _AvatarStage({
    required this.color,
    required this.name,
    required this.photoUrl,
    required this.busy,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final String name;
  final String? photoUrl;
  final bool busy;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ArenaSurface(
        accent: color,
        glow: true,
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          children: [
            GestureDetector(
              onTap: onTap,
              child: UltraDisc(
                color: color,
                name: name,
                photoUrl: photoUrl,
                size: 148,
                child: busy
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : null,
              ),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            ArenaButton(
              label: label,
              icon: Icons.camera_alt,
              variant: ArenaButtonVariant.secondary,
              fullWidth: true,
              onPressed: onTap,
            ),
          ],
        ),
      );
}

/// Libellé au-dessus de chaque champ.
class _Caption extends StatelessWidget {
  const _Caption(this.label);

  final String label;

  @override
  Widget build(BuildContext context) =>
      Text(label, style: ArenaTypography.labelMedium);
}

class _ColorPicker extends StatelessWidget {
  const _ColorPicker({required this.selected, required this.onChanged});

  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        for (final hex in AvatarPalette.colors)
          GestureDetector(
            onTap: () => onChanged(hex),
            child: UltraDisc(
              color: AvatarPalette.colorFromHex(hex),
              size: 46,
              child: hex == selected
                  ? Icon(
                      Icons.check,
                      color: UltraDisc.on(AvatarPalette.colorFromHex(hex)),
                      size: 24,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
      ],
    );
  }
}
