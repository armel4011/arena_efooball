import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// PHASE 7 — recording-blocked landing page.
///
/// Shown when the system-overlay permission, foreground services or
/// battery-saver block the screen recorder. The user has two ways out:
/// fix the OS settings and retry, or forfeit the match. Reproduces
/// `arena_v2.html` #18 — danger-card cause + numbered solution list +
/// retry / forfeit / contact CTAs.
///
/// Maps to screen #18 of `arena_v2.html`.
class RecordingErrorPage extends StatelessWidget {
  const RecordingErrorPage({
    this.cause = 'SYSTEM_ALERT_WINDOW',
    this.onRetry,
    this.onForfeit,
    this.onContactSupport,
    super.key,
  });

  final String cause;
  final VoidCallback? onRetry;
  final VoidCallback? onForfeit;
  final VoidCallback? onContactSupport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final solutions = <String>[
      l10n.recordingErrorSolutionStep1,
      l10n.recordingErrorSolutionStep2,
      l10n.recordingErrorSolutionStep3,
      l10n.recordingErrorSolutionStep4,
    ];
    return Scaffold(
      appBar: ArenaAppBar(title: l10n.recordingErrorAppBarTitle),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        intensity: 0.2,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(ArenaSpacing.lg),
            children: [
              const MatchRingIcon(
                icon: Icons.videocam_off,
                color: ArenaColors.neonRed,
                size: 220,
              ).animate().fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.md),
              ArenaChromeText(
                l10n.recordingErrorHeadline,
                textAlign: TextAlign.center,
                style: ArenaText.display.copyWith(fontSize: 46),
                color: ArenaColors.neonRed,
                fit: true,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Text(
                l10n.recordingErrorAntiCheatNotice,
                textAlign: TextAlign.center,
                style: ArenaText.bodyMuted.copyWith(fontSize: 13),
              ),
              const SizedBox(height: ArenaSpacing.lg),
              _CauseCard(cause: cause)
                  .animate(delay: 100.ms)
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.lg),
              ArenaSectionTitle(l10n.recordingErrorSolutionsLabel),
              const SizedBox(height: ArenaSpacing.sm),
              _SolutionsCard(solutions: solutions)
                  .animate(delay: 200.ms)
                  .fadeIn(duration: ArenaDurations.medium),
              const SizedBox(height: ArenaSpacing.xl),
              ArenaButton(
                label: l10n.recordingErrorRetryButton,
                fullWidth: true,
                size: ArenaButtonSize.large,
                onPressed: onRetry ?? () => Navigator.maybePop(context),
              ),
              const SizedBox(height: ArenaSpacing.sm),
              ArenaButton(
                label: l10n.recordingErrorForfeitButton,
                variant: ArenaButtonVariant.danger,
                fullWidth: true,
                onPressed: onForfeit,
              ),
              const SizedBox(height: ArenaSpacing.lg),
              Center(
                child: TextButton(
                  onPressed: onContactSupport,
                  child: Text(
                    l10n.recordingErrorContactSupport,
                    style:
                        ArenaText.body.copyWith(color: ArenaColors.signalBlue),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CauseCard extends StatelessWidget {
  const _CauseCard({required this.cause});
  final String cause;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ArenaNotice(
      color: ArenaColors.neonRed,
      title: l10n.recordingErrorCauseTitle,
      child: Text.rich(
        TextSpan(
          style: ArenaText.body.copyWith(fontSize: 13),
          children: [
            TextSpan(text: l10n.recordingErrorCausePermissionPrefix),
            TextSpan(text: cause, style: ArenaText.mono),
            TextSpan(text: l10n.recordingErrorCausePermissionSuffix),
          ],
        ),
      ),
    );
  }
}

class _SolutionsCard extends StatelessWidget {
  const _SolutionsCard({required this.solutions});
  final List<String> solutions;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < solutions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
            child: ArenaSurface(
              padding: const EdgeInsets.symmetric(
                horizontal: ArenaSpacing.lg,
                vertical: ArenaSpacing.sm,
              ),
              child: Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 36),
                    child: Text(
                      '${i + 1}',
                      style: ArenaText.bigNumber
                          .copyWith(color: ArenaColors.signalBlue),
                    ),
                  ),
                  Expanded(
                    child: Text(solutions[i], style: ArenaText.body),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
