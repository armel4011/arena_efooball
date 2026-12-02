import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/admin/admin_users_repository.dart';
import 'package:arena/data/repositories/admin/super_admin_dashboard_repository.dart';
import 'package:arena/data/repositories/free_reward_credits_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_free_credits_stats.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · SA1 — super-admin global dashboard.
///
/// Lot B : branché sur les vraies données via 3 providers
/// (`superAdminKpisProvider`, `superAdminTopPlayersProvider`,
/// `superAdminCountryBreakdownProvider`). Les line / bar charts
/// d'évolution restent des placeholders en attendant `fl_chart`.
class SuperAdminDashboard extends ConsumerWidget {
  const SuperAdminDashboard({super.key});

  static const _gold = ArenaColors.tierGold;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kpisAsync = ref.watch(superAdminKpisProvider);
    final topPlayersAsync = ref.watch(superAdminTopPlayersProvider);
    final countriesAsync = ref.watch(superAdminCountryBreakdownProvider);
    final signupsAsync = ref.watch(superAdminMonthlySignupsProvider);
    final monthlyRevenueAsync = ref.watch(superAdminMonthlyRevenueProvider);
    final gameStatsAsync = ref.watch(gameInterestStatsProvider);
    final monthLabel =
        DateFormat('LLLL yyyy', 'fr_FR').format(DateTime.now()).toUpperCase();

    return Scaffold(
      appBar: const ArenaAppBar(title: '👑 GOD MODE', showBack: false),
      body: ArenaScreenBackground(
        accent: ArenaColors.tierGoldWarm,
        image: ArenaVisuals.trophy,
        child: SafeArea(
          child: RefreshIndicator(
            color: ArenaColors.signalBlue,
            onRefresh: () async {
              ref
                ..invalidate(superAdminKpisProvider)
                ..invalidate(superAdminTopPlayersProvider)
                ..invalidate(superAdminCountryBreakdownProvider)
                ..invalidate(superAdminMonthlySignupsProvider)
                ..invalidate(superAdminMonthlyRevenueProvider)
                ..invalidate(gameInterestStatsProvider)
                ..invalidate(freeRewardCreditStatsProvider);
              await ref.read(superAdminKpisProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                ArenaChromeText(
                  'KPIs GLOBAUX · $monthLabel',
                  style: ArenaText.h2,
                  color: _gold,
                  fit: true,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                _MarginCard(kpisAsync: kpisAsync),
                const SizedBox(height: ArenaSpacing.lg),
                _KpiRow(kpisAsync: kpisAsync),
                const SizedBox(height: ArenaSpacing.lg),
                FreeCreditsStatsCard(
                  onTap: () => context.push(AdminRoutes.superFreeCredits),
                ),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle('📈 Inscriptions / mois'),
                const SizedBox(height: ArenaSpacing.sm),
                _SignupsLineChart(async: signupsAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle('💰 Revenus / mois', color: ArenaColors.statusOk),
                const SizedBox(height: ArenaSpacing.sm),
                _RevenueBarChart(async: monthlyRevenueAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle('🏆 Top 10 joueurs', color: _gold),
                const SizedBox(height: ArenaSpacing.sm),
                _TopPlayers(async: topPlayersAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle('🌍 Répartition pays'),
                const SizedBox(height: ArenaSpacing.sm),
                _CountryBreakdown(async: countriesAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle('🎮 Intérêt jeux (sondage)'),
                const SizedBox(height: ArenaSpacing.sm),
                _GameInterestBreakdown(async: gameStatsAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaNotice(
                  color: ArenaColors.neonRed,
                  title: '🚨 Alertes système',
                  message: 'Sentry events surveillés via le dashboard externe '
                      '(`sentry.io/arena`). Aucune intégration in-app V1.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.kpisAsync});
  final AsyncValue<SuperAdminKpis> kpisAsync;

  @override
  Widget build(BuildContext context) {
    return kpisAsync.when(
      data: (k) => Row(
        children: [
          Expanded(
            child: _Tile(
              value: _intLabel(k.active30d),
              label: 'MAU',
              ratio: 1,
              color: ArenaColors.signalBlue,
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: _Tile(
              value: _intLabel(k.active24h),
              label: 'DAU',
              ratio: k.dauMauRatio / 100,
              color: ArenaColors.iceCyan,
            ),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(
            child: _Tile(
              value: '${k.dauMauRatio.toStringAsFixed(1)}%',
              label: 'DAU/MAU',
              ratio: k.dauMauRatio / 100,
              color: ArenaColors.statusOk,
            ),
          ),
        ],
      ),
      loading: () => const Row(
        children: [
          Expanded(child: _Tile(value: '…', label: 'MAU')),
          SizedBox(width: ArenaSpacing.sm),
          Expanded(child: _Tile(value: '…', label: 'DAU')),
          SizedBox(width: ArenaSpacing.sm),
          Expanded(child: _Tile(value: '…', label: 'DAU/MAU')),
        ],
      ),
      error: (e, _) => Text(
        'KPIs indisponibles : $e',
        style: ArenaText.body.copyWith(color: ArenaColors.neonRed),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.value,
    required this.label,
    this.ratio,
    this.color = ArenaColors.silver,
  });

  final String value;
  final String label;
  final double? ratio;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      padding: const EdgeInsets.symmetric(
        vertical: ArenaSpacing.lg,
        horizontal: ArenaSpacing.xs,
      ),
      child: Center(
        child: Column(
          children: [
            SuperRing(ratio: ratio, value: value, color: color, size: 72),
            const SizedBox(height: ArenaSpacing.sm),
            Text(label, style: ArenaText.bodyMuted),
          ],
        ),
      ),
    );
  }
}

class _MarginCard extends StatelessWidget {
  const _MarginCard({required this.kpisAsync});
  final AsyncValue<SuperAdminKpis> kpisAsync;

  @override
  Widget build(BuildContext context) {
    final value = kpisAsync.maybeWhen(
      data: (k) => adminMoneyShort(k.margin30dXaf),
      orElse: () => '—',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Marge ARENA · 30j', style: ArenaText.body),
        ArenaBigValue('$value XAF', color: null, size: 84),
      ],
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// Lot B.2 — Charts d'évolution mensuelle (fl_chart)
// ════════════════════════════════════════════════════════════════════
class _SignupsLineChart extends StatelessWidget {
  const _SignupsLineChart({required this.async});
  final AsyncValue<List<MonthlyCount>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const _ChartFrame(
        child: Center(
          child: CircularProgressIndicator(color: ArenaColors.signalBlue),
        ),
      ),
      error: (e, _) => _ChartFrame(
        child: Text(
          'Erreur : $e',
          style: ArenaText.small.copyWith(color: ArenaColors.neonRed),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return _ChartFrame(
            child: Text(
              'Aucune inscription sur la période.',
              style: ArenaText.bodyMuted,
            ),
          );
        }
        final maxY = rows.fold<double>(
          1,
          (acc, r) => r.count.toDouble() > acc ? r.count.toDouble() : acc,
        );
        final spots = <FlSpot>[
          for (var i = 0; i < rows.length; i++)
            FlSpot(i.toDouble(), rows[i].count.toDouble()),
        ];
        return _ChartFrame(
          height: 160,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY * 1.15,
              gridData: const FlGridData(show: false),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: (rows.length / 4).clamp(1, 6).toDouble(),
                    reservedSize: 18,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= rows.length) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        DateFormat('MMM', 'fr_FR')
                            .format(rows[i].month)
                            .toUpperCase(),
                        style: ArenaText.small
                            .copyWith(color: ArenaColors.silver, fontSize: 9),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  isCurved: true,
                  color: ArenaColors.signalBlue,
                  barWidth: 3,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        ArenaColors.signalBlue.withValues(alpha: 0.4),
                        ArenaColors.signalBlue.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RevenueBarChart extends StatelessWidget {
  const _RevenueBarChart({required this.async});
  final AsyncValue<List<MonthlyRevenue>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const _ChartFrame(
        child: Center(
          child: CircularProgressIndicator(color: ArenaColors.statusOk),
        ),
      ),
      error: (e, _) => _ChartFrame(
        child: Text(
          'Erreur : $e',
          style: ArenaText.small.copyWith(color: ArenaColors.neonRed),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return _ChartFrame(
            child: Text(
              'Aucun revenu sur la période.',
              style: ArenaText.bodyMuted,
            ),
          );
        }
        final maxY = rows.fold<double>(
          1,
          (acc, r) => r.revenueXaf > acc ? r.revenueXaf : acc,
        );
        return _ChartFrame(
          height: 160,
          child: BarChart(
            BarChartData(
              minY: 0,
              maxY: maxY * 1.15,
              gridData: const FlGridData(show: false),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: (rows.length / 4).clamp(1, 6).toDouble(),
                    reservedSize: 18,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= rows.length) {
                        return const SizedBox.shrink();
                      }
                      return Text(
                        DateFormat('MMM', 'fr_FR')
                            .format(rows[i].month)
                            .toUpperCase(),
                        style: ArenaText.small
                            .copyWith(color: ArenaColors.silver, fontSize: 9),
                      );
                    },
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              barGroups: [
                for (var i = 0; i < rows.length; i++)
                  BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: rows[i].revenueXaf,
                        color: ArenaColors.statusOk,
                        width: 12,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ChartFrame extends StatelessWidget {
  const _ChartFrame({required this.child, this.height = 120});
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.lg,
        ArenaSpacing.lg,
        ArenaSpacing.sm,
      ),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: child,
      ),
    );
  }
}

class _TopPlayers extends StatelessWidget {
  const _TopPlayers({required this.async});
  final AsyncValue<List<TopPlayerEntry>> async;

  static const _avatarColors = <String, ArenaAvatarColor>{
    '#4C7AFF': ArenaAvatarColor.blue,
    '#FF2D55': ArenaAvatarColor.red,
    '#00C896': ArenaAvatarColor.green,
    '#F77F00': ArenaAvatarColor.orange,
    '#00B4D8': ArenaAvatarColor.cyan,
    '#9D4EDD': ArenaAvatarColor.purple,
    '#FF6B9D': ArenaAvatarColor.pink,
    '#FFD700': ArenaAvatarColor.yellow,
  };

  static ArenaAvatarColor _colorFromHex(String hex) =>
      _avatarColors[hex.toUpperCase()] ?? ArenaAvatarColor.blue;

  @override
  Widget build(BuildContext context) {
    return async.when(
      data: (players) {
        if (players.isEmpty) {
          return const _ErrorTile(
            message: "Aucun joueur classé pour l'instant.",
            isError: false,
          );
        }
        return Column(
          children: [
            for (var i = 0; i < players.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                child: ArenaSurface(
                  accent: switch (i) {
                    0 => SuperAdminDashboard._gold,
                    1 => ArenaColors.pearl,
                    2 => ArenaColors.tierBronze,
                    _ => null,
                  },
                  padding: const EdgeInsets.symmetric(
                    horizontal: ArenaSpacing.lg,
                    vertical: ArenaSpacing.md,
                  ),
                  child: Row(
                    children: [
                      Text(
                        _medalFor(i),
                        style: ArenaText.h1.copyWith(fontSize: 22),
                      ),
                      const SizedBox(width: ArenaSpacing.sm),
                      ArenaAvatar(
                        initials: players[i].username[0],
                        color: _colorFromHex(players[i].avatarColor),
                      ),
                      const SizedBox(width: ArenaSpacing.md),
                      Expanded(
                        child: Text(
                          players[i].username,
                          style: ArenaText.h3.copyWith(fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: ArenaSpacing.sm),
                      Text(
                        '${players[i].wins} V',
                        style: ArenaText.h1.copyWith(
                          fontSize: 26,
                          color: i == 0 ? SuperAdminDashboard._gold : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const _LoadingTile(label: 'Chargement top joueurs…'),
      error: (e, _) => _ErrorTile(message: 'Top joueurs : $e'),
    );
  }

  static String _medalFor(int index) {
    switch (index) {
      case 0:
        return '🥇';
      case 1:
        return '🥈';
      case 2:
        return '🥉';
      default:
        return '${index + 1}.';
    }
  }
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
      data: (rows) {
        if (rows.isEmpty) {
          return const _ErrorTile(
            message: 'Aucune répartition pays disponible.',
            isError: false,
          );
        }
        final colors = <Color>[
          ArenaColors.gameEfoot,
          ArenaColors.gameDraughts,
          ArenaColors.gameFc,
          ArenaColors.silver,
          ArenaColors.signalBlue,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: ArenaRadius.pill,
                child: SizedBox(
                  height: 18,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) const SizedBox(width: 3),
                        Expanded(
                          flex: (rows[i].ratio * 1000).round().clamp(10, 1000),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: ArenaUltra.button(
                                colors[i % colors.length],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: ArenaSpacing.md),
            Wrap(
              spacing: ArenaSpacing.lg,
              runSpacing: ArenaSpacing.sm,
              children: [
                for (var i = 0; i < rows.length; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.circle,
                        size: 10,
                        color: colors[i % colors.length],
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${_flagFor(rows[i].countryCode)} '
                        '${rows[i].countryCode} '
                        '${(rows[i].ratio * 100).round()}%',
                        style: ArenaText.h3,
                      ),
                    ],
                  ),
              ],
            ),
          ],
        );
      },
      loading: () => const _LoadingTile(label: 'Chargement pays…'),
      error: (e, _) => _ErrorTile(message: 'Pays : $e'),
    );
  }
}

/// Résultats agrégés du sondage « jeux d'intérêt » : nombre de répondants +
/// part des répondants intéressés par chaque jeu (barre + %). Multi-sélection
/// oblige, les parts peuvent se cumuler au-delà de 100 %.
class _GameInterestBreakdown extends StatelessWidget {
  const _GameInterestBreakdown({required this.async});
  final AsyncValue<GameInterestStats> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      data: (stats) {
        if (stats.respondents == 0) {
          return const _ErrorTile(
            message: 'Aucun répondant au sondage pour le moment.',
            isError: false,
          );
        }
        // Jeux triés par nombre d'intéressés décroissant.
        final games = [...GameType.values]
          ..sort((a, b) => stats.countFor(b).compareTo(stats.countFor(a)));
        return ArenaSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${stats.respondents} répondant'
                '${stats.respondents > 1 ? 's' : ''}',
                style: ArenaText.bodyMuted,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              for (final g in games)
                Padding(
                  padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(g.label, style: ArenaText.h3),
                          ),
                          Text(
                            '${stats.countFor(g)} · '
                            '${(stats.countFor(g) / stats.respondents * 100).round()}%',
                            style: ArenaText.mono,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      SuperBar(
                        value: stats.countFor(g) / stats.respondents,
                        color: superGameColor(g),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
      loading: () => const _LoadingTile(label: 'Chargement sondage…'),
      error: (e, _) => _ErrorTile(message: 'Sondage : $e'),
    );
  }
}

class _LoadingTile extends StatelessWidget {
  const _LoadingTile({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: ArenaSpacing.sm),
          Expanded(child: Text(label, style: ArenaText.bodyMuted)),
        ],
      ),
    );
  }
}

class _ErrorTile extends StatelessWidget {
  const _ErrorTile({required this.message, this.isError = true});
  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return ArenaNotice(
      color: isError ? ArenaColors.neonRed : ArenaColors.silver,
      icon: isError ? Icons.error_outline : Icons.info_outline,
      message: message,
    );
  }
}

/// Helpers de formatage.
String _intLabel(int n) {
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
  return '$n';
}
