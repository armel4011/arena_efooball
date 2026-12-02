import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/data/models/invitation_code.dart';
import 'package:arena/data/models/user_role.dart';
import 'package:arena/data/repositories/admin/admin_invitations_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/admin_sections.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_card.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · SA2 — admin invitation codes management.
///
/// Reads `invitation_codes` via [adminInvitationsProvider] (super-admin
/// RLS). Generate / revoke flow lives in [AdminInvitationsRepository].
/// The actual redeem-and-grant-role flow is gated on the
/// `register_admin` Edge Function — PHASE 12.5.
///
/// Maps to screen SA2 of `arena_v2.html`.
class SuperAdminInvitations extends ConsumerStatefulWidget {
  const SuperAdminInvitations({super.key});

  @override
  ConsumerState<SuperAdminInvitations> createState() =>
      _SuperAdminInvitationsState();
}

class _SuperAdminInvitationsState extends ConsumerState<SuperAdminInvitations> {
  static const _gold = ArenaColors.tierGold;
  UserRole _role = UserRole.admin;
  _Expiration _expiration = _Expiration.thirtyDays;
  final _emailCtrl = TextEditingController();

  // VOLET 3 — périmètre facultatif (vide = aucune restriction).
  final Set<String> _countries = <String>{};
  final Set<String> _sections = <String>{};

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final codes = ref.watch(adminInvitationsProvider);

    return Scaffold(
      appBar: const ArenaAppBar(title: 'INVITATIONS'),
      body: ArenaScreenBackground(
        accent: _gold,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              const ArenaSectionTitle('CODES', color: _gold),
              const SizedBox(height: ArenaSpacing.sm),
              codes.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) =>
                    Text('Erreur : $e', style: ArenaText.bodyMuted),
                data: (list) => list.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(ArenaSpacing.md),
                        child: Text(
                          "Aucun code généré pour l'instant.",
                          style: ArenaText.bodyMuted,
                        ),
                      )
                    : Column(
                        children: [
                          for (final c in list) ...[
                            _CodeCard(code: c),
                            const SizedBox(height: ArenaSpacing.sm),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              const ArenaSectionTitle('+ GÉNÉRER UN CODE', color: _gold),
              const SizedBox(height: ArenaSpacing.sm),
              _GenerateCard(
                role: _role,
                expiration: _expiration,
                emailCtrl: _emailCtrl,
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
                onSubmit: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    final email = _emailCtrl.text.trim();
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
      _emailCtrl.clear();
      setState(() {
        _countries.clear();
        _sections.clear();
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Code généré.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }
}

enum _Expiration { sevenDays, thirtyDays, never }

extension on _Expiration {
  String get label {
    switch (this) {
      case _Expiration.sevenDays:
        return '7 JOURS';
      case _Expiration.thirtyDays:
        return '30 JOURS';
      case _Expiration.never:
        return 'JAMAIS';
    }
  }

  DateTime? get deadline {
    switch (this) {
      case _Expiration.sevenDays:
        return DateTime.now().toUtc().add(const Duration(days: 7));
      case _Expiration.thirtyDays:
        return DateTime.now().toUtc().add(const Duration(days: 30));
      case _Expiration.never:
        return null;
    }
  }
}

class _CodeCard extends ConsumerWidget {
  const _CodeCard({required this.code});
  final InvitationCode code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUsed = code.isUsed;
    final isActive = code.isActive;
    final borderColor = isActive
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
        : 'Expire ${DateFormat('dd/MM').format(code.expiresAt!)}';

    return Opacity(
      opacity: isUsed ? 0.7 : 1,
      child: ArenaCard(
        borderColor: borderColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SuperTag(statusLabel, color: borderColor),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: Text(
                    expirationLabel,
                    style: ArenaText.bodyMuted,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: ArenaSpacing.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'ARENA-${code.code}',
                style: ArenaText.monoLg.copyWith(
                  letterSpacing: 2,
                  fontSize: 20,
                ),
              ),
            ),
            const SuperDashLine(),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Rôle', style: ArenaText.bodyMuted),
                      Text(
                        switch (code.role) {
                          UserRole.superAdmin => 'Super-admin',
                          UserRole.collector => 'Collecteur',
                          _ => 'Admin',
                        },
                        style: ArenaText.h1.copyWith(
                          fontSize: 24,
                          color: code.role == UserRole.superAdmin
                              ? ArenaColors.tierGold
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Usages', style: ArenaText.bodyMuted),
                    Text(
                      '${code.usesCount}/${code.maxUses}',
                      style: ArenaText.h1.copyWith(fontSize: 24),
                    ),
                  ],
                ),
              ],
            ),
            if (code.targetEmail != null)
              ArenaFactRow(
                label: 'Cible',
                value: code.targetEmail!,
                mono: false,
              ),
            // Bouton inférieur : actions selon état (active vs désactivé).
            if (isActive) ...[
              const SizedBox(height: ArenaSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: ArenaButton(
                      label: '📋 COPIER',
                      variant: ArenaButtonVariant.secondary,
                      fullWidth: true,
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: 'ARENA-${code.code}'),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Code copié.')),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: ArenaSpacing.sm),
                  Expanded(
                    child: ArenaButton(
                      label: '🚫 RÉVOQUER',
                      variant: ArenaButtonVariant.danger,
                      fullWidth: true,
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Révoquer ce code ?'),
                            content: Text(
                              'Le code ARENA-${code.code} ne pourra plus être utilisé.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('RETOUR'),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: Theme.of(ctx).colorScheme.error,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('RÉVOQUER'),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await ref
                              .read(adminInvitationsRepositoryProvider)
                              .revoke(code.id);
                          ref.invalidate(adminInvitationsProvider);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Code révoqué.'),
                            ),
                          );
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Échec : ${arenaErrorMessage(e)}',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ] else ...[
              const SizedBox(height: ArenaSpacing.sm),
              ArenaButton(
                label: '🗑 SUPPRIMER',
                variant: ArenaButtonVariant.danger,
                fullWidth: true,
                onPressed: () => _confirmDelete(context, ref, code),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    InvitationCode code,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer ce code ?'),
        content: Text(
          'Le code `ARENA-${code.code}` sera définitivement effacé de '
          'la base. Cette action est irréversible. Les éventuelles '
          'mentions historiques (audit log) ne sont pas affectées.',
          style: ArenaText.bodyMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Code supprimé.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : ${arenaErrorMessage(e)}')),
      );
    }
  }
}

class _GenerateCard extends StatelessWidget {
  const _GenerateCard({
    required this.role,
    required this.expiration,
    required this.emailCtrl,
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
  final TextEditingController emailCtrl;
  final Set<String> selectedCountries;
  final Set<String> selectedSections;
  final ValueChanged<UserRole> onRoleChanged;
  final ValueChanged<_Expiration> onExpirationChanged;
  final ValueChanged<String> onToggleCountry;
  final ValueChanged<String> onToggleSection;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Rôle cible', style: ArenaText.inputLabel),
          const SizedBox(height: ArenaSpacing.xs),
          Row(
            children: [
              Expanded(
                child: _Choice(
                  label: 'ADMIN',
                  selected: role == UserRole.admin,
                  onTap: () => onRoleChanged(UserRole.admin),
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: _Choice(
                  label: 'SUPER-ADMIN',
                  selected: role == UserRole.superAdmin,
                  onTap: () => onRoleChanged(UserRole.superAdmin),
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          _Choice(
            label: 'COLLECTEUR DE PAIEMENT',
            selected: role == UserRole.collector,
            onTap: () => onRoleChanged(UserRole.collector),
          ),
          if (role == UserRole.collector) ...[
            const SizedBox(height: ArenaSpacing.xs),
            Text(
              'Agent qui valide UNIQUEMENT les paiements de son pays. '
              'Choisis son pays dans les restrictions ci-dessous, puis définis '
              "son quota depuis l'écran « Collecteurs » une fois qu'il a créé "
              'son compte.',
              style: ArenaText.bodyMuted,
            ),
          ],
          const SizedBox(height: ArenaSpacing.md),
          Text('Email cible (optionnel)', style: ArenaText.inputLabel),
          const SizedBox(height: ArenaSpacing.xs),
          ArenaTextField(
            controller: emailCtrl,
            hint: 'laisse vide pour libre',
            prefixIcon: Icons.mail_outline,
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text('Expiration', style: ArenaText.inputLabel),
          const SizedBox(height: ArenaSpacing.xs),
          Row(
            children: [
              for (final e in _Expiration.values) ...[
                if (e != _Expiration.values.first)
                  const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: _Choice(
                    label: e.label,
                    selected: expiration == e,
                    onTap: () => onExpirationChanged(e),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: ArenaSpacing.lg),
          ArenaSectionTitle(
            l10n.adminScopeRestrictionsTitle,
            color: ArenaColors.tierGold,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(l10n.adminScopeRestrictionsHint, style: ArenaText.bodyMuted),
          const SizedBox(height: ArenaSpacing.md),
          Text(
            selectedCountries.isEmpty
                ? '${l10n.adminScopeCountriesLabel} · ${l10n.adminScopeAllCountries}'
                : l10n.adminScopeCountriesLabel,
            style: ArenaText.inputLabel,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Wrap(
            spacing: ArenaSpacing.xs,
            runSpacing: ArenaSpacing.xs,
            children: [
              for (final c in kSupportedCountries)
                SuperPill(
                  color: ArenaColors.tierGold,
                  label: '${c.flag} ${c.code}',
                  selected: selectedCountries.contains(c.code),
                  onTap: () => onToggleCountry(c.code),
                ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text(
            selectedSections.isEmpty
                ? '${l10n.adminScopeSectionsLabel} · ${l10n.adminScopeAllSections}'
                : l10n.adminScopeSectionsLabel,
            style: ArenaText.inputLabel,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Wrap(
            spacing: ArenaSpacing.xs,
            runSpacing: ArenaSpacing.xs,
            children: [
              for (final s in kAdminSections)
                SuperPill(
                  color: ArenaColors.tierGold,
                  label: s.labelFr,
                  selected: selectedSections.contains(s.key),
                  onTap: () => onToggleSection(s.key),
                ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          SuperSolidButton(
            label: '🔑 GÉNÉRER',
            color: ArenaColors.tierGold,
            large: true,
            onPressed: () async => onSubmit(),
          ),
        ],
      ),
    );
  }
}

/// Grande pastille de choix (rôle / expiration).
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SuperPill(
        label: label,
        selected: selected,
        onTap: onTap,
        color: ArenaColors.tierGold,
        big: true,
      );
}
