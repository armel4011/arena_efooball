import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/onboarding/onboarding_slide.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// First-launch onboarding — 4 swipeable slides.
///
/// Native [PageView] (was `flutter_onboarding_slider` until wave 1 polish)
/// because the package's stepper / button look did not match the v2 design.
/// Maquette ULTRA+ 29 : visuel plein cadre, compteur et « Ignorer » en
/// haut, titre géant, barres de progression et bouton principal en bas.
///
/// Stateless from a data POV: [onFinish] is called when the user taps
/// PASSER on any slide or COMMENCER on the last one. Persistence and
/// navigation are the parent's responsibility (`OnboardingGate`).
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({required this.onFinish, super.key});

  final VoidCallback onFinish;

  /// Les libellés des slides viennent désormais de la l10n (ARB) — cf.
  /// `_slidesFor(context)`. On garde juste le nombre de slides en const pour
  /// la logique de pagination (sans dépendre du contexte).
  static const _slideCount = 4;

  /// Construit les 4 slides traduites à partir de [AppLocalizations].
  static List<OnboardingSlideData> _slidesFor(AppLocalizations l10n) => [
        OnboardingSlideData(
          asset: ArenaVisuals.hero,
          title: l10n.onboardingSlide1Title,
          description: l10n.onboardingSlide1Body,
        ),
        OnboardingSlideData(
          asset: ArenaVisuals.duel,
          title: l10n.onboardingSlide2Title,
          description: l10n.onboardingSlide2Body,
        ),
        OnboardingSlideData(
          asset: ArenaVisuals.football,
          title: l10n.onboardingSlide3Title,
          description: l10n.onboardingSlide3Body,
        ),
        OnboardingSlideData(
          asset: ArenaVisuals.podium,
          title: l10n.onboardingSlide4Title,
          description: l10n.onboardingSlide4Body,
        ),
      ];

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _controller = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _isLast => _currentPage == OnboardingPage._slideCount - 1;

  void _next() {
    if (_isLast) {
      widget.onFinish();
    } else {
      _controller.nextPage(
        duration: ArenaDurations.medium,
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _handleBack(bool didPop, Object? _) async {
    if (didPop) return;
    // Slide > 0 : on revient simplement au slide precedent au lieu de
    // quitter l'onboarding completement.
    if (_currentPage > 0) {
      await _controller.previousPage(
        duration: ArenaDurations.medium,
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final skip = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.onboardingExitTitle),
        content: Text(l10n.onboardingExitBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonContinue),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ArenaColors.silver),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.onboardingSkip),
          ),
        ],
      ),
    );
    if (skip ?? false) widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final slides = OnboardingPage._slidesFor(l10n);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBack,
      child: Scaffold(
      backgroundColor: ArenaColors.void_,
      body: Stack(
        children: [
          Column(
            children: [
              Expanded(
                child: PageView(
                  controller: _controller,
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  children: [
                    for (final s in slides)
                      OnboardingSlide(data: s)
                          .animate(key: ValueKey(s.title))
                          .fadeIn(duration: ArenaDurations.medium),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _OnboardingDots(
                        total: OnboardingPage._slideCount,
                        current: _currentPage,
                      ),
                      const SizedBox(height: ArenaSpacing.xl),
                      ArenaButton(
                        label:
                            _isLast ? l10n.onboardingStart : l10n.onboardingNext,
                        fullWidth: true,
                        size: ArenaButtonSize.large,
                        onPressed: _next,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: ArenaBigValue(
                      '${_currentPage + 1}',
                      unit: '/${OnboardingPage._slideCount}',
                      color: null,
                      size: 40,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: ArenaText.h1.color,
                      backgroundColor: ArenaColors.void_.withValues(alpha: 0.5),
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: widget.onFinish,
                    child: Text(l10n.onboardingSkip),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

/// Barres de progression : celle de l'étape active s'étire et s'illumine.
class _OnboardingDots extends StatelessWidget {
  const _OnboardingDots({required this.total, required this.current});

  final int total;
  final int current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < total; i++)
          AnimatedContainer(
            duration: ArenaDurations.short,
            curve: Curves.easeOutCubic,
            width: i == current ? 60 : 22,
            height: 5,
            margin: const EdgeInsets.only(right: ArenaSpacing.sm),
            decoration: BoxDecoration(
              color: i == current ? ArenaColors.signalBlue : ArenaColors.steel,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
