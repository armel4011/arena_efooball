import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/arena_error_message.dart';
import 'package:arena/data/repositories/game_settings_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Écran super-admin desktop : activer / désactiver les jeux. Équivalent
/// Fluent de SuperAdminGames.
class DesktopGamesPage extends ConsumerStatefulWidget {
  const DesktopGamesPage({super.key});

  @override
  ConsumerState<DesktopGamesPage> createState() => _DesktopGamesPageState();
}

class _DesktopGamesPageState extends ConsumerState<DesktopGamesPage> {
  List<GameSetting> _settings = const [];
  bool _loading = true;
  String? _busyGame;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _settings =
          await ref.read(gameSettingsRepositoryProvider).fetchAdminSettings();
      _error = null;
    } catch (e) {
      _error = arenaErrorMessage(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(GameSetting s, bool enabled) async {
    setState(() {
      _busyGame = s.game.value;
      _error = null;
      _success = null;
    });
    try {
      await ref
          .read(gameSettingsRepositoryProvider)
          .setEnabled(s.game, enabled: enabled);
      ref.invalidate(disabledGamesProvider);
      await _load();
      if (mounted) {
        setState(
          () => _success =
              enabled ? '${s.game.label} activé.' : '${s.game.label} désactivé.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = arenaErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busyGame = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DeskPage(
      title: 'JEUX',
      child: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: kDeskListPadding,
              children: [
                Text(
                  'Un jeu désactivé ne peut plus accueillir de nouvelle '
                  'compétition et n’apparaît plus côté joueurs (onglets, jeux '
                  'd’intérêt). Les compétitions déjà créées continuent '
                  'normalement. Au moins un jeu reste actif.',
                  style: deskMuted,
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
                const SizedBox(height: ArenaSpacing.xl),
                DeskGrid(
                  minTile: 180,
                  maxCols: 4,
                  children: [for (final s in _settings) _gameCard(s)],
                ),
              ],
            ),
    );
  }

  Widget _gameCard(GameSetting s) {
    final on = s.isEnabled;
    return DesktopUltraCard(
      accent: on ? deskGameColor(s.game) : null,
      glow: on,
      padding: EdgeInsets.zero,
      child: SizedBox(
        height: 430,
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: on ? 1 : 0.4,
                child: ArenaVisual(
                  asset: deskGameVisual(s.game),
                  veil: ArenaVeil.bottom,
                ),
              ),
            ),
            Positioned(
              top: 18,
              right: 18,
              child: ToggleSwitch(
                checked: on,
                semanticLabel: s.game.label,
                onChanged: _busyGame != null ? null : (v) => _toggle(s, v),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ArenaChromeText(
                    s.game.label,
                    style: ArenaText.display.copyWith(fontSize: 44),
                    fit: true,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    '${on ? 'Actif' : 'Désactivé'} · '
                    '${s.activeCompetitions} compétition(s) en '
                    'cours',
                    style: ArenaText.h3.copyWith(
                      color: on ? ArenaColors.success : ArenaColors.silver,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
