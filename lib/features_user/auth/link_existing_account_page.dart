import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shown when a social sign-in (Google / Apple) collides with an existing
/// email-password account on the same address.
///
/// V1.0 ships **without** social SSO (the `google_sign_in` /
/// `sign_in_with_apple` deps are deferred in `pubspec.yaml`), so this
/// screen is wired but unreachable until **PHASE 2.3 — Social login**.
/// We keep the scaffold so the route + UX shell are ready.
class LinkExistingAccountPage extends StatelessWidget {
  const LinkExistingAccountPage({
    super.key,
    this.email,
    this.providerLabel,
  });

  /// The email returned by the social provider (best-effort hint).
  final String? email;

  /// Human-readable provider name displayed in the body — "Google",
  /// "Apple", etc. Defaults to [AppLocalizations.linkAccountDefaultProvider]
  /// when not supplied (resolved in [build] so it can be localized).
  final String? providerLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final providerLabel = this.providerLabel ?? l10n.linkAccountDefaultProvider;
    final emailLine = email == null
        ? l10n.linkAccountEmailLineNoEmail(providerLabel)
        : l10n.linkAccountEmailLineWithEmail(email!);

    return Scaffold(
      appBar: ArenaAppBar(title: l10n.linkAccountAppBarTitle),
      body: ArenaScreenBackground(
        child: SafeArea(
          child: UltraFillScroll(
              children: [
                _LinkedDiscs(providerLabel: providerLabel),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaNotice(
                  color: ArenaColors.statusWarn,
                  icon: Icons.warning_amber_rounded,
                  title: l10n.linkAccountExistsTitle,
                  message: emailLine,
                ),
                const SizedBox(height: ArenaSpacing.xl),
                ArenaSectionTitle(l10n.linkAccountExistingMethodsLabel),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaRowGroup(
                  children: [
                    ArenaListRow(
                      icon: Icons.mail_outline,
                      title: l10n.linkAccountEmailPasswordMethod,
                      subtitle: l10n.linkAccountChooseContinue,
                    ),
                  ],
                ),
                const Spacer(),
                const SizedBox(height: ArenaSpacing.xl),
                ArenaButton(
                  label: l10n.linkAccountLinkBothButton,
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  onPressed: () {
                    // PHASE 2.3 — wire to AuthRepository.linkProviderToCurrentUser
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.linkAccountPhaseSnack,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaButton(
                  label: l10n.linkAccountLoginPasswordButton,
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  variant: ArenaButtonVariant.secondary,
                  onPressed: () => context.go(UserRoutes.login),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaButton(
                  label: l10n.linkAccountCancelButton,
                  variant: ArenaButtonVariant.ghost,
                  fullWidth: true,
                  onPressed: () => context.go(UserRoutes.login),
                ),
              ],
          ),
        ),
      ),
    );
  }
}

/// Les deux comptes à relier, joints par un maillon.
class _LinkedDiscs extends StatelessWidget {
  const _LinkedDiscs({required this.providerLabel});

  final String providerLabel;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  UltraDisc(
                    color: ArenaColors.bone,
                    name: providerLabel,
                    size: 112,
                  ),
                  const SizedBox(width: ArenaSpacing.md),
                  const UltraDisc(
                    color: ArenaColors.signalBlue,
                    name: 'ARENA',
                    size: 112,
                  ),
                ],
              ),
              const CircleAvatar(
                radius: 24,
                backgroundColor: ArenaColors.void_,
                child: Icon(Icons.link, color: ArenaColors.bone),
              ),
            ],
          ),
        ),
      );
}
