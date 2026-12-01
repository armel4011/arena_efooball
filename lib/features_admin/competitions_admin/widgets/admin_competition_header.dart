import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/features_admin/competitions_admin/widgets/competition_form_widgets.dart'
    show adminGameVisual;
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Bannière haut de la page admin compétition : badge de statut, ID court,
/// nom + capacité + cagnotte. Visuel par jeu (eFoot / Dames / FC).
class AdminCompetitionHeader extends StatelessWidget {
  const AdminCompetitionHeader({required this.competition, super.key});
  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,###', 'fr_FR');
    final pool =
        fmt.format(competition.prizePoolLocal.round()).replaceAll(',', ' ');

    return Stack(
      children: [
        Positioned.fill(
          child: ArenaVisual(
            asset: adminGameVisual(competition.game),
            veil: ArenaVeil.bottom,
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: ArenaBadge(
                        label: _statusLabel(competition.status),
                        variant: _statusBadgeVariant(competition.status),
                      ),
                    ),
                  ),
                  const SizedBox(width: ArenaSpacing.sm),
                  Text(
                    '#${competition.id.substring(0, 8).toUpperCase()}',
                    style: ArenaText.mono,
                  ),
                ],
              ),
              const SizedBox(height: 72),
              ArenaChromeText(
                competition.name.toUpperCase(),
                style: ArenaText.display.copyWith(fontSize: 52),
              ),
              const SizedBox(height: ArenaSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ArenaKpiTile(
                      value: '${competition.currentPlayers}'
                          '/${competition.maxPlayers}',
                      label: 'inscrits',
                    ),
                  ),
                  if (competition.prizePoolLocal > 0) ...[
                    const SizedBox(width: ArenaSpacing.sm),
                    Expanded(
                      flex: 2,
                      child: ArenaKpiTile(
                        value: '$pool ${competition.prizePoolCurrency ?? competition.registrationCurrency}',
                        label: 'Cagnotte',
                        color: ArenaColors.gold,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _statusLabel(CompetitionStatus s) {
    switch (s) {
      case CompetitionStatus.ongoing:
        return 'LIVE';
      case CompetitionStatus.registrationOpen:
        return 'INSCRIPTIONS';
      case CompetitionStatus.registrationClosed:
        return 'INSCRIPTIONS CLOSES';
      case CompetitionStatus.toReprogram:
        return 'À REPROGRAMMER';
      case CompetitionStatus.draft:
        return 'DRAFT';
      case CompetitionStatus.completed:
        return 'TERMINÉ';
      case CompetitionStatus.cancelled:
        return 'ANNULÉ';
    }
  }

  static ArenaBadgeVariant _statusBadgeVariant(CompetitionStatus s) {
    switch (s) {
      case CompetitionStatus.ongoing:
        return ArenaBadgeVariant.live;
      case CompetitionStatus.registrationOpen:
        return ArenaBadgeVariant.info;
      case CompetitionStatus.completed:
        return ArenaBadgeVariant.success;
      case CompetitionStatus.cancelled:
        return ArenaBadgeVariant.danger;
      case CompetitionStatus.draft:
      case CompetitionStatus.registrationClosed:
      case CompetitionStatus.toReprogram:
        return ArenaBadgeVariant.warn;
    }
  }
}
