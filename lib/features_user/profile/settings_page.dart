import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/services/onboarding_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/export_user_data_repository.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/game_interests_dialog.dart';
import 'package:arena/features_shared/widgets/language_switcher.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/profile/support_options_sheet.dart';
import 'package:arena/features_user/tutorial/app_tour_controller.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Settings hub for the user app (PHASE 9.2).
///
/// 4 sections — Préférences, Compte, Confidentialité, Aide & Infos —
/// match the master prompt's spec. Several entries (download data,
/// social sign-in linking, support email) are flagged "à venir" because
/// they require Edge Functions / SSO providers reported to PHASE 12.5
/// or PHASE 2.3. The actions that ARE wired:
///   * change email / password (Supabase auth API),
///   * marketing consent toggle (profile UPDATE),
///   * replay onboarding (`OnboardingFlagController.reset()`),
///   * navigate to /profile/delete (PHASE 9.3 RGPD flow).
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.settingsAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              _SectionHeader(
                label: l10n.settingsSectionPreferences,
                accent: ArenaColors.signalBlue,
              ),
              const _PreferencesSection(),
              const SizedBox(height: ArenaSpacing.lg),
              _SectionHeader(
                label: l10n.settingsSectionAccount,
                accent: ArenaColors.signalBlue,
              ),
              const _AccountSection(),
              const SizedBox(height: ArenaSpacing.lg),
              _SectionHeader(
                label: l10n.settingsSectionPrivacy,
                accent: ArenaColors.neonRed,
              ),
              const _PrivacySection(),
              const SizedBox(height: ArenaSpacing.lg),
              _SectionHeader(
                label: l10n.settingsSectionHelp,
                accent: ArenaColors.silver,
              ),
              const _HelpSection(),
              const SizedBox(height: ArenaSpacing.lg),
              const _VersionFooter(),
              const SizedBox(height: ArenaSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

/// Titre de section, chevrons à la couleur de la section.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
      child: ArenaSectionTitle(label, color: accent),
    );
  }
}

/// Footer version "v1.0.0 (build N)" — caché en bas de la page, copie
/// la maquette `m-text-tiny text-align: center`. La version reelle est
/// hardcoded en V1 (lecture pubspec.yaml = code generation au build).
class _VersionFooter extends StatelessWidget {
  const _VersionFooter();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Text(
        l10n.settingsVersionFooter,
        style: ArenaText.mono.copyWith(color: ArenaColors.silver),
      ),
    );
  }
}

class _PreferencesSection extends ConsumerWidget {
  const _PreferencesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;

    Future<void> setMarketing({required bool value}) async {
      try {
        await ref
            .read(profileRepositoryProvider)
            .update(profile!.id, {'marketing_consent': value});
        ref.invalidate(currentProfileProvider);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.settingsMarketingError(e))),
        );
      }
    }

    final marketing = profile?.marketingConsent ?? false;
    final games = profile?.gameInterests;

    return ArenaRowGroup(
      indent: 48,
      children: [
        ArenaListRow(
          icon: Icons.language,
          title: l10n.settingsLanguageLabel,
          trailing: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 116),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: LanguageSwitcher(),
            ),
          ),
        ),
        // Sondage « jeux d'intérêt » — choix modifiable (chaînes en dur en FR,
        // cohérent avec le dialogue de la feature).
        ArenaListRow(
          icon: Icons.sports_esports_outlined,
          title: "Mes jeux d'intérêt",
          subtitle: (games == null || games.isEmpty)
              ? 'À définir'
              : games.map((g) => g.label).join(' · '),
          onTap: profile == null
              ? null
              : () => showGameInterestsEditor(context, ref),
        ),
        // The currency is auto-derived from country in V1.0 — admins
        // will own the override flow in PHASE 11.
        ArenaListRow(
          icon: Icons.payments_outlined,
          color: ArenaColors.tierGoldWarm,
          title: l10n.settingsCurrencyLabel,
          subtitle: profile?.preferredCurrency ?? '—',
          trailing: const _LockIcon(),
        ),
        MergeSemantics(
          child: ArenaListRow(
            icon: Icons.campaign_outlined,
            title: l10n.settingsMarketingTitle,
            subtitle: l10n.settingsMarketingSubtitle,
            onTap:
                profile == null ? null : () => setMarketing(value: !marketing),
            trailing: Switch(
              value: marketing,
              onChanged: profile == null ? null : (v) => setMarketing(value: v),
            ),
          ),
        ),
      ],
    );
  }
}

class _LockIcon extends StatelessWidget {
  const _LockIcon();

  @override
  Widget build(BuildContext context) =>
      const Icon(Icons.lock_outline, size: 20, color: ArenaColors.silver);
}

class _AccountSection extends ConsumerWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final profile = ref.watch(currentProfileProvider).valueOrNull;

    return ArenaRowGroup(
      indent: 48,
      children: [
        ArenaListRow(
          icon: Icons.alternate_email,
          color: ArenaColors.iceCyan,
          title: l10n.settingsChangeEmailTitle,
          subtitle: profile?.email ?? '',
          onTap: () => _changeEmail(context, ref),
        ),
        ArenaListRow(
          icon: Icons.lock_reset,
          color: ArenaColors.iceCyan,
          title: l10n.settingsChangePasswordTitle,
          onTap: () => _changePassword(context, ref),
        ),
        ArenaListRow(
          icon: Icons.link,
          color: ArenaColors.iceCyan,
          title: l10n.settingsLoginMethodsTitle,
          subtitle: l10n.settingsLoginMethodsSubtitle,
          trailing: const _LockIcon(),
        ),
      ],
    );
  }

  Future<void> _changeEmail(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    final newEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsNewEmailDialogTitle),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.settingsNewEmailHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.settingsDialogCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(l10n.settingsDialogConfirm),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (newEmail == null || newEmail.isEmpty) return;
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(email: newEmail));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.settingsEmailChangeConfirmSnack),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.settingsEmailChangeError(e))));
      }
    }
  }

  Future<void> _changePassword(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    final newPwd = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsNewPasswordDialogTitle),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(hintText: l10n.settingsNewPasswordHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.settingsDialogCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(l10n.settingsDialogConfirm),
          ),
        ],
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    if (newPwd == null || newPwd.length < 8) return;
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: newPwd));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.settingsPasswordUpdatedSnack)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.settingsPasswordChangeError(e))));
      }
    }
  }
}

class _PrivacySection extends ConsumerStatefulWidget {
  const _PrivacySection();

  @override
  ConsumerState<_PrivacySection> createState() => _PrivacySectionState();
}

class _PrivacySectionState extends ConsumerState<_PrivacySection> {
  bool _exporting = false;

  Future<void> _runExport() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final result =
          await ref.read(exportUserDataRepositoryProvider).exportToFile();
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: result.filePath));
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _ExportSuccessDialog(result: result),
      );
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.settingsExportError(e))),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaRowGroup(
      indent: 48,
      children: [
        ArenaListRow(
          leading: _exporting
              ? const SizedBox.square(
                  dimension: 36,
                  child: Padding(
                    padding: EdgeInsets.all(ArenaSpacing.sm),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : const ArenaIconTile(
                  icon: Icons.download_outlined,
                  color: ArenaColors.silver,
                ),
          title: l10n.settingsDownloadDataTitle,
          titleColor: _exporting ? ArenaColors.textFaint : null,
          subtitle: _exporting
              ? l10n.settingsDownloadDataExporting
              : l10n.settingsDownloadDataSubtitle,
          onTap: _exporting ? null : _runExport,
        ),
        ArenaListRow(
          icon: Icons.delete_outline,
          color: ArenaColors.danger,
          title: l10n.settingsDeleteAccountTitle,
          titleColor: ArenaColors.danger,
          onTap: () => context.push(UserRoutes.profileDelete),
        ),
      ],
    );
  }
}

class _ExportSuccessDialog extends StatelessWidget {
  const _ExportSuccessDialog({required this.result});

  final UserDataExport result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sizeKb = (result.byteSize / 1024).toStringAsFixed(1);
    return AlertDialog(
      title: Text(l10n.settingsExportSuccessTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.settingsExportFileLabel(sizeKb), style: ArenaText.bodyMuted),
          const SizedBox(height: 4),
          SelectableText(result.filePath, style: ArenaText.mono),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            l10n.settingsExportPathCopied,
            style: ArenaText.small,
          ),
          if (result.recordCounts.isNotEmpty) ...[
            const SizedBox(height: ArenaSpacing.md),
            Text(l10n.settingsExportContentLabel, style: ArenaText.bodyMuted),
            for (final e in result.recordCounts.entries)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '· ${e.key}: ${e.value}',
                  style: ArenaText.small,
                ),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.settingsDialogOk),
        ),
      ],
    );
  }
}

class _HelpSection extends ConsumerWidget {
  const _HelpSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ArenaRowGroup(
      indent: 48,
      children: [
        ArenaListRow(
          icon: Icons.menu_book_outlined,
          color: ArenaColors.signalBlue,
          title: l10n.settingsHowItWorksTitle,
          subtitle: l10n.settingsHowItWorksSubtitle,
          onTap: () => context.push(UserRoutes.guide),
        ),
        ArenaListRow(
          icon: Icons.tour_outlined,
          color: ArenaColors.signalBlue,
          title: l10n.settingsReplayTourTitle,
          onTap: () {
            ref.read(appTourRequestProvider.notifier).state = true;
            context.go(UserRoutes.home);
          },
        ),
        ArenaListRow(
          icon: Icons.replay,
          color: ArenaColors.silver,
          title: l10n.settingsReplayIntroTitle,
          onTap: () async {
            await ref.read(onboardingCompletedProvider.notifier).reset();
            if (context.mounted) context.go(UserRoutes.onboarding);
          },
        ),
        ArenaListRow(
          icon: Icons.support_agent_outlined,
          color: ArenaColors.statusOk,
          title: l10n.settingsSupportTitle,
          subtitle: l10n.settingsContactSupportSubtitle,
          onTap: () => showSupportOptionsSheet(context),
        ),
        ArenaListRow(
          icon: Icons.info_outline,
          color: ArenaColors.silver,
          title: l10n.settingsAboutTitle,
          subtitle: l10n.settingsAboutSubtitle,
          onTap: () => context.push(UserRoutes.about),
        ),
      ],
    );
  }
}
