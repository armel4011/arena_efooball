import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_admin/competitions_admin/widgets/competition_form_widgets.dart';
import 'package:arena/features_shared/admin/competition_draft.dart' show prizeBlocks;
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:flutter/material.dart';

/// Étape 3 du wizard — répartition des récompenses : nombre de récompensés,
/// montant par place (top 4) et par bloc (5-8 … 65-128), total cagnotte.
///
/// Présentation pure : le calcul du total et la redistribution restent dans le
/// State du wizard (passés via [shareTotal] / [onRewardedCountChanged]).
class WizardStepPrizes extends StatelessWidget {
  const WizardStepPrizes({
    required this.rewardedCount,
    required this.currency,
    required this.topShareCtrls,
    required this.blockShareCtrls,
    required this.shareTotal,
    required this.noReward,
    required this.savedTemplateCount,
    required this.onRewardedCountChanged,
    required this.onNoRewardChanged,
    required this.onChanged,
    required this.onSaveTemplate,
    required this.onOpenLibrary,
    super.key,
  });

  final int rewardedCount;
  final String currency;
  final List<TextEditingController> topShareCtrls;
  final List<TextEditingController> blockShareCtrls;
  final int shareTotal;

  /// Compétition sans aucune récompense (amicale) → masque le barème.
  final bool noReward;
  final ValueChanged<bool> onNoRewardChanged;

  /// Nombre de barèmes enregistrés (affiché sur le bouton « Modèles »).
  final int savedTemplateCount;
  final ValueChanged<int> onRewardedCountChanged;
  final VoidCallback onChanged;
  final VoidCallback onSaveTemplate;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final topCount = rewardedCount < 4 ? rewardedCount : 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ArenaNotice(
          color: ArenaColors.signalBlue,
          message: noReward
              ? 'ℹ Compétition amicale : aucune récompense. La cagnotte '
              'reste à 0.'
              : 'ℹ Saisis le montant attribué à chaque place — en $currency. '
              'La cagnotte de la compétition est la somme de ces montants.',
        ),
        const SizedBox(height: ArenaSpacing.sm),
        ArenaSurface(
          padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: noReward,
            onChanged: onNoRewardChanged,
            title: Text('Aucune récompense', style: ArenaText.h3),
            subtitle: Text(
              'Compétition amicale, sans gain (cagnotte 0).',
              style: ArenaTypography.bodySmall,
            ),
          ),
        ),
        if (!noReward) ...[
          const SizedBox(height: ArenaSpacing.sm),
          Row(
            children: [
              Expanded(
                child: ArenaButton(
                  label: 'Enregistrer le barème',
                  icon: Icons.bookmark_add_outlined,
                  variant: ArenaButtonVariant.secondary,
                  fullWidth: true,
                  onPressed: onSaveTemplate,
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: ArenaButton(
                  label: 'Modèles ($savedTemplateCount)',
                  icon: Icons.folder_open_outlined,
                  variant: ArenaButtonVariant.secondary,
                  fullWidth: true,
                  onPressed: savedTemplateCount > 0 ? onOpenLibrary : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.md),
          Text('Nombre de récompensés', style: ArenaTypography.labelMedium),
          const SizedBox(height: ArenaSpacing.xs),
          RewardedCountPicker(
            current: rewardedCount,
            onChanged: onRewardedCountChanged,
          ),
          const SizedBox(height: ArenaSpacing.lg),
          // Places 1 à 4 : une ligne individuelle modifiable chacune.
          for (var i = 0; i < topCount; i++) ...[
            ShareRow(
              position: i,
              controller: topShareCtrls[i],
              onChanged: onChanged,
            ),
            const SizedBox(height: ArenaSpacing.sm),
          ],
          // Blocs 5-8 / 9-16 / 17-32 / 33-64 : un montant par place, saisi 1×.
          for (var b = 0; b < prizeBlocks.length; b++)
            if (rewardedCount >= prizeBlocks[b].lastRank) ...[
              BlockShareRow(
                block: prizeBlocks[b],
                controller: blockShareCtrls[b],
                onChanged: onChanged,
              ),
              const SizedBox(height: ArenaSpacing.sm),
            ],
          const SizedBox(height: ArenaSpacing.md),
          ShareTotalCard(total: shareTotal, currency: currency),
        ],
      ],
    );
  }
}
