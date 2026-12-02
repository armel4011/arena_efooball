import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Maps the match status onto the four-step v2 progress indicator.
///
/// Steps follow the v2 mockup (`docs/arena_v2.html` line 799+) :
///   1 — Code room  (HOME shares the code)
///   2 — Adversaire rejoint  (AWAY confirms in the room)
///   3 — Match en cours  (recording / score submission)
///   4 — Score validé  (terminal : completed / disputed / forfeited)
enum MatchStep {
  /// Étape 0 — synchronisation : les deux joueurs confirment que leur jeu est
  /// ouvert avant que le processus démarre (aucune barre active).
  sync(0),
  codeRoom(1),
  opponentJoining(2),
  matchInProgress(3),
  result(4);

  const MatchStep(this.number);

  final int number;

  String labelOf(AppLocalizations l10n) => switch (this) {
        MatchStep.sync => 'Synchronisation',
        MatchStep.codeRoom => l10n.matchStepCodeRoom,
        MatchStep.opponentJoining => l10n.matchStepOpponentJoining,
        MatchStep.matchInProgress => l10n.matchStepInProgress,
        MatchStep.result => l10n.matchStepResult,
      };

  /// Déduit l'étape depuis l'ÉTAT RÉEL du match (pas seulement le statut) :
  /// le statut `ready` est mort (le flux passe `scheduled` → `in_progress`),
  /// donc l'étape 2 « adversaire rejoint » ne s'activait jamais. On la déduit
  /// désormais de signaux concrets :
  ///   1 — Code room     : prépa HOME, code pas encore partagé.
  ///   2 — Adversaire rejoint : code partagé OU match démarré mais un seul
  ///       joueur a posé son nom d'équipe (l'autre n'a pas encore rejoint).
  ///   3 — Match en cours : les DEUX ont rejoint (noms d'équipe posés) / score.
  ///   4 — Résultat       : terminal.
  static MatchStep fromMatch(ArenaMatch m) {
    final codeShared = m.roomCode?.trim().isNotEmpty ?? false;
    final bothJoined = (m.player1TeamName?.trim().isNotEmpty ?? false) &&
        (m.player2TeamName?.trim().isNotEmpty ?? false);
    return switch (m.status) {
      MatchStatus.pending || MatchStatus.scheduled || MatchStatus.ready =>
        codeShared ? MatchStep.opponentJoining : MatchStep.codeRoom,
      MatchStatus.inProgress =>
        bothJoined ? MatchStep.matchInProgress : MatchStep.opponentJoining,
      MatchStatus.scorePending || MatchStatus.awaitingValidation =>
        MatchStep.matchInProgress,
      MatchStatus.completed ||
      MatchStatus.disputed ||
      MatchStatus.forfeited ||
      MatchStatus.cancelled =>
        MatchStep.result,
    };
  }
}

class StepIndicator extends StatelessWidget {
  const StepIndicator({required this.step, super.key});

  final MatchStep step;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(4, (i) {
        final active = i + 1 <= step.number;
        return Expanded(
          child: Container(
            margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
            height: 5,
            decoration: BoxDecoration(
              color: active ? null : ArenaColors.borderHi,
              gradient:
                  active ? ArenaUltra.button(ArenaColors.signalBlue) : null,
              borderRadius: BorderRadius.circular(3),
              boxShadow: active && i + 1 == step.number
                  ? ArenaUltra.glow(ArenaColors.signalBlue)
                  : null,
            ),
          ),
        );
      }),
    );
  }
}

class StepLabel extends StatelessWidget {
  const StepLabel({required this.step, super.key});

  final MatchStep step;

  /// `ÉTAPE 01/04` à gauche, nom de l'étape à droite.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final n = step.number.toString().padLeft(2, '0');
    return Row(
      children: [
        Text(
          '${l10n.matchStepWord} $n/04',
          style: ArenaText.section.copyWith(color: ArenaColors.signalBlue),
        ),
        const SizedBox(width: ArenaSpacing.md),
        Expanded(
          child: Text(
            step.labelOf(l10n),
            textAlign: TextAlign.end,
            style: ArenaText.bodyMuted,
          ),
        ),
      ],
    );
  }
}
