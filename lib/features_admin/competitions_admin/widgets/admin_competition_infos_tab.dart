import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/features_shared/admin/competition_labels.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Onglet INFOS — récapitulatif lecture-seule de la compétition pour
/// l'admin (jeu, format, capacité, dates, tarif, commission, description).
class AdminCompetitionInfosTab extends StatelessWidget {
  const AdminCompetitionInfosTab({required this.competition, super.key});
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(ArenaSpacing.lg),
      children: [
        ArenaRowGroup(
          children: [
            ArenaFactRow(
              mono: false,
              label: 'Jeu',
              value: competition.game.label,
            ),
            ArenaFactRow(
              mono: false,
              label: 'Format',
              value: competitionFormatLabel(competition.format),
            ),
            ArenaFactRow(
              mono: false,
              label: 'Joueurs',
              value: '${competition.currentPlayers}/${competition.maxPlayers}',
            ),
            ArenaFactRow(
              mono: false,
              label: 'Début',
              value: DateFormat('dd/MM/yyyy HH:mm').format(competition.startDate),
            ),
            if (competition.registrationFee > 0)
              ArenaFactRow(
                mono: false,
                label: 'Inscription',
                value: '${competition.registrationFee} '
                    '${competition.registrationCurrency}',
              ),
            ArenaFactRow(
              mono: false,
              label: 'Commission',
              value: '${competition.commissionPct.round()}%',
            ),
          ],
        ),
        const SizedBox(height: ArenaSpacing.lg),
        const ArenaSectionTitle('Gestion auto', color: ArenaColors.neonRed),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaRowGroup(
          children: [
            ArenaFactRow(
              mono: false,
              label: 'Bracket auto',
              value: competition.autoGenerateBracket
                  ? 'Activé — bracket généré au quota atteint'
                  : 'Désactivé — bracket manuel',
            ),
            ArenaFactRow(
              mono: false,
              label: 'Intervalle rounds',
              value: _intervalLabel(competition.matchIntervalMinutes),
            ),
            ArenaFactRow(
              mono: false,
              label: 'Inscriptions restantes',
              value: competition.spotsLeft == 0
                  ? '✓ quota atteint'
                  : '${competition.spotsLeft} places à pourvoir',
            ),
            ArenaFactRow(
              mono: false,
              label: 'À la une',
              value: competition.isPinned ? '📌 Épinglée' : 'Non épinglée',
            ),
          ],
        ),
        if (competition.description != null) ...[
          const SizedBox(height: ArenaSpacing.lg),
          const ArenaSectionTitle('Description', color: ArenaColors.neonRed),
          const SizedBox(height: ArenaSpacing.sm),
          Text(competition.description!, style: ArenaTypography.bodyMedium),
        ],
      ],
    );
  }

  // _formatLabel → competitionFormatLabel (features_shared/admin/competition_labels.dart)

  static String _intervalLabel(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes < 1440) return '${minutes ~/ 60} h';
    final d = minutes ~/ 1440;
    return d == 1 ? '1 jour' : '$d jours';
  }
}
