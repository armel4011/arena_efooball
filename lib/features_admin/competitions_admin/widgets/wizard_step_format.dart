import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/features_admin/competitions_admin/widgets/competition_form_widgets.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Étape 2 du wizard — format / capacité / auto-management / intervalles.
class WizardStepFormat extends StatelessWidget {
  const WizardStepFormat({
    required this.format,
    required this.maxPlayers,
    required this.autoGenerateBracket,
    required this.matchIntervalMinutes,
    required this.thirdPlaceMatch,
    required this.roundIntervalsCtrl,
    required this.groupCountCtrl,
    required this.qualifiersPerGroupCtrl,
    required this.isEditing,
    required this.onFormatChanged,
    required this.onMaxPlayersChanged,
    required this.onAutoGenerateChanged,
    required this.onMatchIntervalChanged,
    required this.onThirdPlaceChanged,
    required this.onChanged,
    super.key,
  });

  final TournamentFormat format;
  final int maxPlayers;
  final bool autoGenerateBracket;
  final int matchIntervalMinutes;
  final bool thirdPlaceMatch;
  final TextEditingController roundIntervalsCtrl;
  final TextEditingController groupCountCtrl;
  final TextEditingController qualifiersPerGroupCtrl;
  final bool isEditing;
  final ValueChanged<TournamentFormat> onFormatChanged;
  final ValueChanged<int> onMaxPlayersChanged;
  final ValueChanged<bool> onAutoGenerateChanged;
  final ValueChanged<int> onMatchIntervalChanged;
  final ValueChanged<bool> onThirdPlaceChanged;
  final VoidCallback onChanged;

  Widget _lockable(Widget child) {
    if (!isEditing) return child;
    return IgnorePointer(
      child: Opacity(opacity: 0.45, child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isEditing) ...[
          const ArenaNotice(
            color: ArenaColors.signalBlue,
            message: 'ℹ Format et capacité ne sont pas modifiables après '
                'création — ils conditionnent le bracket déjà calculé.',
          ),
          const SizedBox(height: ArenaSpacing.md),
        ],
        Text('Format du tournoi', style: ArenaTypography.labelMedium),
        const SizedBox(height: ArenaSpacing.xs),
        _lockable(FormatPicker(current: format, onChanged: onFormatChanged)),
        const SizedBox(height: ArenaSpacing.md),
        Text('Nombre de joueurs max', style: ArenaTypography.labelMedium),
        const SizedBox(height: ArenaSpacing.xs),
        _lockable(
          MaxPlayersPicker(
            current: maxPlayers,
            onChanged: onMaxPlayersChanged,
          ),
        ),
        if (format != TournamentFormat.roundRobin) ...[
          const SizedBox(height: ArenaSpacing.lg),
          ArenaSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: ArenaSpacing.lg,
              vertical: ArenaSpacing.sm,
            ),
            child: SwitchListTile.adaptive(
              value: thirdPlaceMatch,
              onChanged: onThirdPlaceChanged,
              title: Text(
                '🥉 Activer le match de classement (3e place)',
                style: ArenaText.h3,
              ),
              subtitle: Text(
                'Ajoute une petite finale opposant les 2 perdants des '
                'demi-finales pour départager la 3e place.',
                style: ArenaTypography.bodySmall,
              ),
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
        const SizedBox(height: ArenaSpacing.lg),
        const ArenaSectionTitle(
          'Gestion automatique',
          color: ArenaColors.neonRed,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        Text(
          'Le bracket est généré + le scheduling des rounds se fait sans '
          'intervention quand toutes les places sont prises.',
          style: ArenaTypography.bodySmall,
        ),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaSurface(
          padding: const EdgeInsets.symmetric(
            horizontal: ArenaSpacing.lg,
            vertical: ArenaSpacing.sm,
          ),
          child: SwitchListTile.adaptive(
            value: autoGenerateBracket,
            onChanged: onAutoGenerateChanged,
            title: Text('Bracket auto', style: ArenaText.h3),
            subtitle: Text(
              'Génère le bracket dès que les inscriptions atteignent le quota.',
              style: ArenaTypography.bodySmall,
            ),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(height: ArenaSpacing.md),
        Text('Intervalle entre rounds (défaut)', style: ArenaTypography.labelMedium),
        const SizedBox(height: ArenaSpacing.xs),
        MatchIntervalPicker(
          current: matchIntervalMinutes,
          onChanged: onMatchIntervalChanged,
        ),
        const SizedBox(height: ArenaSpacing.md),
        Text(
          'Intervalles personnalisés par round',
          style: ArenaTypography.labelMedium,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        Text(
          'Liste de minutes séparées par virgules (1 par round). Ex. : '
          '30,60,120,1440 = round1 → 30min, round2 → 1h, etc. Laisser vide '
          "pour utiliser l'intervalle par défaut.",
          style: ArenaTypography.bodySmall,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        ArenaTextField(
          controller: roundIntervalsCtrl,
          hint: 'Ex. 30,60,120,1440 (vide = défaut)',
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9, ]')),
          ],
          onChanged: (_) => onChanged(),
        ),
        if (format == TournamentFormat.groupsThenKnockout) ...[
          const SizedBox(height: ArenaSpacing.lg),
          const ArenaSectionTitle(
            'Config groupes',
            color: ArenaColors.neonRed,
          ),
          const SizedBox(height: ArenaSpacing.xs),
          Text(
            'Nombre de groupes + qualifiés par groupe pour la phase '
            'knockout qui suit.',
            style: ArenaTypography.bodySmall,
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Groupes', style: ArenaTypography.labelMedium),
                    const SizedBox(height: 4),
                    ArenaTextField(
                      controller: groupCountCtrl,
                      hint: '4',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: (_) => onChanged(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Qualifiés / groupe', style: ArenaTypography.labelMedium),
                    const SizedBox(height: 4),
                    ArenaTextField(
                      controller: qualifiersPerGroupCtrl,
                      hint: '2',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      onChanged: (_) => onChanged(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
