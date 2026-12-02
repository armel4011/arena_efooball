import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/admin/admin_users_repository.dart';
import 'package:arena/data/repositories/admin/super_admin_dashboard_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_chart.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Super-admin · Vue d'ensemble (desktop) — KPIs globaux élargis en
/// grille (MAU / DAU, ratio, marge, top joueurs, répartition pays).
///
/// Réutilise [superAdminKpisProvider], [superAdminTopPlayersProvider] et
/// [superAdminCountryBreakdownProvider] (mêmes providers que le mobile).
class DesktopSuperDashboardPage extends ConsumerWidget {
  const DesktopSuperDashboardPage({super.key});

  static const _gold = ArenaColors.tierGoldWarm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kpisAsync = ref.watch(superAdminKpisProvider);
    final topPlayersAsync = ref.watch(superAdminTopPlayersProvider);
    final countriesAsync = ref.watch(superAdminCountryBreakdownProvider);
    final signupsAsync = ref.watch(superAdminMonthlySignupsProvider);
    final monthlyRevenueAsync = ref.watch(superAdminMonthlyRevenueProvider);
    final gameStatsAsync = ref.watch(gameInterestStatsProvider);
    final monthLabel =
        DateFormat('LLLL yyyy', 'fr').format(DateTime.now()).toUpperCase();

    return DeskPage(
      title: "VUE D'ENSEMBLE",
      actions: [
        DeskRefresh(
          onPressed: () => ref
            ..invalidate(superAdminKpisProvider)
            ..invalidate(superAdminTopPlayersProvider)
            ..invalidate(superAdminCountryBreakdownProvider)
            ..invalidate(superAdminMonthlySignupsProvider)
            ..invalidate(superAdminMonthlyRevenueProvider)
            ..invalidate(gameInterestStatsProvider),
        ),
      ],
      child: ListView(
        padding: kDeskListPadding,
        children: [
          ArenaSectionTitle('KPIs GLOBAUX · $monthLabel', color: _gold),
          const SizedBox(height: ArenaSpacing.md),
          kpisAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: ProgressRing()),
            ),
            error: (e, _) => InfoBar(
              title: const Text('Impossible de charger les KPIs'),
              content: Text('$e'),
              severity: InfoBarSeverity.error,
            ),
            data: (kpis) => DeskGrid(
              minTile: 190,
              maxCols: 4,
              children: [
                _KpiCard(
                  icon: FluentIcons.people,
                  label: 'Utilisateurs actifs (30j)',
                  value: _intLabel(kpis.active30d),
                  accent: ArenaColors.signalBlue,
                ),
                _KpiCard(
                  icon: FluentIcons.contact,
                  label: 'Actifs (24h)',
                  value: _intLabel(kpis.active24h),
                  accent: ArenaColors.iceCyan,
                ),
                _KpiCard(
                  icon: FluentIcons.chart,
                  label: 'DAU / MAU',
                  value: '${kpis.dauMauRatio.toStringAsFixed(1)}%',
                  accent: ArenaColors.statusOk,
                ),
                _KpiCard(
                  icon: FluentIcons.money,
                  label: 'Marge ARENA (30j)',
                  value: '${adminMoneyShort(kpis.margin30dXaf)} XAF',
                  accent: ArenaColors.tierGoldWarm,
                ),
                _KpiCard(
                  icon: FluentIcons.people,
                  label: 'Utilisateurs totaux',
                  value: _intLabel(kpis.totalUsers),
                  accent: ArenaColors.signalBlue,
                ),
                _KpiCard(
                  icon: FluentIcons.trophy2,
                  label: 'Compétitions en cours',
                  value: '${kpis.ongoingCompetitions}',
                  accent: ArenaColors.neonRed,
                ),
                _KpiCard(
                  icon: FluentIcons.money,
                  label: 'Revenu cumulé',
                  value: '${adminMoneyShort(kpis.totalRevenueXaf)} XAF',
                  accent: ArenaColors.tierGoldWarm,
                ),
                _KpiCard(
                  icon: FluentIcons.bank,
                  label: 'Payouts cumulés',
                  value: '${adminMoneyShort(kpis.totalPayoutsXaf)} XAF',
                  accent: ArenaColors.statusWarn,
                ),
              ],
            ),
          ),
          const SizedBox(height: ArenaSpacing.xxl),
          const ArenaSectionTitle(
            'ÉVOLUTION MENSUELLE (12 MOIS)',
            color: _gold,
          ),
          const SizedBox(height: ArenaSpacing.md),
          DeskSplit(
            gap: ArenaSpacing.lg,
            left: _ChartCard(
              title: 'Inscriptions / mois',
              color: ArenaColors.signalBlue,
              child: _SignupsChart(async: signupsAsync),
            ),
            right: _ChartCard(
              title: 'Revenu / mois (XAF)',
              color: _gold,
              child: _RevenueChart(async: monthlyRevenueAsync),
            ),
          ),
          const SizedBox(height: ArenaSpacing.xxl),
          DeskSplit(
            gap: ArenaSpacing.xl,
            left: _Panel(
              title: 'TOP 10 JOUEURS',
              color: _gold,
              child: _TopPlayers(async: topPlayersAsync),
            ),
            rightFlex: 2,
            right: DeskSplit(
              gap: ArenaSpacing.xl,
              stackBelow: 480,
              left: _Panel(
                title: 'RÉPARTITION PAR PAYS',
                color: ArenaColors.signalBlue,
                child: _CountryBreakdown(async: countriesAsync),
              ),
              right: _Panel(
                title: 'INTÉRÊT JEUX (SONDAGE)',
                color: ArenaColors.statusOk,
                child: _GameInterestBreakdown(async: gameStatsAsync),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.color, required this.child});

  final String title;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaSectionTitle(title, color: color),
          const SizedBox(height: ArenaSpacing.md),
          child,
        ],
      );
}

/// Barre de proportion avec libellé et valeur.
class _ShareRow extends StatelessWidget {
  const _ShareRow({
    required this.label,
    required this.value,
    required this.percent,
    required this.color,
  });

  final String label;
  final String value;
  final double percent;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: ArenaText.h3.copyWith(fontSize: 14),
                  ),
                ),
                Text(
                  value,
                  style: ArenaText.cta.copyWith(
                    fontSize: 22,
                    color: deskLight(color),
                  ),
                ),
              ],
            ),
            ProgressBar(
              value: percent,
              activeColor: color,
              backgroundColor: ArenaColors.steel,
              strokeWidth: 8,
            ),
          ],
        ),
      );
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return DesktopUltraCard(
      accent: accent,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: ArenaSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: ArenaText.h3.copyWith(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.xs),
          DeskAmount(value, color: accent, size: 64),
        ],
      ),
    );
  }
}

class _TopPlayers extends StatelessWidget {
  const _TopPlayers({required this.async});

  final AsyncValue<List<TopPlayerEntry>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: ProgressRing()),
      ),
      error: (e, _) => InfoBar(
        title: const Text('Top joueurs indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (players) {
        if (players.isEmpty) {
          return const DesktopUltraCard(
            child: Center(
              child: Text(
                'Aucun joueur classé.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return Column(
          children: [
            for (var i = 0; i < players.length; i++) ...[
              if (i > 0) const SizedBox(height: ArenaSpacing.sm),
              DesktopUltraCard(
                accent: i == 0 ? ArenaColors.tierGoldWarm : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: ArenaSpacing.lg,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        _rankLabel(i),
                        style: ArenaText.cta.copyWith(
                          color: i == 0
                              ? ArenaColors.tierGold
                              : ArenaColors.silver,
                        ),
                      ),
                    ),
                    DesktopAvatar(
                      name: players[i].username,
                      color: i == 0
                          ? ArenaColors.tierGoldWarm
                          : ArenaColors.silver,
                      size: 32,
                    ),
                    const SizedBox(width: ArenaSpacing.md),
                    Expanded(
                      child: Text(
                        players[i].username,
                        style: ArenaText.h3.copyWith(fontSize: 14),
                      ),
                    ),
                    Text(
                      '${players[i].wins} V',
                      style: ArenaText.cta.copyWith(
                        fontSize: 22,
                        color: i == 0 ? ArenaColors.tierGold : ArenaColors.bone,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  static String _rankLabel(int index) => '${index + 1}.';
}

class _CountryBreakdown extends StatelessWidget {
  const _CountryBreakdown({required this.async});

  final AsyncValue<List<CountryShare>> async;

  static String _flagFor(String code) {
    if (code.length != 2) return '🌍';
    const base = 0x1F1E6;
    return String.fromCharCodes([
      base + code.codeUnitAt(0) - 65,
      base + code.codeUnitAt(1) - 65,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: ProgressRing()),
      ),
      error: (e, _) => InfoBar(
        title: const Text('Répartition pays indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return const DesktopUltraCard(
            child: Center(
              child: Text(
                'Aucune donnée de répartition.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        const colors = <Color>[
          ArenaColors.gameEfoot,
          ArenaColors.gameDraughts,
          ArenaColors.gameFc,
          ArenaColors.silver,
          ArenaColors.signalBlue,
        ];
        return Column(
          children: [
            for (var i = 0; i < rows.length; i++)
              _ShareRow(
                label: '${_flagFor(rows[i].countryCode)} '
                    '${rows[i].countryCode}',
                value: '${(rows[i].ratio * 100).round()}%',
                percent: (rows[i].ratio.clamp(0, 1) * 100).toDouble(),
                color: colors[i % colors.length],
              ),
          ],
        );
      },
    );
  }
}

/// Résultats agrégés du sondage « jeux d'intérêt » (desktop) : répondants +
/// part des répondants intéressés par chaque jeu. Les parts peuvent se cumuler
/// au-delà de 100 % (multi-sélection).
class _GameInterestBreakdown extends StatelessWidget {
  const _GameInterestBreakdown({required this.async});

  final AsyncValue<GameInterestStats> async;

  static Color _colorFor(GameType g) => switch (g) {
        GameType.draughts => ArenaColors.gameDraughts,
        GameType.efootball => ArenaColors.gameEfoot,
        GameType.eaSportsFc => ArenaColors.gameFc,
        GameType.dreamLeague => ArenaColors.gameDream,
        GameType.chess => ArenaColors.gameChess,
      };

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: ProgressRing()),
      ),
      error: (e, _) => InfoBar(
        title: const Text('Sondage jeux indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (stats) {
        if (stats.respondents == 0) {
          return const DesktopUltraCard(
            child: Center(
              child: Text(
                'Aucun répondant au sondage.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        final games = [...GameType.values]
          ..sort((a, b) => stats.countFor(b).compareTo(stats.countFor(a)));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${stats.respondents} répondant'
              '${stats.respondents > 1 ? 's' : ''}',
              style: deskMuted,
            ),
            for (final g in games)
              _ShareRow(
                label: g.label,
                value: '${stats.countFor(g)} · '
                    '${(stats.countFor(g) / stats.respondents * 100).round()}%',
                percent: (stats.countFor(g) / stats.respondents)
                        .clamp(0, 1)
                        .toDouble() *
                    100,
                color: _colorFor(g),
              ),
          ],
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// Charts d'évolution mensuelle (fl_chart) — port du dashboard mobile.
// ════════════════════════════════════════════════════════════════════
class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.color,
    required this.child,
  });

  final String title;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DeskCard(
      accent: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: ArenaText.section.copyWith(fontSize: 22)),
          const SizedBox(height: ArenaSpacing.md),
          SizedBox(height: 180, child: child),
        ],
      ),
    );
  }
}

Widget _chartText(String text) =>
    Center(child: Text(text, style: deskMuted, textAlign: TextAlign.center));

class _SignupsChart extends StatelessWidget {
  const _SignupsChart({required this.async});

  final AsyncValue<List<MonthlyCount>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => _chartText('Erreur : $e'),
      data: (rows) {
        if (rows.isEmpty) {
          return _chartText('Aucune inscription sur la période.');
        }
        return DeskTrendChart(
          values: [for (final r in rows) r.count.toDouble()],
          months: [for (final r in rows) r.month],
          color: ArenaColors.signalBlue,
          format: (v) => '${v.round()}',
        );
      },
    );
  }
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.async});

  final AsyncValue<List<MonthlyRevenue>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => _chartText('Erreur : $e'),
      data: (rows) {
        if (rows.isEmpty) {
          return _chartText('Aucun revenu sur la période.');
        }
        return DeskTrendChart(
          values: [for (final r in rows) r.revenueXaf],
          months: [for (final r in rows) r.month],
          color: ArenaColors.tierGoldWarm,
          format: (v) => '${adminMoney(v)} XAF',
        );
      },
    );
  }
}

String _intLabel(int n) {
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}
