import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Texte d'aide commun (mobile + console Windows).
const kFreeCreditsSettingsHelp =
    'Plafond : nombre maximum de compétitions gratuites avec récompense '
    'qu’un joueur peut accumuler via les inscriptions payantes, le '
    'parrainage et les dons. Un joueur déjà au-dessus garde son solde. '
    'Solde de départ : crédits donnés à chaque NOUVEAU compte (les comptes '
    'existants ne changent pas).';

/// Bornes des réglages (miroir de `set_free_reward_credit_settings`).
const kFreeCreditsSettingMax = 1000;

/// Réglages super-admin des compétitions gratuites avec récompense :
/// plafond (0 = sans plafond) et solde de départ des nouveaux comptes.
class SuperAdminFreeCreditsSettings extends ConsumerStatefulWidget {
  const SuperAdminFreeCreditsSettings({super.key});

  @override
  ConsumerState<SuperAdminFreeCreditsSettings> createState() =>
      _SuperAdminFreeCreditsSettingsState();
}

class _SuperAdminFreeCreditsSettingsState
    extends ConsumerState<SuperAdminFreeCreditsSettings> {
  int _cap = 20;
  int _initial = 5;
  int _lastCap = 20;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  bool get _unlimited => _cap == 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s =
          await ref.read(freeRewardCreditsRepositoryProvider).fetchSettings();
      _cap = s.cap;
      _initial = s.initial;
      if (s.cap > 0) _lastCap = s.cap;
      _error = null;
    } catch (e) {
      _error = arenaErrorMessage(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(freeRewardCreditsRepositoryProvider)
          .saveSettings(initial: _initial, cap: _cap);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Réglages enregistrés.')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = arenaErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ArenaAppBar(title: 'COMPÉTITIONS GRATUITES'),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(ArenaSpacing.lg),
                  children: [
                    Text(kFreeCreditsSettingsHelp, style: ArenaText.body),
                    const SizedBox(height: ArenaSpacing.lg),
                    ArenaSurface(
                      accent: ArenaColors.statusOk,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('Sans plafond', style: ArenaText.h3),
                            value: _unlimited,
                            onChanged: (v) => setState(
                              () => _cap = v ? 0 : _lastCap,
                            ),
                          ),
                          if (!_unlimited)
                            FreeCreditsStepper(
                              label: 'Plafond',
                              value: _cap,
                              min: 1,
                              onChanged: (v) => setState(() {
                                _cap = v;
                                _lastCap = v;
                              }),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: ArenaSpacing.md),
                    ArenaSurface(
                      child: FreeCreditsStepper(
                        label: 'Solde de départ',
                        value: _initial,
                        min: 0,
                        onChanged: (v) => setState(() => _initial = v),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: ArenaSpacing.md),
                      ArenaNotice(
                        color: ArenaColors.neonRed,
                        icon: Icons.error_outline,
                        message: _error,
                      ),
                    ],
                    const SizedBox(height: ArenaSpacing.xl),
                    ArenaButton(
                      label: 'ENREGISTRER',
                      fullWidth: true,
                      isLoading: _saving,
                      onPressed: _saving ? null : _save,
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Ligne « libellé  −  valeur  + ».
class FreeCreditsStepper extends StatelessWidget {
  const FreeCreditsStepper({
    required this.label,
    required this.value,
    required this.min,
    required this.onChanged,
    super.key,
  });

  final String label;
  final int value;
  final int min;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: ArenaText.h3)),
        IconButton(
          tooltip: '$label −1',
          icon: const Icon(Icons.remove, color: ArenaColors.bone),
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 56,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: ArenaText.h2,
          ),
        ),
        IconButton(
          tooltip: '$label +1',
          icon: const Icon(Icons.add, color: ArenaColors.bone),
          onPressed: value < kFreeCreditsSettingMax
              ? () => onChanged(value + 1)
              : null,
        ),
      ],
    );
  }
}
