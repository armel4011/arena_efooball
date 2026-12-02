import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/game_settings_repository.dart';
import 'package:arena/features_shared/admin/competition_labels.dart';
import 'package:arena/features_shared/prize_ranks.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Widgets utilitaires du wizard de création de compétition (PHASE 11.A8).
/// Sortis du fichier `create_competition_page.dart` pour le faire passer
/// sous 1000 lignes — chacun ici est une présentation pure (input + onChange)
/// qui ne touche pas au state du wizard.

/// `prizeBlocks` (blocs de récompenses au-delà du top 4) vit désormais dans
/// `features_shared/admin/competition_draft.dart` (source unique partagée avec
/// le wizard desktop). Les consommateurs mobiles l'importent depuis là.

/// Libellé public du format de tournoi. Utilisé à la fois par
/// [FormatPicker] et par le rendu Review du wizard.
// formatLabel → competitionFormatLabel (features_shared/admin/competition_labels.dart)

/// Choix du jeu : seulement les jeux ACTIFS (réglage super-admin), plus le
/// jeu courant s'il a été désactivé depuis (marqué) — la création sur un jeu
/// désactivé est de toute façon refusée côté serveur.
class GamePicker extends ConsumerWidget {
  const GamePicker({required this.current, required this.onChanged, super.key});
  final GameType current;
  final ValueChanged<GameType> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = enabledGamesOf(ref);
    final games = [
      for (final g in GameType.values)
        if (enabled.contains(g) || g == current) g,
    ];
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        for (final g in games)
          AdminOptionChip(
            label: enabled.contains(g) ? g.label : '${g.label} (désactivé)',
            active: g == current,
            onTap: () => onChanged(g),
          ),
      ],
    );
  }
}

class FormatPicker extends StatelessWidget {
  const FormatPicker({
    required this.current,
    required this.onChanged,
    super.key,
  });
  final TournamentFormat current;
  final ValueChanged<TournamentFormat> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in TournamentFormat.values)
          Padding(
            padding: const EdgeInsets.only(bottom: ArenaSpacing.xs),
            child: ArenaButton(
              label: competitionFormatLabel(f).toUpperCase(),
              variant: f == current
                  ? ArenaButtonVariant.primary
                  : ArenaButtonVariant.secondary,
              fullWidth: true,
              onPressed: () => onChanged(f),
            ),
          ),
      ],
    );
  }
}

class MaxPlayersPicker extends StatelessWidget {
  const MaxPlayersPicker({
    required this.current,
    required this.onChanged,
    super.key,
  });
  final int current;
  final ValueChanged<int> onChanged;

  static const _options = [2, 4, 8, 16, 32, 64, 128, 256, 512, 1024];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        for (final n in _options)
          AdminOptionChip(
            label: '$n',
            active: n == current,
            onTap: () => onChanged(n),
          ),
      ],
    );
  }
}

class RewardedCountPicker extends StatelessWidget {
  const RewardedCountPicker({
    required this.current,
    required this.onChanged,
    super.key,
  });
  final int current;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        for (final n in kRewardedRankOptions)
          AdminOptionChip(
            label: '$n',
            active: n == current,
            onTap: () => onChanged(n),
          ),
      ],
    );
  }
}

class CurrencyPicker extends StatelessWidget {
  const CurrencyPicker({
    required this.current,
    required this.onChanged,
    super.key,
  });
  final String current;
  final ValueChanged<String> onChanged;

  // V1.0 : paiement d'inscription disponible UNIQUEMENT au Cameroun (XAF).
  // XOF / USD (autres pays) reviendront dans une version ultérieure.
  static const _options = ['XAF'];

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: current,
      isExpanded: true,
      dropdownColor: ArenaColors.carbon,
      style: ArenaText.body,
      items: [
        for (final c in _options)
          DropdownMenuItem(value: c, child: Text(c, style: ArenaText.body)),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// Puce de choix ULTRA+ : relief rouge si active, verre sinon.
class AdminOptionChip extends StatelessWidget {
  const AdminOptionChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.color = ArenaColors.neonRedDark,
    super.key,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: active,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ArenaRadius.round),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
          padding: const EdgeInsets.symmetric(
            horizontal: ArenaSpacing.lg,
            vertical: ArenaSpacing.sm,
          ),
          decoration: BoxDecoration(
            gradient: active ? ArenaUltra.button(color) : ArenaUltra.glass,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: active ? color : ArenaColors.borderHi),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: ArenaText.h3.copyWith(
                fontSize: 12,
                color: active ? null : ArenaColors.silver,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Visuel ULTRA+ du jeu.
String adminGameVisual(GameType g) => switch (g) {
      GameType.draughts => ArenaVisuals.draughts,
      GameType.eaSportsFc => ArenaVisuals.mobileFc,
      GameType.efootball => ArenaVisuals.football,
      GameType.dreamLeague => ArenaVisuals.dreamLeague,
      GameType.chess => ArenaVisuals.chess,
    };

class ShareRow extends StatelessWidget {
  const ShareRow({
    required this.position,
    required this.controller,
    required this.onChanged,
    super.key,
  });

  final int position;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${prizeRankEmoji(position)} ${prizeRankLabel(position)} place',
          style: ArenaTypography.labelMedium,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        ArenaTextField(
          controller: controller,
          hint: 'Montant',
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9]')),
            LengthLimitingTextInputFormatter(9),
          ],
          onChanged: (_) => onChanged(),
        ),
      ],
    );
  }
}

/// Ligne de configuration d'un bloc de places (5-8, 9-16, …) : une
/// seule saisie = le montant attribué à *chaque* place du bloc.
class BlockShareRow extends StatelessWidget {
  const BlockShareRow({
    required this.block,
    required this.controller,
    required this.onChanged,
    super.key,
  });

  final ({String label, int size, int lastRank}) block;
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('🏅 ${block.label} place', style: ArenaTypography.labelMedium),
        const SizedBox(height: 2),
        Text(
          'Montant attribué à chacune des ${block.size} places du bloc',
          style: ArenaTypography.bodySmall,
        ),
        const SizedBox(height: ArenaSpacing.xs),
        ArenaTextField(
          controller: controller,
          hint: 'Montant par place',
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9]')),
            LengthLimitingTextInputFormatter(9),
          ],
          onChanged: (_) => onChanged(),
        ),
      ],
    );
  }
}

class ShareTotalCard extends StatelessWidget {
  const ShareTotalCard({
    required this.total,
    required this.currency,
    super.key,
  });
  final int total;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,###', 'fr_FR');
    return ArenaSurface(
      accent: ArenaColors.statusOk,
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('🏆 Cagnotte totale', style: ArenaText.h3),
          const SizedBox(height: ArenaSpacing.xs),
          ArenaBigValue(
            fmt.format(total),
            unit: currency,
            color: ArenaColors.statusOk,
            size: 48,
          ),
        ],
      ),
    );
  }
}

class ReviewRow extends StatelessWidget {
  const ReviewRow({required this.label, required this.value, super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ArenaFactRow(label: label, value: value, mono: false);
  }
}

class PublishToggleCard extends StatelessWidget {
  const PublishToggleCard({
    required this.publishNow,
    required this.onChanged,
    super.key,
  });

  final bool publishNow;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final accent = publishNow ? ArenaColors.statusOk : ArenaColors.signalBlue;
    return ArenaSurface(
      accent: accent,
      onTap: () => onChanged(!publishNow),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  publishNow
                      ? '🚀 Publier maintenant'
                      : '💾 Sauver en brouillon',
                  style: ArenaText.section,
                ),
                const SizedBox(height: 4),
                Text(
                  publishNow
                      ? "Les inscriptions s'ouvrent immédiatement — "
                          'la compét. apparaît côté joueur avec le bouton '
                          "S'INSCRIRE."
                      : 'La compét. reste en brouillon — invisible côté '
                          'joueur. À publier plus tard depuis le détail '
                          'admin.',
                  style: ArenaTypography.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: ArenaSpacing.md),
          Switch.adaptive(
            value: publishNow,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// Picker d'intervalle entre rounds (Lot A — auto-management). Valeurs
/// rapides en minutes : 30 / 60 / 120 / 240 / 1440, plus une option
/// « Perso. » qui révèle un champ libre (n'importe quel nombre de minutes
/// > 0, ex. 45). Stocké tel quel dans `competitions.match_interval_minutes`.
class MatchIntervalPicker extends StatefulWidget {
  const MatchIntervalPicker({
    required this.current,
    required this.onChanged,
    super.key,
  });

  final int current;
  final ValueChanged<int> onChanged;

  static const _presets = <({int minutes, String label})>[
    (minutes: 30, label: '30 min'),
    (minutes: 60, label: '1 h'),
    (minutes: 120, label: '2 h'),
    (minutes: 240, label: '4 h'),
    (minutes: 1440, label: '1 jour'),
  ];

  static bool _isPreset(int minutes) =>
      _presets.any((o) => o.minutes == minutes);

  @override
  State<MatchIntervalPicker> createState() => _MatchIntervalPickerState();
}

class _MatchIntervalPickerState extends State<MatchIntervalPicker> {
  late final TextEditingController _customCtrl;
  late bool _customMode;

  @override
  void initState() {
    super.initState();
    // Mode perso pré-activé si la valeur courante n'est pas un preset (cas
    // édition d'une compétition créée avec un intervalle custom).
    _customMode = !MatchIntervalPicker._isPreset(widget.current);
    _customCtrl = TextEditingController(
      text: _customMode ? widget.current.toString() : '',
    );
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  void _applyCustom(String raw) {
    final n = int.tryParse(raw.trim());
    if (n != null && n > 0) widget.onChanged(n);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: ArenaSpacing.sm,
          runSpacing: ArenaSpacing.sm,
          children: [
            for (final opt in MatchIntervalPicker._presets)
              IntervalChip(
                label: opt.label,
                active: !_customMode && opt.minutes == widget.current,
                onTap: () {
                  setState(() => _customMode = false);
                  widget.onChanged(opt.minutes);
                },
              ),
            IntervalChip(
              label: 'Perso.',
              active: _customMode,
              onTap: () {
                setState(() => _customMode = true);
                _applyCustom(_customCtrl.text);
              },
            ),
          ],
        ),
        if (_customMode) ...[
          const SizedBox(height: ArenaSpacing.xs),
          ArenaTextField(
            controller: _customCtrl,
            hint: 'Minutes (ex. 45)',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: _applyCustom,
          ),
        ],
      ],
    );
  }
}

/// Lot D.2 — Chip radio "Tout filleul" / "Filleul engagé".
class ModeChip extends AdminOptionChip {
  const ModeChip({
    required super.label,
    required super.active,
    required super.onTap,
    super.key,
  });
}

class IntervalChip extends AdminOptionChip {
  const IntervalChip({
    required super.label,
    required super.active,
    required super.onTap,
    super.key,
  });
}
