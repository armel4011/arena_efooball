import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/supported_countries.dart';
import 'package:arena/data/repositories/auth_failure.dart';
import 'package:arena/features_shared/auth_common/auth_failure_message.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/features_user/auth/widgets/auth_error_banner.dart';
import 'package:arena/features_user/auth/widgets/birth_date_field.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Forcée après le premier sign-in pour les comptes SSO (Google) qui
/// arrivent sans `cgu_accepted_at` ni `whatsapp_number`. C'est ici qu'on
/// collecte l'acceptation légale + le pays + le numéro WhatsApp + la date de
/// naissance (18 ans minimum, comme l'inscription par e-mail) avant
/// de laisser l'utilisateur accéder à l'app.
///
/// Hard-coded CGU version pour V1.0 — gardée en sync avec
/// `register_user_screen.dart`.
const String _kCguVersion = '2026-05-01';

class CguAcceptancePage extends ConsumerStatefulWidget {
  const CguAcceptancePage({super.key});

  @override
  ConsumerState<CguAcceptancePage> createState() => _CguAcceptancePageState();
}

class _CguAcceptancePageState extends ConsumerState<CguAcceptancePage> {
  final _whatsappCtrl = TextEditingController();
  String _countryCode = 'CM';
  bool _cguChecked = false;
  bool _marketingChecked = false;
  bool _seededFromProfile = false;
  DateTime? _birthDate;

  @override
  void initState() {
    super.initState();
    _whatsappCtrl.addListener(_onChanged);
  }

  @override
  void dispose() {
    _whatsappCtrl
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  bool get _isWhatsappValid => isLocalPhoneValid(_whatsappCtrl.text);

  bool get _canSubmit =>
      _cguChecked && _isWhatsappValid && isAdult(_birthDate);

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    await ref.read(acceptCguControllerProvider.notifier).accept(
          cguVersion: _kCguVersion,
          marketingConsent: _marketingChecked,
          countryCode: _countryCode,
          whatsappNumber: buildE164Phone(
            countryCode: _countryCode,
            local: _whatsappCtrl.text,
          ),
          birthDate: birthDateToSql(_birthDate!),
        );
    if (!mounted) return;
    final state = ref.read(acceptCguControllerProvider);
    if (state.value ?? false) {
      context.go(UserRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(acceptCguControllerProvider);
    final isLoading = state.isLoading;
    final errorMessage = state.hasError
        ? authFailureToMessage(_asFailure(state.error), l10n)
        : null;

    // Pré-remplir le pays avec celui déjà présent sur le profil SSO
    // (Google sign-in pose 'CI' par défaut, mais un compte legacy peut
    // avoir autre chose).
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    if (profile != null && !_seededFromProfile) {
      final inList =
          kSupportedCountries.any((c) => c.code == profile.countryCode);
      _countryCode = inList ? profile.countryCode : 'CM';
      _seededFromProfile = true;
    }

    return Scaffold(
      // Pas de back — l'acceptation est obligatoire pour continuer.
      appBar: const ArenaAppBar(title: '', showBack: false),
      body: ArenaScreenBackground(
        image: ArenaVisuals.hero,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UltraTitle(l10n.cguCompleteProfileTitle),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  l10n.cguCompleteProfileSubtitle,
                  style: ArenaTypography.bodyMedium.copyWith(
                    color: ArenaColors.pearl,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.xl),
                _CountryPicker(
                  selected: _countryCode,
                  onSelect: (v) => setState(() => _countryCode = v),
                  isLoading: isLoading,
                ),
                const SizedBox(height: ArenaSpacing.md),
                BirthDateField(
                  value: _birthDate,
                  onChanged: (d) => setState(() => _birthDate = d),
                  enabled: !isLoading,
                  minAge: kMinPlayerAge,
                  invalid: _birthDate != null && !isAdult(_birthDate),
                ),
                const SizedBox(height: ArenaSpacing.md),
                ArenaTextField(
                  label: l10n.cguWhatsappLabel(dialCodeFor(_countryCode)),
                  hint: l10n.cguWhatsappHint,
                  helper: l10n.cguWhatsappHelper(dialCodeFor(_countryCode)),
                  controller: _whatsappCtrl,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  prefixIcon: Icons.chat_outlined,
                  enabled: !isLoading,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[\d\s]')),
                  ],
                  errorText: _whatsappCtrl.text.isEmpty || _isWhatsappValid
                      ? null
                      : l10n.cguWhatsappInvalid,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                ArenaRowGroup(
                  indent: 48,
                  children: [
                    ArenaListRow(
                      icon: Icons.description_outlined,
                      title: l10n.cguReadTermsLink,
                      trailing: const _ExternalIcon(),
                      onTap: () => _showDocPlaceholder(context, 'CGU'),
                    ),
                    ArenaListRow(
                      icon: Icons.policy_outlined,
                      title: l10n.cguReadPrivacyLink,
                      trailing: const _ExternalIcon(),
                      onTap: () =>
                          _showDocPlaceholder(context, 'Confidentialité'),
                    ),
                  ],
                ),
                const SizedBox(height: ArenaSpacing.lg),
                UltraConsentTile(
                  value: _cguChecked,
                  onChanged: isLoading
                      ? null
                      : (v) => setState(() => _cguChecked = v),
                  title: l10n.cguConsentRequiredSuffix(
                    l10n.cguAcceptTermsConsent,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                UltraConsentTile(
                  value: _marketingChecked,
                  onChanged: isLoading
                      ? null
                      : (v) => setState(() => _marketingChecked = v),
                  title: l10n.cguMarketingConsent,
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: ArenaSpacing.md),
                  AuthErrorBanner(message: errorMessage),
                ],
                const SizedBox(height: ArenaSpacing.xl),
                ArenaButton(
                  label: l10n.cguContinueButton,
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  isLoading: isLoading,
                  onPressed: _canSubmit ? _submit : null,
                ),
                const SizedBox(height: ArenaSpacing.md),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: ArenaColors.pearl,
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: isLoading
                      ? null
                      : () async {
                          await ref.read(signOutProvider)();
                        },
                  child: Text(l10n.cguRefuseSignOut),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDocPlaceholder(BuildContext context, String docName) {
    final l10n = AppLocalizations.of(context);
    // PHASE 9 — replace with WebView pointing to the hosted docs URL
    // (linked from app_config.cgu_url / app_config.privacy_url).
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(docName),
        content: Text(
          l10n.cguDocPlaceholderBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cguDialogOk),
          ),
        ],
      ),
    );
  }
}

class _CountryPicker extends StatelessWidget {
  const _CountryPicker({
    required this.selected,
    required this.onSelect,
    required this.isLoading,
  });

  final String selected;
  final ValueChanged<String> onSelect;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.cguCountryLabel, style: ArenaTypography.labelMedium),
        const SizedBox(height: ArenaSpacing.sm),
        DropdownButtonFormField<String>(
          initialValue: selected,
          isExpanded: true,
          dropdownColor: ArenaColors.surfaceLight,
          onChanged: isLoading ? null : (v) => v == null ? null : onSelect(v),
          items: [
            for (final c in kSupportedCountries)
              DropdownMenuItem(
                value: c.code,
                child: Row(
                  children: [
                    Text(
                      c.flag,
                      style: ArenaTypography.bodyLarge.copyWith(fontSize: 20),
                    ),
                    const SizedBox(width: ArenaSpacing.sm),
                    Expanded(
                      child: Text(
                        c.name,
                        style: ArenaTypography.bodyLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _ExternalIcon extends StatelessWidget {
  const _ExternalIcon();

  @override
  Widget build(BuildContext context) =>
      const Icon(Icons.open_in_new, size: 18, color: ArenaColors.textMuted);
}

AuthFailure _asFailure(Object? error) {
  if (error is AuthFailure) return error;
  return UnknownAuthFailure(error);
}
