import 'package:arena/core/services/anticheat/anticheat_config_service.dart';
import 'package:arena/core/services/anticheat/anticheat_provider.dart';
import 'package:arena/core/services/anticheat/anticheat_tiering_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran super-admin desktop : choisir le provider anti-triche actif
/// (`app_config.anticheat_provider`). Équivalent Fluent de SuperAdminAntiCheat.
class DesktopAntiCheatPage extends ConsumerStatefulWidget {
  const DesktopAntiCheatPage({super.key});

  @override
  ConsumerState<DesktopAntiCheatPage> createState() =>
      _DesktopAntiCheatPageState();
}

class _DesktopAntiCheatPageState extends ConsumerState<DesktopAntiCheatPage> {
  AntiCheatProviderKind? _selected;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _selected = await ref.read(antiCheatConfigServiceProvider).fetch();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final kind = _selected;
    if (kind == null) return;
    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });
    try {
      await ref.read(antiCheatConfigServiceProvider).setActive(kind);
      ref.invalidate(activeAntiCheatProviderProvider);
      if (mounted) setState(() => _success = 'Provider enregistré.');
    } catch (e) {
      if (mounted) setState(() => _error = 'Échec : $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: 'ANTI-TRICHE',
      orb: ArenaVisuals.shield,
      child: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: kDeskListPadding,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Text(
                      'Choisis le système qui enregistre le gameplay des joueurs '
                      'comme preuve. Les deux coexistent ; le recorder natif reste '
                      "le filet de sécurité. Le changement ne s'applique qu'aux "
                      'NOUVEAUX matchs.',
                      style: deskBody,
                    ),
                  ),
                ),
                const SizedBox(height: ArenaSpacing.xl),
                DeskGrid(
                  children: [
                    _OptionRow(
                      icon: FluentIcons.cloud,
                      label: 'LiveKit Track Egress (recommandé)',
                      subtitle: 'Capture cloud publish-only + enregistrement '
                          'serveur (1 piste vidéo / joueur).',
                      selected:
                          _selected == AntiCheatProviderKind.livekitTrackEgress,
                      onTap: () => setState(
                        () => _selected =
                            AntiCheatProviderKind.livekitTrackEgress,
                      ),
                    ),
                    _OptionRow(
                      icon: FluentIcons.cell_phone,
                      label: 'Enregistrement natif (écran)',
                      subtitle: 'Recorder MediaProjection embarqué. Filet de '
                          'sécurité historique, Android uniquement.',
                      selected:
                          _selected == AntiCheatProviderKind.nativeRecorder,
                      onTap: () => setState(
                        () => _selected = AntiCheatProviderKind.nativeRecorder,
                      ),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  InfoBar(
                    title: const Text('Erreur'),
                    content: Text(_error!),
                    severity: InfoBarSeverity.error,
                  ),
                ],
                if (_success != null) ...[
                  const SizedBox(height: 12),
                  InfoBar(
                    title: const Text('OK'),
                    content: Text(_success!),
                    severity: InfoBarSeverity.success,
                  ),
                ],
                const SizedBox(height: ArenaSpacing.lg),
                Align(
                  alignment: Alignment.centerRight,
                  child: DeskButton(
                    label: _saving ? 'ENREGISTREMENT…' : 'ENREGISTRER',
                    color: _accent,
                    large: true,
                    onPressed: _saving ? null : _save,
                  ),
                ),
                const SizedBox(height: ArenaSpacing.xxl),
                const DeskSplit(
                  gap: ArenaSpacing.lg,
                  left: _TieringThresholdsCard(),
                  right: _CostObservabilityCard(),
                ),
              ],
            ),
    );
  }
}

const Color _accent = ArenaColors.iceCyan;

/// Réglage des seuils de tiering anti-triche (P4, équivalent Fluent du mobile).
/// Pilote la fraction de matchs egressés en LiveKit = egress concurrents =
/// capacité de matchs simultanés. Sans effet sous le provider natif.
class _TieringThresholdsCard extends ConsumerStatefulWidget {
  const _TieringThresholdsCard();

  @override
  ConsumerState<_TieringThresholdsCard> createState() =>
      _TieringThresholdsCardState();
}

class _TieringThresholdsCardState
    extends ConsumerState<_TieringThresholdsCard> {
  final _prizeCtrl = TextEditingController();
  final _strikeCtrl = TextEditingController();
  final _sampleCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _prizeCtrl.dispose();
    _strikeCtrl.dispose();
    _sampleCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cfg = await ref.read(antiCheatTieringServiceProvider).fetch();
    if (!mounted) return;
    setState(() {
      _prizeCtrl.text = _trim(cfg.prizeThreshold);
      _strikeCtrl.text = cfg.strikeThreshold.toString();
      _sampleCtrl.text = _trim(cfg.sampleRate);
      _loading = false;
    });
  }

  static String _trim(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Future<void> _save() async {
    final prize = num.tryParse(_prizeCtrl.text.trim());
    final strike = int.tryParse(_strikeCtrl.text.trim());
    final sample = double.tryParse(_sampleCtrl.text.trim());
    if (prize == null || prize < 0 ||
        strike == null || strike < 1 ||
        sample == null || sample < 0 || sample > 1) {
      setState(() {
        _success = null;
        _error =
            'Valeurs invalides : cagnotte ≥ 0, strikes ≥ 1, taux entre 0 et 1.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _success = null;
    });
    try {
      await ref.read(antiCheatTieringServiceProvider).save(
            AntiCheatTieringConfig(
              prizeThreshold: prize,
              strikeThreshold: strike,
              sampleRate: sample,
            ),
          );
      ref.invalidate(antiCheatTieringConfigProvider);
      if (mounted) setState(() => _success = 'Seuils de tiering enregistrés.');
    } catch (e) {
      if (mounted) setState(() => _error = 'Échec : ${arenaErrorMessage(e)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: ProgressRing());
    }
    return DeskCard(
      accent: _accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'SEUILS DE TIERING (egress LiveKit)',
            style: ArenaText.section.copyWith(fontSize: 23, color: _accent),
          ),
          const SizedBox(height: 4),
          Text(
            'Décide quels matchs reçoivent un egress LiveKit (1 joueur tiré au '
            'hasard) plutôt que le seul commitment hash. Seuils hauts / taux bas '
            "→ moins d'egress concurrents → plus de matchs simultanés. Sans "
            'effet sous le provider natif.',
            style: deskMuted,
          ),
          const SizedBox(height: 16),
          InfoLabel(
            label: 'Cagnotte minimale (devise locale)',
            child: TextBox(
              padding: kDesktopFieldPadding,
              decoration: kDesktopFieldDecoration,
              foregroundDecoration: kDesktopFieldBorder,
              controller: _prizeCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: InfoLabel(
                  label: 'Verdicts coupables (surveillance)',
                  child: TextBox(
                    padding: kDesktopFieldPadding,
                    decoration: kDesktopFieldDecoration,
                    foregroundDecoration: kDesktopFieldBorder,
                    controller: _strikeCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
              ),
              const SizedBox(width: ArenaSpacing.md),
              Expanded(
                child: InfoLabel(
                  label: "Taux d'échantillon aléatoire (0–1)",
                  child: TextBox(
                    padding: kDesktopFieldPadding,
                    decoration: kDesktopFieldDecoration,
                    foregroundDecoration: kDesktopFieldBorder,
                    controller: _sampleCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            InfoBar(
              title: const Text('Erreur'),
              content: Text(_error!),
              severity: InfoBarSeverity.error,
            ),
          ],
          if (_success != null) ...[
            const SizedBox(height: 12),
            InfoBar(
              title: const Text('OK'),
              content: Text(_success!),
              severity: InfoBarSeverity.success,
            ),
          ],
          const SizedBox(height: 16),
          DeskButton(
            label: _saving ? 'ENREGISTREMENT…' : 'ENREGISTRER LES SEUILS',
            color: _accent,
            solid: false,
            large: true,
            expand: true,
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}

/// Observabilité coût egress (P4 volet B, équivalent Fluent) : chiffre le coût
/// du tiering depuis les décisions réelles (`match_anticheat_plans`).
class _CostObservabilityCard extends ConsumerStatefulWidget {
  const _CostObservabilityCard();

  @override
  ConsumerState<_CostObservabilityCard> createState() =>
      _CostObservabilityCardState();
}

class _CostObservabilityCardState
    extends ConsumerState<_CostObservabilityCard> {
  AnticheatCostWindow _window = AnticheatCostWindow.last30d;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(antiCheatCostSummaryProvider(_window));
    return DeskCard(
      accent: _accent,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'COÛT EGRESS MESURÉ',
            style: ArenaText.section.copyWith(fontSize: 23, color: _accent),
          ),
          const SizedBox(height: 4),
          Text(
            'Chiffré depuis les décisions réelles de tiering. « Économie » = '
            "ce qu'aurait coûté l'egress des 2 pistes de chaque match sans "
            'le tiering. Vide tant que le provider natif est actif.',
            style: deskMuted,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: ArenaSpacing.sm,
            runSpacing: ArenaSpacing.sm,
            children: [
              for (final (w, label) in const [
                (AnticheatCostWindow.last30d, '30 jours'),
                (AnticheatCostWindow.allTime, 'Tout'),
              ])
                DeskPill(
                  label: label,
                  selected: _window == w,
                  color: _accent,
                  onChanged: (_) => setState(() => _window = w),
                ),
            ],
          ),
          const SizedBox(height: 16),
          async.when(
            loading: () => const Center(child: ProgressRing()),
            error: (e, _) => Text(
              'Chargement impossible.',
              style: deskMuted.copyWith(color: deskLight(ArenaColors.neonRed)),
            ),
            data: (s) => _CostSummaryBody(summary: s),
          ),
        ],
      ),
    );
  }
}

class _CostSummaryBody extends StatelessWidget {
  const _CostSummaryBody({required this.summary});

  final AnticheatCostSummary summary;

  static String _usd(num v) => '\$${v.toStringAsFixed(v < 10 ? 3 : 2)}';

  @override
  Widget build(BuildContext context) {
    final s = summary;
    if (s.decided == 0) {
      return const DeskEmpty(
        icon: FluentIcons.hour_glass,
        message: "Aucun plan de tiering figé sur la période — système d'egress "
            'dormant.',
      );
    }

    final pct = (s.livekitFraction * 100).toStringAsFixed(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _CostRow(label: 'Matchs décidés', value: '${s.decided}'),
        _CostRow(label: 'Egressés (LiveKit)', value: '${s.livekit}  ($pct %)'),
        _CostRow(label: 'Natif seul (hash)', value: '${s.nativeOnly}'),
        const Divider(),
        _CostRow(
          label: 'Coût egress réel estimé',
          value: _usd(s.actualCostUsd),
          strong: true,
        ),
        _CostRow(
          label: 'Sans tiering (2 pistes/match)',
          value: _usd(s.baselineCostUsd),
        ),
        _CostRow(
          label: 'Économie',
          value:
              '${_usd(s.savingsUsd)}  (−${s.savingsPct.toStringAsFixed(0)} %)',
          strong: true,
          highlight: true,
        ),
        if (s.livekit > 0) ...[
          const SizedBox(height: 12),
          Text(
            'RAISONS DES EGRESS',
            style: deskOverline,
          ),
          const SizedBox(height: 4),
          _CostRow(label: 'Cagnotte élevée', value: '${s.prize}'),
          _CostRow(label: 'Sous surveillance', value: '${s.surveillance}'),
          _CostRow(label: 'Litige sur le match', value: '${s.dispute}'),
          _CostRow(label: 'Échantillon aléatoire', value: '${s.random}'),
        ],
        const SizedBox(height: 8),
        Text(
          'Coût unitaire modélisé : ${_usd(s.costPerEgressUsd)} / egress '
          '(≈ 12 min, 1 piste).',
          style: ArenaText.bodyMuted,
        ),
      ],
    );
  }
}

class _CostRow extends StatelessWidget {
  const _CostRow({
    required this.label,
    required this.value,
    this.strong = false,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool strong;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(child: Text(label, style: deskMuted)),
          const SizedBox(width: 12),
          Text(
            value,
            style: strong
                ? ArenaText.cta.copyWith(
                    fontSize: 22,
                    color: highlight ? _accent : ArenaColors.bone,
                  )
                : ArenaText.mono.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DeskChoiceCard(
      icon: icon,
      label: label,
      subtitle: subtitle,
      selected: selected,
      color: _accent,
      onPressed: onTap,
    );
  }
}
