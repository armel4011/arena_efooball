import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/data/models/invitation_code.dart';
import 'package:arena/data/models/user_role.dart';
import 'package:arena/data/repositories/admin/admin_invitations_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Super-admin · Invitations (desktop) — liste des codes d'invitation
/// admin + formulaire de génération (rôle, email cible, expiration).
///
/// Réutilise [adminInvitationsProvider] et
/// [adminInvitationsRepositoryProvider] (mêmes providers que le mobile).
class DesktopInvitationsPage extends ConsumerStatefulWidget {
  const DesktopInvitationsPage({super.key});

  @override
  ConsumerState<DesktopInvitationsPage> createState() =>
      _DesktopInvitationsPageState();
}

enum _Expiration { sevenDays, thirtyDays, never }

extension on _Expiration {
  String get label => switch (this) {
        _Expiration.sevenDays => '7 jours',
        _Expiration.thirtyDays => '30 jours',
        _Expiration.never => 'Jamais',
      };

  DateTime? get deadline => switch (this) {
        _Expiration.sevenDays =>
          DateTime.now().toUtc().add(const Duration(days: 7)),
        _Expiration.thirtyDays =>
          DateTime.now().toUtc().add(const Duration(days: 30)),
        _Expiration.never => null,
      };
}

class _DesktopInvitationsPageState
    extends ConsumerState<DesktopInvitationsPage> {
  UserRole _role = UserRole.admin;
  _Expiration _expiration = _Expiration.thirtyDays;
  final _emailController = TextEditingController();

  // VOLET 3 — périmètre facultatif (vide = aucune restriction).
  final Set<String> _countries = <String>{};
  final Set<String> _sections = <String>{};

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final email = _emailController.text.trim();
    try {
      await ref.read(adminInvitationsRepositoryProvider).create(
            generatedBy: adminId,
            role: _role,
            targetEmail: email.isEmpty ? null : email,
            expiresAt: _expiration.deadline,
            allowedCountryCodes:
                _countries.isEmpty ? null : _countries.toList(),
            allowedSections: _sections.isEmpty ? null : _sections.toList(),
          );
      ref.invalidate(adminInvitationsProvider);
      _emailController.clear();
      setState(() {
        _countries.clear();
        _sections.clear();
      });
      if (!mounted) return;
      await _showResult(context, 'Code généré.', isError: false);
    } catch (e) {
      if (!mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final codesAsync = ref.watch(adminInvitationsProvider);

    return DeskPage(
      title: 'INVITATIONS',
      actions: [
        DeskRefresh(onPressed: () => ref.invalidate(adminInvitationsProvider)),
      ],
      child: ListView(
        padding: kDeskListPadding,
        children: [
          DeskSplit(
            leftFlex: 3,
            rightFlex: 4,
            left: _GenerateCard(
              role: _role,
              expiration: _expiration,
              emailController: _emailController,
              selectedCountries: _countries,
              selectedSections: _sections,
              onRoleChanged: (r) => setState(() => _role = r),
              onExpirationChanged: (e) => setState(() => _expiration = e),
              onToggleCountry: (code) => setState(() {
                _countries.contains(code)
                    ? _countries.remove(code)
                    : _countries.add(code);
              }),
              onToggleSection: (key) => setState(() {
                _sections.contains(key)
                    ? _sections.remove(key)
                    : _sections.add(key);
              }),
              onSubmit: _generate,
            ),
            right: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ArenaSectionTitle('CODES', color: _accent),
                const SizedBox(height: ArenaSpacing.md),
                codesAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: ProgressRing()),
                  ),
                  error: (e, _) => InfoBar(
                    title: const Text('Erreur de chargement'),
                    content: Text('$e'),
                    severity: InfoBarSeverity.error,
                  ),
                  data: (list) {
                    if (list.isEmpty) {
                      return const DesktopUltraCard(
                        child: DeskEmpty(
                          icon: FluentIcons.add_friend,
                          message: 'Aucun code généré.',
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final code in list) ...[
                          _CodeCard(code: code),
                          const SizedBox(height: ArenaSpacing.md),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

const Color _accent = ArenaColors.tierGoldWarm;

class _GenerateCard extends StatelessWidget {
  const _GenerateCard({
    required this.role,
    required this.expiration,
    required this.emailController,
    required this.selectedCountries,
    required this.selectedSections,
    required this.onRoleChanged,
    required this.onExpirationChanged,
    required this.onToggleCountry,
    required this.onToggleSection,
    required this.onSubmit,
  });

  final UserRole role;
  final _Expiration expiration;
  final TextEditingController emailController;
  final Set<String> selectedCountries;
  final Set<String> selectedSections;
  final ValueChanged<UserRole> onRoleChanged;
  final ValueChanged<_Expiration> onExpirationChanged;
  final ValueChanged<String> onToggleCountry;
  final ValueChanged<String> onToggleSection;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: ArenaSpacing.xl);
    return DesktopUltraCard(
      accent: _accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DeskTitle('GÉNÉRER UN CODE', size: 38, color: _accent),
          const SizedBox(height: ArenaSpacing.md),
          InfoLabel(
            label: 'Rôle cible',
            child: Wrap(
              spacing: ArenaSpacing.sm,
              runSpacing: ArenaSpacing.sm,
              children: [
                for (final (r, label) in const [
                  (UserRole.admin, 'Admin'),
                  (UserRole.superAdmin, 'Super-admin'),
                ])
                  DeskPill(
                    label: label,
                    selected: role == r,
                    color: _accent,
                    onChanged: (_) => onRoleChanged(r),
                  ),
              ],
            ),
          ),
          gap,
          InfoLabel(
            label: 'Email cible (optionnel)',
            child: TextBox(
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              controller: emailController,
              placeholder: 'laisser vide pour un code libre',
              prefix: const DesktopFieldIcon(FluentIcons.mail),
            ),
          ),
          gap,
          InfoLabel(
            label: 'Expiration',
            child: Wrap(
              spacing: ArenaSpacing.sm,
              runSpacing: ArenaSpacing.sm,
              children: [
                for (final e in _Expiration.values)
                  DeskPill(
                    label: e.label,
                    selected: expiration == e,
                    color: _accent,
                    onChanged: (_) => onExpirationChanged(e),
                  ),
              ],
            ),
          ),
          gap,
          Text(
            'RESTRICTIONS (optionnel)',
            style: ArenaText.section.copyWith(fontSize: 21),
          ),
          const SizedBox(height: 4),
          Text(
            'Limite ce futur admin à certains pays et/ou sections. '
            'Laisse vide pour un accès complet.',
            style: deskMuted,
          ),
          const SizedBox(height: ArenaSpacing.lg),
          InfoLabel(
            label: selectedCountries.isEmpty
                ? 'Pays autorisés · Tous les pays'
                : 'Pays autorisés',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in kSupportedCountries)
                  _ScopeChip(
                    label: '${c.flag} ${c.code}',
                    selected: selectedCountries.contains(c.code),
                    onTap: () => onToggleCountry(c.code),
                  ),
              ],
            ),
          ),
          gap,
          InfoLabel(
            label: selectedSections.isEmpty
                ? 'Sections autorisées · Toutes les sections'
                : 'Sections autorisées',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in kAdminSections)
                  _ScopeChip(
                    label: s.labelFr,
                    selected: selectedSections.contains(s.key),
                    onTap: () => onToggleSection(s.key),
                  ),
              ],
            ),
          ),
          const SizedBox(height: ArenaSpacing.xxl),
          DeskButton(
            label: 'Générer',
            icon: FluentIcons.add,
            color: _accent,
            large: true,
            expand: true,
            onPressed: () async => onSubmit(),
          ),
        ],
      ),
    );
  }
}

/// Puce sélectionnable (pays / section) du périmètre d'invitation (desktop).
class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DeskPill(
      label: label,
      selected: selected,
      color: ArenaColors.signalBlue,
      dense: true,
      onChanged: (_) => onTap(),
    );
  }
}

class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.code});

  final InvitationCode code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUsed = code.isUsed;
    final isActive = code.isActive;
    final accent = isActive
        ? ArenaColors.statusOk
        : isUsed
            ? ArenaColors.silverDim
            : ArenaColors.neonRed;
    final statusLabel = isActive
        ? 'VALIDE'
        : isUsed
            ? 'UTILISÉ'
            : 'EXPIRÉ';
    final expirationLabel = code.expiresAt == null
        ? 'Expire jamais'
        : 'Expire le ${DateFormat('dd/MM/yyyy').format(code.expiresAt!)}';

    final superAdmin = code.role == UserRole.superAdmin;
    return DeskCard(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DeskBadge(
                statusLabel,
                color: isUsed && !isActive ? ArenaColors.silver : accent,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Text(
                  expirationLabel,
                  textAlign: TextAlign.end,
                  style: deskMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              'ARENA-${code.code}',
              style: ArenaText.monoLg.copyWith(fontSize: 25),
            ),
          ),
          const SizedBox(height: ArenaSpacing.md),
          Wrap(
            spacing: ArenaSpacing.xxxl,
            runSpacing: ArenaSpacing.sm,
            children: [
              _kv(
                'Rôle',
                switch (code.role) {
                  UserRole.superAdmin => 'Super-admin',
                  UserRole.collector => 'Collecteur',
                  _ => 'Admin',
                },
                valueColor: superAdmin ? _accent : null,
              ),
              if (code.targetEmail != null) _kv('Cible', code.targetEmail!),
              _kv('Usages', '${code.usesCount}/${code.maxUses}'),
            ],
          ),
          const SizedBox(height: ArenaSpacing.lg),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: ArenaSpacing.sm,
            runSpacing: ArenaSpacing.sm,
            children: [
              if (isActive) ...[
                DeskButton(
                  label: 'Copier',
                  icon: FluentIcons.copy,
                  solid: false,
                  color: ArenaColors.silver,
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: 'ARENA-${code.code}'),
                    );
                    if (!context.mounted) return;
                    await _showResult(context, 'Code copié.', isError: false);
                  },
                ),
                DeskButton(
                  label: 'Révoquer',
                  solid: false,
                  onPressed: () => _revoke(context, ref),
                ),
              ] else
                DeskButton(
                  label: 'Supprimer',
                  solid: false,
                  onPressed: () => _confirmDelete(context, ref),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _revoke(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
        style: deskDialogStyle,
        title: const Text('Révoquer ce code ?'),
        content: Text(
          'Le code ARENA-${code.code} ne pourra plus être utilisé.',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Révoquer'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(adminInvitationsRepositoryProvider).revoke(code.id);
      ref.invalidate(adminInvitationsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Code révoqué.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ContentDialog(
          style: deskDialogStyle,
        title: const Text('Supprimer ce code ?'),
        content: Text(
          'Le code ARENA-${code.code} sera définitivement effacé. '
          'Cette action est irréversible.',
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(adminInvitationsRepositoryProvider).delete(code.id);
      ref.invalidate(adminInvitationsProvider);
      if (!context.mounted) return;
      await _showResult(context, 'Code supprimé.', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, arenaErrorMessage(e), isError: true);
    }
  }

  Widget _kv(String key, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(key, style: ArenaText.bodyMuted),
        Text(
          value,
          style: ArenaText.h3.copyWith(fontSize: 14, color: valueColor),
        ),
      ],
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
