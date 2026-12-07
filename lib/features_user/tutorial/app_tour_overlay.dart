import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Une étape de la visite guidée : l'onglet présenté (index de la barre de
/// navigation) et ses textes. `tab == null` → carte de fin, centrée, sans
/// surbrillance.
class AppTourStep {
  const AppTourStep({
    required this.icon,
    required this.title,
    required this.body,
    this.tab,
  });

  final int? tab;
  final IconData icon;
  final String title;
  final String body;
}

/// Issue de la visite : terminée normalement, terminée en demandant le
/// guide « Comment ça marche », ou passée.
enum AppTourResult { done, openGuide, skipped }

/// Les 5 étapes : un onglet par écran principal, puis la carte de fin.
List<AppTourStep> appTourSteps(AppLocalizations l10n) => [
      AppTourStep(
        tab: 0,
        icon: Icons.home_outlined,
        title: l10n.tourStepHomeTitle,
        body: l10n.tourStepHomeBody,
      ),
      AppTourStep(
        tab: 1,
        icon: Icons.sports_esports_outlined,
        title: l10n.tourStepCompetitionsTitle,
        body: l10n.tourStepCompetitionsBody,
      ),
      AppTourStep(
        tab: 2,
        icon: Icons.chat_bubble_outline,
        title: l10n.tourStepMessagesTitle,
        body: l10n.tourStepMessagesBody,
      ),
      AppTourStep(
        tab: 3,
        icon: Icons.person_outline,
        title: l10n.tourStepProfileTitle,
        body: l10n.tourStepProfileBody,
      ),
      AppTourStep(
        icon: Icons.emoji_events_outlined,
        title: l10n.tourFinishTitle,
        body: l10n.tourFinishBody,
      ),
    ];

/// Ouvre la visite guidée par-dessus l'écran principal.
///
/// [onShowTab] bascule l'onglet présenté sous le voile ; [targetRect]
/// renvoie la zone (coordonnées globales) de l'onglet à mettre en
/// surbrillance, ou `null` si elle n'est pas mesurable.
Future<AppTourResult> showAppTour(
  BuildContext context, {
  required ValueChanged<int> onShowTab,
  required Rect? Function(int tab) targetRect,
}) async {
  final result = await Navigator.of(context).push<AppTourResult>(
    PageRouteBuilder<AppTourResult>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: ArenaDurations.medium,
      reverseTransitionDuration: ArenaDurations.short,
      pageBuilder: (_, __, ___) => AppTourOverlay(
        onShowTab: onShowTab,
        targetRect: targetRect,
      ),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
  return result ?? AppTourResult.skipped;
}

/// Voile sombre percé autour de l'onglet présenté + bulle explicative.
class AppTourOverlay extends StatefulWidget {
  const AppTourOverlay({
    required this.onShowTab,
    required this.targetRect,
    super.key,
  });

  final ValueChanged<int> onShowTab;
  final Rect? Function(int tab) targetRect;

  @override
  State<AppTourOverlay> createState() => _AppTourOverlayState();
}

class _AppTourOverlayState extends State<AppTourOverlay> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showCurrentTab());
  }

  void _showCurrentTab() {
    if (!mounted) return;
    final steps = appTourSteps(AppLocalizations.of(context));
    final tab = steps[_index].tab;
    if (tab != null) widget.onShowTab(tab);
  }

  void _next(int total) {
    if (_index >= total - 1) {
      Navigator.of(context).pop(AppTourResult.done);
      return;
    }
    setState(() => _index++);
    _showCurrentTab();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final steps = appTourSteps(l10n);
    final step = steps[_index];
    final isLast = _index == steps.length - 1;
    final hole = step.tab == null ? null : widget.targetRect(step.tab!);

    final card = _TourCard(
      step: step,
      progress: l10n.tourProgress(_index + 1, steps.length),
      isLast: isLast,
      onNext: () => _next(steps.length),
      onSkip: () => Navigator.of(context).pop(AppTourResult.skipped),
      onGuide: () => Navigator.of(context).pop(AppTourResult.openGuide),
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(AppTourResult.skipped);
      },
      child: Material(
        type: MaterialType.transparency,
        // Hauteur réelle de la zone de dessin (et non celle déclarée par
        // MediaQuery) : la bulle se cale juste au-dessus de l'onglet.
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              // Le voile absorbe les touches : on avance avec les boutons.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: CustomPaint(painter: _VeilPainter(hole: hole)),
                ),
              ),
              if (hole == null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(ArenaSpacing.xxl),
                    child: card,
                  ),
                )
              else
                Positioned(
                  left: ArenaSpacing.lg,
                  right: ArenaSpacing.lg,
                  bottom: (constraints.maxHeight - hole.top + ArenaSpacing.lg)
                      .clamp(ArenaSpacing.lg, constraints.maxHeight),
                  child: card,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.step,
    required this.progress,
    required this.isLast,
    required this.onNext,
    required this.onSkip,
    required this.onGuide,
  });

  final AppTourStep step;
  final String progress;
  final bool isLast;
  final VoidCallback onNext;
  final VoidCallback onSkip;
  final VoidCallback onGuide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: ArenaColors.graphite,
          borderRadius: BorderRadius.circular(ArenaRadius.xl),
          border: Border.all(color: ArenaColors.signalBlue, width: 1.2),
          boxShadow: ArenaUltra.relief,
        ),
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.xl),
          child: AnimatedSwitcher(
            duration: ArenaDurations.short,
            child: Column(
              key: ValueKey(step.title),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(step.icon, color: ArenaColors.signalBlue, size: 26),
                    const SizedBox(width: ArenaSpacing.md),
                    Expanded(child: Text(step.title, style: ArenaText.h2)),
                    Text(progress, style: ArenaText.monoSmall),
                  ],
                ),
                const SizedBox(height: ArenaSpacing.md),
                Text(step.body, style: ArenaText.body),
                const SizedBox(height: ArenaSpacing.xl),
                if (isLast) ...[
                  ArenaButton(
                    label: l10n.tourSeeGuide,
                    icon: Icons.menu_book_outlined,
                    fullWidth: true,
                    onPressed: onGuide,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  ArenaButton(
                    label: l10n.tourDone,
                    variant: ArenaButtonVariant.ghost,
                    fullWidth: true,
                    onPressed: onNext,
                  ),
                ] else
                  Row(
                    children: [
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: ArenaColors.silver,
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: onSkip,
                        child: Text(l10n.tourSkip),
                      ),
                      const Spacer(),
                      ArenaButton(label: l10n.tourNext, onPressed: onNext),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Voile plein écran, percé d'un rectangle arrondi autour de [hole].
class _VeilPainter extends CustomPainter {
  const _VeilPainter({required this.hole});

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final veil = Path()..addRect(Offset.zero & size);
    final h = hole;
    final cut = h == null
        ? null
        : RRect.fromRectAndRadius(
            h.inflate(4),
            const Radius.circular(ArenaRadius.xl),
          );
    if (cut != null) {
      veil
        ..addRRect(cut)
        ..fillType = PathFillType.evenOdd;
    }
    canvas.drawPath(
      veil,
      Paint()..color = ArenaColors.void_.withValues(alpha: 0.82),
    );
    if (cut != null) {
      canvas.drawRRect(
        cut,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ArenaColors.signalBlue,
      );
    }
  }

  @override
  bool shouldRepaint(_VeilPainter old) => old.hole != hole;
}
