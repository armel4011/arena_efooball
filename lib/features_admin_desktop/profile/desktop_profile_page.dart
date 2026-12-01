import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_admin/auth_admin/admin_auth_providers.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Profil de l'admin connecté — édition (pseudo / pays), gestion de la
/// double authentification (réinitialisation) et déconnexion.
class DesktopProfilePage extends ConsumerStatefulWidget {
  const DesktopProfilePage({super.key});

  @override
  ConsumerState<DesktopProfilePage> createState() => _DesktopProfilePageState();
}

class _DesktopProfilePageState extends ConsumerState<DesktopProfilePage> {
  final _usernameCtrl = TextEditingController();
  String? _countryCode;
  bool _editing = false;
  bool _saving = false;
  String? _error;

  // Aligné sur les pays supportés ailleurs dans l'admin (filtres audience).
  static const _countryOptions = <(String, String)>[
    ('CM', '🇨🇲 Cameroun'),
    ('SN', '🇸🇳 Sénégal'),
    ('CI', "🇨🇮 Côte d'Ivoire"),
    ('BF', '🇧🇫 Burkina Faso'),
  ];

  @override
  void dispose() {
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _startEditing(Profile profile) {
    setState(() {
      _editing = true;
      _error = null;
      _usernameCtrl.text = profile.username;
      _countryCode = profile.countryCode.isEmpty ? null : profile.countryCode;
    });
  }

  void _cancelEditing() {
    setState(() {
      _editing = false;
      _error = null;
    });
  }

  Future<void> _save(Profile profile) async {
    final username = _usernameCtrl.text.trim();
    if (username.length < 3) {
      setState(() => _error = 'Le pseudo doit faire au moins 3 caractères.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update(profile.id, {
        'username': username,
        if (_countryCode != null) 'country_code': _countryCode,
      });
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _editing = false;
      });
      await displayInfoBar(
        context,
        builder: (ctx, close) => InfoBar(
          title: const Text('Profil mis à jour'),
          severity: InfoBarSeverity.success,
          onClose: close,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = arenaErrorMessage(e);
      });
    }
  }

  /// Réinitialise la 2FA : demande un code courant, appelle `reset-totp`,
  /// puis invalide le profil → le router redirige vers `/totp/setup`.
  Future<void> _resetTotp() async {
    final codeCtrl = TextEditingController();
    var submitting = false;
    String? dialogError;

    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => ContentDialog(
          style: deskDialogStyle,
          title: const Text('Réinitialiser la double authentification'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Saisissez votre code actuel (6 chiffres) ou un code de '
                'secours pour confirmer. Vous devrez ensuite reconfigurer '
                'une nouvelle application d’authentification.',
              ),
              const SizedBox(height: 12),
              TextBox(
                padding: kDesktopFieldPadding,
                decoration: kDesktopFieldDecoration,
                foregroundDecoration: kDesktopFieldBorder,
                controller: codeCtrl,
                placeholder: '123456 ou XXXX-XXXX',
                autofocus: true,
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(
                  dialogError!,
                  style: const TextStyle(color: ArenaColors.neonRed),
                ),
              ],
            ],
          ),
          actions: [
            Button(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final code = codeCtrl.text.trim();
                      if (code.isEmpty) {
                        setDialogState(() => dialogError = 'Code requis.');
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        dialogError = null;
                      });
                      try {
                        await ref
                            .read(adminAuthRepositoryProvider)
                            .resetTotp(code);
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          dialogError = arenaErrorMessage(e);
                        });
                      }
                    },
              child: submitting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : const Text('Réinitialiser'),
            ),
          ],
        ),
      ),
    );
    codeCtrl.dispose();

    if (done == true && mounted) {
      // totp_enabled est repassé à false côté serveur : invalider le profil
      // déclenche la redirection router vers l'écran d'enrôlement.
      ref.invalidate(currentProfileProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);

    return DeskPage(
      title: 'MON PROFIL',
      actions: [
        // Même condition que le contenu : visible une fois le profil chargé.
        if (profileAsync.valueOrNull != null)
          DeskButton(
            label: 'Se déconnecter',
            icon: FluentIcons.sign_out,
            solid: false,
            onPressed: () async {
              await ref.read(signOutProvider)();
            },
          ),
      ],
      child: profileAsync.when(
        loading: () => const Center(child: ProgressRing()),
        error: (e, _) => Center(child: Text('Erreur : $e')),
        data: (profile) {
          if (profile == null) {
            return const Center(child: Text('Profil introuvable.'));
          }
          return SingleChildScrollView(
            padding: kDeskListPadding,
            child: DeskSplit(
              leftFlex: 3,
              rightFlex: 4,
              left: _buildIdentity(profile),
              right: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_editing)
                    DesktopUltraCard(child: _buildEditForm(profile))
                  else
                    _buildReadOnly(profile),
                  const SizedBox(height: ArenaSpacing.xxl),
                  _buildSecurityCard(profile),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _roleLabel(Profile profile) =>
      profile.isSuperAdmin ? 'Super administrateur' : 'Administrateur';

  Widget _buildIdentity(Profile profile) {
    const accent = ArenaColors.neonRed;
    return DesktopUltraCard(
      accent: accent,
      glow: true,
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(child: ArenaOrb(asset: ArenaVisuals.shield, size: 230)),
          const SizedBox(height: ArenaSpacing.lg),
          Row(
            children: [
              DesktopAvatar(name: profile.username, color: accent, size: 64),
              const SizedBox(width: ArenaSpacing.lg),
              Flexible(
                child: DeskBadge(
                  _roleLabel(profile).toUpperCase(),
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          DeskTitle(profile.username, size: 56, maxLines: 2),
        ],
      ),
    );
  }

  Widget _buildReadOnly(Profile profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DeskFacts(
          [
            ('Pseudo', profile.username),
            ('Email', profile.email ?? '—'),
            ('Rôle', _roleLabel(profile)),
            ('Pays', _countryLabel(profile.countryCode)),
          ],
          mono: false,
        ),
        const SizedBox(height: ArenaSpacing.lg),
        DeskButton(
          label: 'Modifier',
          icon: FluentIcons.edit,
          large: true,
          onPressed: () => _startEditing(profile),
        ),
      ],
    );
  }

  Widget _buildEditForm(Profile profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoLabel(
          label: 'Pseudo',
          child: TextBox(
            padding: kDesktopFieldPadding,
            decoration: kDesktopFieldDecoration,
            foregroundDecoration: kDesktopFieldBorder,
            controller: _usernameCtrl,
            placeholder: 'Pseudo affiché',
          ),
        ),
        const SizedBox(height: 12),
        InfoLabel(
          label: 'Pays',
          child: ComboBox<String?>(
            value: _countryCode,
            isExpanded: true,
            placeholder: const Text('Sélectionner'),
            items: [
              for (final (id, label) in _countryOptions)
                ComboBoxItem(value: id, child: Text(label)),
            ],
            onChanged: (v) => setState(() => _countryCode = v),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          InfoBar(
            title: const Text('Échec'),
            content: Text(_error!),
            severity: InfoBarSeverity.error,
            onClose: () => setState(() => _error = null),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: ArenaSpacing.md,
          runSpacing: ArenaSpacing.sm,
          children: [
            DeskButton(
              label: 'Enregistrer',
              large: true,
              loading: _saving,
              onPressed: _saving ? null : () => _save(profile),
            ),
            DeskButton(
              label: 'Annuler',
              large: true,
              solid: false,
              onPressed: _saving ? null : _cancelEditing,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSecurityCard(Profile profile) {
    final on = profile.totpEnabled;
    final color = on ? ArenaColors.statusOk : ArenaColors.statusWarn;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ArenaSectionTitle('Sécurité', color: ArenaColors.neonRed),
        const SizedBox(height: ArenaSpacing.md),
        DesktopUltraCard(
          accent: color,
          child: Row(
            children: [
              ArenaIconTile(icon: FluentIcons.shield, color: color, size: 54),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Double authentification',
                      style: ArenaText.h3.copyWith(fontSize: 15),
                    ),
                    DeskTitle(
                      on ? 'Activée ✓' : 'Inactive',
                      size: 24,
                      color: color,
                    ),
                  ],
                ),
              ),
              if (on) ...[
                const SizedBox(width: ArenaSpacing.md),
                Flexible(
                  child: DeskButton(
                    label: 'Réinitialiser la 2FA',
                    icon: FluentIcons.reset,
                    solid: false,
                    onPressed: _resetTotp,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _countryLabel(String code) {
    for (final (id, label) in _countryOptions) {
      if (id == code) return label;
    }
    return code.isEmpty ? '—' : code;
  }
}
