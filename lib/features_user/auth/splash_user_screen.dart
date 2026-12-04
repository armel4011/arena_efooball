import 'package:arena/core/theme/arena_motion.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/widgets/ios_install_banner.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

/// Pre-auth landing — full-bleed ARENA logo (ShaderMask gradient) + 3-col
/// stats teaser + 2 CTAs.
///
/// Maps to the splash section of `arena_v2.html`. The hero logo uses
/// [ArenaLogo] (60 px Bebas Neue with the brand blue→red gradient and a soft
/// blue glow). Cascade fade-in: logo → tagline → stats → CTAs.
class SplashUserScreen extends StatelessWidget {
  const SplashUserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaMotion(
      child: Scaffold(
      backgroundColor: ArenaColors.void_,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const ArenaVisual(
            asset: ArenaVisuals.hero,
            veil: ArenaVeil.bottom,
            alignment: Alignment.topCenter,
          ),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(ArenaSpacing.xl),
                    child: Column(
                      children: [
                        const Spacer(flex: 6),
                        const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: ArenaLogo(fontSize: 104, letterSpacing: 2),
                        )
                            .animate()
                            .fadeIn(duration: ArenaDurations.long)
                            .slideY(
                                begin: 0.1, end: 0, curve: Curves.easeOutCubic),
                        const SizedBox(height: 6),
                        Text(
                          l10n.splashTagline,
                          style: ArenaText.serifTagline,
                          textAlign: TextAlign.center,
                        )
                            .animate(delay: 200.ms)
                            .fadeIn(duration: ArenaDurations.long),
                        const SizedBox(height: ArenaSpacing.lg),
                        const Spacer(),
                        // iPhone dans le navigateur : installer AVANT de se
                        // connecter (l'app installée ne partage pas la session).
                        const IosInstallBanner(
                          padding: EdgeInsets.only(bottom: ArenaSpacing.md),
                        ),
                        ArenaButton(
                          label: l10n.splashLoginButton,
                          fullWidth: true,
                          size: ArenaButtonSize.large,
                          onPressed: () => context.goNamed('user.login'),
                        )
                            .animate(delay: 500.ms)
                            .fadeIn(duration: ArenaDurations.medium)
                            .slideY(
                                begin: 0.2, end: 0, curve: Curves.easeOutCubic),
                        const SizedBox(height: ArenaSpacing.sm),
                        ArenaButton(
                          label: l10n.splashCreateAccountButton,
                          fullWidth: true,
                          size: ArenaButtonSize.large,
                          variant: ArenaButtonVariant.secondary,
                          onPressed: () => context.goNamed('user.register'),
                        )
                            .animate(delay: 600.ms)
                            .fadeIn(duration: ArenaDurations.medium)
                            .slideY(
                                begin: 0.2, end: 0, curve: Curves.easeOutCubic),
                        const SizedBox(height: ArenaSpacing.lg),
                        Text(
                          l10n.splashVersionLabel,
                          style: ArenaText.small,
                          textAlign: TextAlign.center,
                        )
                            .animate(delay: 700.ms)
                            .fadeIn(duration: ArenaDurations.medium),
                        const SizedBox(height: ArenaSpacing.md),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    );
  }
}
