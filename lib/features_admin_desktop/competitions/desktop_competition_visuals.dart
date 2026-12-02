import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:fluent_ui/fluent_ui.dart';

// competitionFormatLabel vit désormais dans features_shared/admin — ré-exporté
// ici pour que les appelants desktop existants restent inchangés.
export 'package:arena/features_shared/admin/competition_labels.dart'
    show competitionFormatLabel;

/// Visuel d'un statut de compétition pour les écrans desktop : libellé
/// court + couleur d'accent. Mutualisé entre la liste, le détail et le
/// header pour garder une seule source de vérité.
class DesktopStatusVisual {
  const DesktopStatusVisual({required this.label, required this.color});

  final String label;
  final Color color;
}

/// Couleur + libellé pour un [CompetitionStatus].
DesktopStatusVisual competitionStatusVisual(CompetitionStatus status) {
  switch (status) {
    case CompetitionStatus.ongoing:
      return const DesktopStatusVisual(
        label: 'LIVE',
        color: ArenaColors.neonRed,
      );
    case CompetitionStatus.registrationOpen:
      return const DesktopStatusVisual(
        label: 'À VENIR',
        color: ArenaColors.signalBlue,
      );
    case CompetitionStatus.registrationClosed:
      return const DesktopStatusVisual(
        label: 'INSCRIPTIONS CLOSES',
        color: ArenaColors.statusWarn,
      );
    case CompetitionStatus.toReprogram:
      return const DesktopStatusVisual(
        label: 'À REPROGRAMMER',
        color: ArenaColors.statusWarn,
      );
    case CompetitionStatus.draft:
      return const DesktopStatusVisual(
        label: 'BROUILLON',
        color: ArenaColors.statusWarn,
      );
    case CompetitionStatus.completed:
      return const DesktopStatusVisual(
        label: 'TERMINÉ',
        color: ArenaColors.silver,
      );
    case CompetitionStatus.cancelled:
      return const DesktopStatusVisual(
        label: 'ANNULÉ',
        color: ArenaColors.neonRed,
      );
  }
}

/// Couleur + libellé pour un [MatchStatus].
DesktopStatusVisual matchStatusVisual(MatchStatus status) {
  switch (status) {
    case MatchStatus.inProgress:
    case MatchStatus.scorePending:
      return const DesktopStatusVisual(
        label: 'EN COURS',
        color: ArenaColors.neonRed,
      );
    case MatchStatus.completed:
      return const DesktopStatusVisual(
        label: 'VALIDÉ',
        color: ArenaColors.statusOk,
      );
    case MatchStatus.disputed:
      return const DesktopStatusVisual(
        label: 'LITIGE',
        color: ArenaColors.statusWarn,
      );
    case MatchStatus.cancelled:
    case MatchStatus.forfeited:
      return const DesktopStatusVisual(
        label: 'ANNULÉ',
        color: ArenaColors.silver,
      );
    case MatchStatus.awaitingValidation:
      return const DesktopStatusVisual(
        label: 'VALIDATION',
        color: ArenaColors.statusWarn,
      );
    case MatchStatus.pending:
    case MatchStatus.scheduled:
    case MatchStatus.ready:
      return const DesktopStatusVisual(
        label: 'EN ATTENTE',
        color: ArenaColors.silver,
      );
  }
}

/// Visuel d'ambiance d'un jeu.
String desktopGameVisual(GameType game) => switch (game) {
      GameType.efootball => ArenaVisuals.football,
      GameType.draughts => ArenaVisuals.draughts,
      GameType.eaSportsFc => ArenaVisuals.mobileFc,
      GameType.dreamLeague => ArenaVisuals.dreamLeague,
      GameType.chess => ArenaVisuals.chess,
    };

/// Petit badge coloré (pastille + libellé) réutilisé dans les tableaux
/// desktop pour signaler le statut d'une ligne.
class DesktopStatusBadge extends StatelessWidget {
  const DesktopStatusBadge({required this.visual, super.key});

  final DesktopStatusVisual visual;

  @override
  Widget build(BuildContext context) {
    final filled = _filled;
    final c = visual.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: filled ? null : ArenaColors.blackPure.withValues(alpha: 0.45),
        gradient: filled ? ArenaUltra.button(c) : null,
        borderRadius: BorderRadius.circular(999),
        border: filled ? null : Border.all(color: c.withValues(alpha: 0.75)),
      ),
      child: Text(
        visual.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: ArenaText.badge.copyWith(
          color: filled ? ArenaColors.bone : c,
          fontSize: 10.5,
        ),
      ),
    );
  }

  /// Un statut « en direct » est plein, les autres sont au trait.
  bool get _filled => visual.label == 'LIVE' || visual.label == 'EN COURS';
}
