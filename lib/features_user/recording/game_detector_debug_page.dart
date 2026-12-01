import 'package:arena/core/services/game_detector_service.dart';
import 'package:arena/core/services/permissions_service.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/target_game.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:flutter/material.dart';

/// Internal debug screen for PHASE 8.2.
///
/// Lists target games installed on the device and live-streams the
/// foreground game detected by [GameDetectorService]. Should never be
/// reachable from a production navigation graph — surface it through a
/// debug-only entry (long-press on app version label, dev menu, etc.).
class GameDetectorDebugPage extends StatefulWidget {
  const GameDetectorDebugPage({
    GameDetectorService? detector,
    PermissionsService? permissions,
    super.key,
  })  : _detector = detector,
        _permissions = permissions;

  /// Injectable for tests; defaults to a fresh service in production.
  final GameDetectorService? _detector;
  final PermissionsService? _permissions;

  @override
  State<GameDetectorDebugPage> createState() => _GameDetectorDebugPageState();
}

class _GameDetectorDebugPageState extends State<GameDetectorDebugPage> {
  late final GameDetectorService _detector =
      widget._detector ?? GameDetectorService();
  late final PermissionsService _permissions =
      widget._permissions ?? PermissionsService();

  late Future<List<TargetGame>> _installedFuture;
  late Future<bool> _usageStatsFuture;
  late Stream<TargetGame?> _foregroundStream;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    setState(() {
      _installedFuture = _detector.checkInstalledTargetGames();
      _usageStatsFuture = _detector.hasUsageStatsAccess();
      _foregroundStream = _detector.foregroundGameStream();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ArenaColors.bg,
      appBar: const ArenaAppBar(title: 'Game detector — DEBUG'),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(ArenaSpacing.lg),
          children: [
            _UsageStatsCard(
              future: _usageStatsFuture,
              onOpenSettings: () async {
                await _permissions.requestUsageStats();
                _refresh();
              },
            ),
            const SizedBox(height: ArenaSpacing.md),
            _InstalledGamesCard(future: _installedFuture),
            const SizedBox(height: ArenaSpacing.md),
            _ForegroundGameCard(stream: _foregroundStream),
            const SizedBox(height: ArenaSpacing.lg),
            ArenaButton(
              label: 'Re-scan',
              icon: Icons.refresh,
              variant: ArenaButtonVariant.secondary,
              size: ArenaButtonSize.large,
              fullWidth: true,
              onPressed: _refresh,
            ),
          ],
        ),
      ),
    );
  }
}

class _UsageStatsCard extends StatelessWidget {
  const _UsageStatsCard({
    required this.future,
    required this.onOpenSettings,
  });

  final Future<bool> future;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: future,
      builder: (context, snap) {
        final granted = snap.data ?? false;
        final color = granted ? ArenaColors.success : ArenaColors.danger;
        return ArenaSurface(
          accent: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    granted ? Icons.check_circle : Icons.error_outline,
                    color: color,
                    size: 40,
                  ),
                  const SizedBox(width: ArenaSpacing.md),
                  Expanded(
                    child: ArenaChromeText(
                      'Usage stats access: ${granted ? "GRANTED" : "DENIED"}',
                      style: ArenaText.h1,
                      color: color,
                    ),
                  ),
                ],
              ),
              if (!granted) ...[
                const SizedBox(height: ArenaSpacing.md),
                Text(
                  'Settings → Apps → Special access → Usage access → ARENA → ON',
                  style: ArenaText.body,
                ),
                const SizedBox(height: ArenaSpacing.md),
                ArenaButton(
                  label: 'Open settings',
                  variant: ArenaButtonVariant.danger,
                  fullWidth: true,
                  onPressed: onOpenSettings,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _InstalledGamesCard extends StatelessWidget {
  const _InstalledGamesCard({required this.future});

  final Future<List<TargetGame>> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<TargetGame>>(
      future: future,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final installed = snap.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ArenaSectionTitle('Installed target games'),
            for (final game in TargetGame.values) ...[
              const SizedBox(height: ArenaSpacing.sm),
              _game(game, installed: installed.contains(game)),
            ],
          ],
        );
      },
    );
  }

  Widget _game(TargetGame game, {required bool installed}) => ArenaSurface(
        accent: installed ? ArenaColors.success : null,
        image: switch (game) {
          TargetGame.efootball => ArenaVisuals.football,
          TargetGame.eaFcMobile => ArenaVisuals.mobileFc,
        },
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(game.displayName, style: ArenaText.h1),
                  Text(game.packageAndroid, style: ArenaText.mono),
                ],
              ),
            ),
            const SizedBox(width: ArenaSpacing.sm),
            Icon(
              installed ? Icons.check_circle : Icons.cancel_outlined,
              size: 28,
              color: installed ? ArenaColors.success : ArenaColors.bone,
            ),
          ],
        ),
      );
}

class _ForegroundGameCard extends StatelessWidget {
  const _ForegroundGameCard({required this.stream});

  final Stream<TargetGame?> stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TargetGame?>(
      stream: stream,
      builder: (context, snap) {
        final game = snap.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ArenaSectionTitle('Foreground (live, polled every 2s)'),
            const SizedBox(height: ArenaSpacing.sm),
            if (game == null)
              Text(
                '— no target game in foreground —',
                style: ArenaText.bodyMuted.copyWith(fontSize: 13),
              )
            else
              ArenaRowGroup(
                accent: ArenaColors.success,
                children: [
                  ArenaListRow(
                    icon: Icons.sports_esports,
                    color: ArenaColors.success,
                    title: game.displayName,
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}
