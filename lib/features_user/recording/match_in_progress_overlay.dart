import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// PHASE 7 — visual stand-in for the in-game floating ARENA chip.
///
/// The actual native overlay (drawn over the game / eFootball with
/// `flutter_overlay_window`) lives in `recording/overlay/`. This page
/// matches `arena_v2.html` #17 — a 60×60 floating chip with the recording
/// timer and a long-press menu mocked at the bottom. It's primarily
/// reachable from the dev gallery so designers/QA can review the spec
/// without firing up a real game.
///
/// Maps to screen #17 of `arena_v2.html`.
class MatchInProgressOverlay extends StatelessWidget {
  const MatchInProgressOverlay({
    this.elapsed = const Duration(minutes: 24, seconds: 18),
    this.gameLabel = 'JEU DE DAMES',
    this.scoreLine = '2 - 1',
    this.matchPhase = "Mi-temps · 42'",
    super.key,
  });

  final Duration elapsed;
  final String gameLabel;
  final String scoreLine;
  final String matchPhase;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ArenaColors.void_,
      body: Stack(
        children: [
          const Positioned.fill(
            child: ArenaVisual(
              asset: ArenaVisuals.draughts,
              veil: ArenaVeil.bottom,
            ),
          ),
          _GameHud(
            gameLabel: gameLabel,
            scoreLine: scoreLine,
            matchPhase: matchPhase,
          ),
          Align(
            alignment: const Alignment(0.95, 0),
            child: _ArenaFloatingChip(elapsed: elapsed)
                .animate()
                .fadeIn(duration: ArenaDurations.medium)
                .slideX(begin: 0.2, end: 0, curve: Curves.easeOutCubic),
          ),
          const _LongPressMenu(),
        ],
      ),
    );
  }
}

class _GameHud extends StatelessWidget {
  const _GameHud({
    required this.gameLabel,
    required this.scoreLine,
    required this.matchPhase,
  });

  final String gameLabel;
  final String scoreLine;
  final String matchPhase;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          ArenaSpacing.lg,
          ArenaSpacing.lg,
          ArenaSpacing.lg,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ArenaChromeText(
              gameLabel,
              style: ArenaText.h1,
              color: ArenaColors.neonRed,
              textAlign: TextAlign.center,
              fit: true,
            ),
            ArenaChromeText(
              scoreLine,
              style: ArenaText.display.copyWith(fontSize: 112, height: 1.1),
              textAlign: TextAlign.center,
              fit: true,
            ),
            const SizedBox(height: ArenaSpacing.sm),
            Center(
              child: MatchPill(
                label: matchPhase,
                color: ArenaColors.silver,
                filled: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArenaFloatingChip extends StatelessWidget {
  const _ArenaFloatingChip({required this.elapsed});

  final Duration elapsed;

  String get _formatted {
    final m = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        gradient: ArenaUltra.button(ArenaColors.neonRed),
        shape: BoxShape.circle,
        boxShadow: ArenaUltra.glow(ArenaColors.neonRed),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'ARENA',
            style: ArenaText.badge.copyWith(
              color: ArenaColors.bone,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            _formatted,
            style: ArenaText.mono.copyWith(
              color: ArenaColors.bone,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LongPressMenu extends StatelessWidget {
  const _LongPressMenu();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: ArenaSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'LONG PRESS → MENU',
                  textAlign: TextAlign.center,
                  style: ArenaText.mono,
                ),
                const SizedBox(height: ArenaSpacing.md),
                ArenaButton(
                  label: l10n.matchOverlayContinue,
                  variant: ArenaButtonVariant.secondary,
                  size: ArenaButtonSize.large,
                  fullWidth: true,
                  onPressed: () => Navigator.maybePop(context),
                ),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaButton(
                  label: l10n.matchOverlayPauseRecording,
                  variant: ArenaButtonVariant.secondary,
                  size: ArenaButtonSize.large,
                  fullWidth: true,
                  onPressed: () {},
                ),
                const SizedBox(height: ArenaSpacing.sm),
                ArenaButton(
                  label: l10n.matchOverlayStopForfeit,
                  variant: ArenaButtonVariant.danger,
                  size: ArenaButtonSize.large,
                  fullWidth: true,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
