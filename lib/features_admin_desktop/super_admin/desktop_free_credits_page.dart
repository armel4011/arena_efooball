import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_settings.dart'
    show kFreeCreditsSettingMax, kFreeCreditsSettingsHelp;
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Console Windows : réglages des compétitions gratuites avec récompense
/// (plafond, solde de départ). Équivalent Fluent de
/// SuperAdminFreeCreditsSettings.
class DesktopFreeCreditsPage extends ConsumerStatefulWidget {
  const DesktopFreeCreditsPage({super.key});

  @override
  ConsumerState<DesktopFreeCreditsPage> createState() =>
      _DesktopFreeCreditsPageState();
}

class _DesktopFreeCreditsPageState
    extends ConsumerState<DesktopFreeCreditsPage> {
  int _cap = 20;
  int _initial = 5;
  int _lastCap = 20;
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
      _success = null;
    });
    try {
      await ref
          .read(freeRewardCreditsRepositoryProvider)
          .saveSettings(initial: _initial, cap: _cap);
      if (mounted) setState(() => _success = 'Réglages enregistrés.');
    } catch (e) {
      if (mounted) setState(() => _error = arenaErrorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _stepper(String label, int value, int min, ValueChanged<int> on) {
    return Row(
      children: [
        Expanded(child: Text(label, style: ArenaText.h3)),
        IconButton(
          icon: const Icon(FluentIcons.remove),
          onPressed: value > min ? () => on(value - 1) : null,
        ),
        SizedBox(
          width: 64,
          child:
              Text('$value', textAlign: TextAlign.center, style: ArenaText.h2),
        ),
        IconButton(
          icon: const Icon(FluentIcons.add),
          onPressed:
              value < kFreeCreditsSettingMax ? () => on(value + 1) : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: 'COMPÉTITIONS GRATUITES',
      child: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: kDeskListPadding,
              children: [
                Text(kFreeCreditsSettingsHelp, style: deskMuted),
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
                const SizedBox(height: ArenaSpacing.xl),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: DesktopUltraCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ToggleSwitch(
                          checked: _cap == 0,
                          content: Text('Sans plafond', style: ArenaText.h3),
                          onChanged: (v) =>
                              setState(() => _cap = v ? 0 : _lastCap),
                        ),
                        if (_cap > 0) ...[
                          const SizedBox(height: ArenaSpacing.md),
                          _stepper('Plafond', _cap, 1, (v) {
                            setState(() {
                              _cap = v;
                              _lastCap = v;
                            });
                          }),
                        ],
                        const SizedBox(height: ArenaSpacing.md),
                        _stepper(
                          'Solde de départ',
                          _initial,
                          0,
                          (v) => setState(() => _initial = v),
                        ),
                        const SizedBox(height: ArenaSpacing.lg),
                        FilledButton(
                          onPressed: _saving ? null : _save,
                          child: const Text('Enregistrer'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
