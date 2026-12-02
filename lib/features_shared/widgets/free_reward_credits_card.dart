import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

/// Carte « Compétitions gratuites avec récompense » : solde restant + règle
/// pour en regagner. À 0, le message explique comment en regagner.
///
/// [consumeHint] : sur l'écran d'inscription à une gratuite avec récompense,
/// rappelle que l'inscription consomme 1 crédit.
class FreeRewardCreditsCard extends StatelessWidget {
  const FreeRewardCreditsCard({
    required this.balance,
    this.consumeHint = false,
    this.onGift,
    this.onHistory,
    super.key,
  });

  final int balance;
  final bool consumeHint;

  /// Bouton « Offrir à un ami » (affiché si non null et solde > 0).
  final VoidCallback? onGift;

  /// Lien « Voir l'historique » (affiché si non null).
  final VoidCallback? onHistory;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final empty = balance <= 0;
    final accent = empty ? ArenaColors.statusWarn : ArenaColors.statusOk;

    return ArenaSurface(
      accent: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ArenaIconTile(
                icon: Icons.card_giftcard_outlined,
                color: accent,
                size: 44,
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.freeCreditsTitle, style: ArenaText.section),
                    Text(
                      l10n.freeCreditsBalance(empty ? 0 : balance),
                      style: ArenaText.h3.copyWith(color: accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            empty
                ? l10n.freeCreditsEmpty
                : consumeHint
                    ? l10n.freeCreditsWillConsume
                    : l10n.freeCreditsHowTo,
            style: ArenaText.bodyMuted,
          ),
          if (onGift != null && !empty) ...[
            const SizedBox(height: ArenaSpacing.md),
            ArenaButton(
              label: l10n.freeCreditsGiftButton,
              variant: ArenaButtonVariant.secondary,
              fullWidth: true,
              onPressed: onGift,
            ),
          ],
          if (onHistory != null) ...[
            const SizedBox(height: ArenaSpacing.sm),
            ArenaButton(
              label: l10n.freeCreditsHistoryLink,
              variant: ArenaButtonVariant.ghost,
              fullWidth: true,
              onPressed: onHistory,
            ),
          ],
        ],
      ),
    );
  }
}
