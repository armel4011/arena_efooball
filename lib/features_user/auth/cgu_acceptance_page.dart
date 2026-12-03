import 'package:arena/core/legal/legal_docs.dart';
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
import 'package:url_launcher/url_launcher.dart';

/// Forcée après le premier sign-in pour les comptes SSO (Google) qui
/// arrivent sans `cgu_accepted_at` ni `whatsapp_number`. C'est ici qu'on
/// collecte l'acceptation légale + le pays + le numéro WhatsApp + la date de
/// naissance (18 ans minimum, comme l'inscription par e-mail) avant
/// de laisser l'utilisateur accéder à l'app.
///
/// Sert aussi quand les CGU changent ([kCguVersion]) : un joueur qui les
/// avait acceptées dans une version antérieure ne voit que les liens et la
/// case à cocher (plus les champs qui manqueraient encore à son profil).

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

  // Champs à demander : tout pour un premier accord ; seulement ce qui
  // manque au profil pour une nouvelle version des CGU.
  bool _askWhatsapp = true;
  bool _askBirthDate = true;
  bool _isUpdate = false;

  bool get _canSubmit =>
      _cguChecked &&
      (!_askWhatsapp || _isWhatsappValid) &&
      (!_askBirthDate || isAdult(_birthDate));

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    await ref.read(acceptCguControllerProvider.notifier).accept(
          cguVersion: kCguVersion,
          // Nouvelle version des CGU : le choix marketing ne change pas.
          marketingConsent: _isUpdate ? null : _marketingChecked,
          countryCode: _askWhatsapp ? _countryCode : null,
          whatsappNumber: _askWhatsapp
              ? buildE164Phone(
                  countryCode: _countryCode,
                  local: _whatsappCtrl.text,
                )
              : null,
          birthDate: _askBirthDate ? birthDateToSql(_birthDate!) : null,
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
      _isUpdate = profile.hasAcceptedCgu;
      final wa = profile.whatsappNumber;
      _askWhatsapp = !_isUpdate || wa == null || wa.isEmpty;
      _askBirthDate = !_isUpdate || profile.birthDate == null;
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
                UltraTitle(
                  _isUpdate
                      ? l10n.cguUpdatedTitle
                      : l10n.cguCompleteProfileTitle,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  _isUpdate
                      ? l10n.cguUpdatedSubtitle
                      : l10n.cguCompleteProfileSubtitle,
                  style: ArenaTypography.bodyMedium.copyWith(
                    color: ArenaColors.pearl,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.xl),
                if (_askWhatsapp) ...[
                  _CountryPicker(
                    selected: _countryCode,
                    onSelect: (v) => setState(() => _countryCode = v),
                    isLoading: isLoading,
                  ),
                  const SizedBox(height: ArenaSpacing.md),
                ],
                if (_askBirthDate) ...[
                  BirthDateField(
                    value: _birthDate,
                    onChanged: (d) => setState(() => _birthDate = d),
                    enabled: !isLoading,
                    minAge: kMinPlayerAge,
                    invalid: _birthDate != null && !isAdult(_birthDate),
                  ),
                  const SizedBox(height: ArenaSpacing.md),
                ],
                if (_askWhatsapp)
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
                      onTap: () => _openLegal(context, LegalUrls.terms),
                    ),
                    ArenaListRow(
                      icon: Icons.policy_outlined,
                      title: l10n.cguReadPrivacyLink,
                      trailing: const _ExternalIcon(),
                      onTap: () => _openLegal(context, LegalUrls.privacy),
                    ),
                  ],
                ),
                const SizedBox(height: ArenaSpacing.lg),
                UltraConsentTile(
                  value: _cguChecked,
                  onChanged:
                      isLoading ? null : (v) => setState(() => _cguChecked = v),
                  title: l10n.cguConsentRequiredSuffix(
                    l10n.cguAcceptTermsConsent,
                  ),
                ),
                if (!_isUpdate) ...[
                  const SizedBox(height: ArenaSpacing.sm),
                  UltraConsentTile(
                    value: _marketingChecked,
                    onChanged: isLoading
                        ? null
                        : (v) => setState(() => _marketingChecked = v),
                    title: l10n.cguMarketingConsent,
                  ),
                ],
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

  Future<void> _openLegal(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.cguOpenLinkFailed)));
    }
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
