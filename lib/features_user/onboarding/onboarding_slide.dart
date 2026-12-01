import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_user/auth/widgets/account_ultra.dart';
import 'package:arena/features_user/onboarding/onboarding_page.dart' show OnboardingPage;
import 'package:flutter/material.dart';

/// Data for a single onboarding slide. Owned by [OnboardingPage]; the slide
/// itself is stateless and just renders [OnboardingSlide].
class OnboardingSlideData {
  const OnboardingSlideData({
    required this.asset,
    required this.title,
    required this.description,
  });

  final String asset;
  final String title;
  final String description;
}

/// One onboarding screen — visuel plein cadre fondu vers le noir, titre
/// géant chromé et paragraphe ancrés en bas.
class OnboardingSlide extends StatelessWidget {
  const OnboardingSlide({required this.data, super.key});

  final OnboardingSlideData data;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ArenaVisual(asset: data.asset, veil: ArenaVeil.bottom),
        Align(
          alignment: Alignment.bottomCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 96, 22, ArenaSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                UltraTitle(data.title, size: 54, margin: 44),
                const SizedBox(height: ArenaSpacing.md),
                Text(
                  data.description,
                  style: ArenaText.body.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
