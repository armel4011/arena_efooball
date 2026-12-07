import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/tutorial/app_tour_controller.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// « Comment ça marche » : le déroulé d'une compétition, de l'inscription
/// aux gains, en 7 étapes, puis les règles d'or. Accessible depuis la fin de
/// la visite guidée et depuis Réglages › Aide.
class HowItWorksPage extends ConsumerWidget {
  const HowItWorksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final steps = <(IconData, String, String)>[
      (Icons.search, l10n.guideStep1Title, l10n.guideStep1Body),
      (Icons.payments_outlined, l10n.guideStep2Title, l10n.guideStep2Body),
      (Icons.alarm, l10n.guideStep3Title, l10n.guideStep3Body),
      (Icons.sports_esports_outlined, l10n.guideStep4Title, l10n.guideStep4Body),
      (Icons.scoreboard_outlined, l10n.guideStep5Title, l10n.guideStep5Body),
      (Icons.account_tree_outlined, l10n.guideStep6Title, l10n.guideStep6Body),
      (Icons.emoji_events_outlined, l10n.guideStep7Title, l10n.guideStep7Body),
    ];
    final rules = [l10n.guideRule1, l10n.guideRule2, l10n.guideRule3];

    return Scaffold(
      appBar: ArenaAppBar(title: l10n.guideAppBarTitle),
      body: ArenaScreenBackground(
        image: ArenaVisuals.trophy,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              ArenaSpacing.lg,
              ArenaSpacing.lg,
              ArenaSpacing.lg,
              ArenaSpacing.xxxl,
            ),
            children: [
              Text(l10n.guideIntro, style: ArenaText.bodyMuted),
              const SizedBox(height: ArenaSpacing.xl),
              for (var i = 0; i < steps.length; i++)
                _GuideStep(
                  number: i + 1,
                  icon: steps[i].$1,
                  title: steps[i].$2,
                  body: steps[i].$3,
                  isLast: i == steps.length - 1,
                ),
              const SizedBox(height: ArenaSpacing.xl),
              _RulesCard(title: l10n.guideRulesTitle, rules: rules),
              const SizedBox(height: ArenaSpacing.xxl),
              ArenaButton(
                label: l10n.guideReplayTour,
                icon: Icons.tour_outlined,
                variant: ArenaButtonVariant.secondary,
                fullWidth: true,
                onPressed: () {
                  ref.read(appTourRequestProvider.notifier).state = true;
                  context.go(UserRoutes.home);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Une étape de la frise : pastille numérotée reliée à la suivante.
class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.body,
    required this.isLast,
  });

  final int number;
  final IconData icon;
  final String title;
  final String body;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ArenaColors.signalBlue,
                    boxShadow: ArenaUltra.glow(ArenaColors.signalBlue),
                  ),
                  child: Text('$number', style: ArenaText.h3),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: ArenaColors.steel),
                  ),
              ],
            ),
          ),
          const SizedBox(width: ArenaSpacing.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: ArenaSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 20, color: ArenaColors.silver),
                      const SizedBox(width: ArenaSpacing.sm),
                      Expanded(child: Text(title, style: ArenaText.h3)),
                    ],
                  ),
                  const SizedBox(height: ArenaSpacing.xs),
                  Text(body, style: ArenaText.body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({required this.title, required this.rules});

  final String title;
  final List<String> rules;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ArenaColors.graphite,
        borderRadius: BorderRadius.circular(ArenaRadius.lg),
        border: Border.all(color: ArenaColors.tierGoldWarm),
      ),
      child: Padding(
        padding: const EdgeInsets.all(ArenaSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  color: ArenaColors.tierGoldWarm,
                ),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(child: Text(title, style: ArenaText.h3)),
              ],
            ),
            const SizedBox(height: ArenaSpacing.md),
            for (final rule in rules)
              Padding(
                padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline,
                        size: 18,
                        color: ArenaColors.statusOk,
                      ),
                    ),
                    const SizedBox(width: ArenaSpacing.sm),
                    Expanded(child: Text(rule, style: ArenaText.body)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
