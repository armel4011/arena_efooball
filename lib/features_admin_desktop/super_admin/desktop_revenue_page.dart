import 'dart:io';

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/admin/super_admin_dashboard_repository.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_chart.dart';
import 'package:arena/features_admin_desktop/super_admin/desktop_ultra_parts.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/excel_csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Super-admin · Revenus (desktop) — décomposition de la marge, graphique
/// d'évolution mensuelle (fl_chart) + export CSV comptable via le SAF
/// picker (`file_picker.saveFile`).
///
/// Réutilise [superAdminRevenueBreakdownProvider],
/// [superAdminRevenuePerCompetitionProvider],
/// [superAdminMonthlyRevenueProvider], [selectedRevenuePeriodProvider]
/// (mêmes providers que le mobile).
class DesktopRevenuePage extends ConsumerWidget {
  const DesktopRevenuePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodChip = ref.watch(_selectedPeriodChipProvider);
    final breakdownAsync = ref.watch(superAdminRevenueBreakdownProvider);
    final perCompAsync = ref.watch(superAdminRevenuePerCompetitionProvider);
    final monthlyAsync = ref.watch(superAdminMonthlyRevenueProvider);

    return DeskPage(
      title: 'REVENUS',
      actions: [
        DeskRefresh(
          onPressed: () => ref
            ..invalidate(superAdminRevenueBreakdownProvider)
            ..invalidate(superAdminRevenuePerCompetitionProvider)
            ..invalidate(superAdminMonthlyRevenueProvider),
        ),
        DeskButton(
          label: 'Export CSV',
          icon: FluentIcons.download,
          color: _accent,
          onPressed: () => _exportCsv(context, ref),
        ),
      ],
      child: ListView(
        padding: kDeskListPadding,
        children: [
          _PeriodChips(
            current: periodChip,
            onTap: (label) {
              ref.read(_selectedPeriodChipProvider.notifier).state = label;
              ref.read(selectedRevenuePeriodProvider.notifier).state =
                  _resolvePeriod(label);
            },
          ),
          const SizedBox(height: ArenaSpacing.xl),
          DeskSplit(
            leftFlex: 4,
            rightFlex: 3,
            gap: ArenaSpacing.lg,
            left: _RevenueHero(async: breakdownAsync),
            right: _BreakdownCard(async: breakdownAsync),
          ),
          const SizedBox(height: ArenaSpacing.lg),
          _RevenueChart(async: monthlyAsync),
          const SizedBox(height: ArenaSpacing.xxl),
          const ArenaSectionTitle('PAR COMPÉTITION', color: _accent),
          const SizedBox(height: ArenaSpacing.md),
          _CompetitionsTable(async: perCompAsync),
        ],
      ),
    );
  }

  static RevenuePeriod _resolvePeriod(String label) {
    final now = DateTime.now();
    switch (label) {
      case 'Mois en cours':
        return RevenuePeriod.currentMonth();
      case 'Mois précédent':
        return RevenuePeriod.previousMonth();
      case 'Trimestre':
        final q = ((now.month - 1) ~/ 3) + 1;
        return RevenuePeriod.quarter(now.year, q);
      case 'Année':
      default:
        return RevenuePeriod.year(now.year);
    }
  }

  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    try {
      final breakdown =
          await ref.read(superAdminRevenueBreakdownProvider.future);
      final perComp =
          await ref.read(superAdminRevenuePerCompetitionProvider.future);
      final period = ref.read(selectedRevenuePeriodProvider);
      final periodLabel = '${DateFormat('yyyy-MM-dd').format(period.start)}'
          '_${DateFormat('yyyy-MM-dd').format(period.end)}';

      final rows = <List<dynamic>>[
        ['Période', periodLabel],
        <dynamic>[],
        ['DÉCOMPOSITION'],
        ['Frais inscriptions collectés (XAF)', breakdown.collectedXaf.round()],
        ['Payouts versés (XAF)', -breakdown.payoutsXaf.round()],
        ['Frais processeur (XAF)', -breakdown.processorFeesXaf.round()],
        ['Marge nette (XAF)', breakdown.marginXaf.round()],
        ['Marge %', breakdown.marginPct.toStringAsFixed(1)],
        <dynamic>[],
        ['PAR COMPÉTITION'],
        ['Compétition', 'Jeu', 'Inscrits', 'Revenu (XAF)', 'Commission (XAF)'],
        for (final c in perComp)
          [
            c.name,
            c.game,
            c.registeredCount,
            c.revenueXaf.round(),
            c.commissionXaf.round(),
          ],
      ];

      final bytes = buildExcelCsvBytes(rows);

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer le CSV ARENA',
        fileName: 'arena-revenue-$periodLabel.csv',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
      // Sur desktop, FilePicker.saveFile IGNORE `bytes` : il ne renvoie que le
      // chemin choisi sans écrire le fichier → on l'écrit nous-mêmes (même
      // correctif que l'export WhatsApp desktop).
      if (savedPath != null) {
        await File(savedPath).writeAsBytes(bytes, flush: true);
      }

      if (!context.mounted) return;
      if (savedPath == null) {
        await _showResult(context, 'Export annulé.', isError: false);
        return;
      }
      await _showResult(context, 'CSV enregistré : $savedPath', isError: false);
    } catch (e) {
      if (!context.mounted) return;
      await _showResult(context, 'Export échoué : $e', isError: true);
    }
  }
}

final _selectedPeriodChipProvider = StateProvider<String>(
  (_) => 'Mois en cours',
);

const Color _accent = ArenaColors.statusOk;

class _PeriodChips extends StatelessWidget {
  const _PeriodChips({required this.current, required this.onTap});

  final String current;
  final ValueChanged<String> onTap;

  static const _labels = [
    'Mois en cours',
    'Mois précédent',
    'Trimestre',
    'Année',
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: ArenaSpacing.sm,
      runSpacing: ArenaSpacing.sm,
      children: [
        for (final l in _labels)
          DeskPill(
            label: l,
            selected: l == current,
            color: _accent,
            onChanged: (_) => onTap(l),
          ),
      ],
    );
  }
}

const _loadingCard = DesktopUltraCard(
  child: SizedBox(height: 160, child: Center(child: ProgressRing())),
);

class _RevenueHero extends StatelessWidget {
  const _RevenueHero({required this.async});

  final AsyncValue<RevenueBreakdown> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => _loadingCard,
      error: (e, _) => InfoBar(
        title: const Text('Décomposition indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (b) => DesktopUltraCard(
        accent: _accent,
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 172),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('Revenus sur la période', style: deskBody),
              DeskAmount(
                '${adminMoney(b.collectedXaf)} XAF',
                color: _accent,
                size: 112,
              ),
              const SizedBox(height: ArenaSpacing.sm),
              Text(
                'Marge nette : ${adminMoney(b.marginXaf)} XAF '
                '(${b.marginPct.toStringAsFixed(1)}%)',
                style: ArenaText.h3.copyWith(fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.async});

  final AsyncValue<List<MonthlyRevenue>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const _ChartFrame(child: Center(child: ProgressRing())),
      error: (e, _) => _ChartFrame(
        child: Center(
          child: Text(
            'Erreur : $e',
            style: deskMuted.copyWith(color: deskLight(ArenaColors.neonRed)),
          ),
        ),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return _ChartFrame(
            child: Center(
              child: Text('Aucun revenu sur la période.', style: deskMuted),
            ),
          );
        }
        return _ChartFrame(
          child: DeskTrendChart(
            values: [for (final r in rows) r.revenueXaf],
            months: [for (final r in rows) r.month],
            color: _accent,
            format: (v) => '${adminMoney(v)} XAF',
          ),
        );
      },
    );
  }
}

class _ChartFrame extends StatelessWidget {
  const _ChartFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DeskCard(
      accent: _accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'ÉVOLUTION MENSUELLE',
            style: ArenaText.section.copyWith(fontSize: 22),
          ),
          const SizedBox(height: ArenaSpacing.md),
          SizedBox(height: 190, child: child),
        ],
      ),
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({required this.async});

  final AsyncValue<RevenueBreakdown> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => _loadingCard,
      error: (e, _) => InfoBar(
        title: const Text('Décomposition indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (b) {
        final rows = <(String, String, _RowKind)>[
          (
            'Frais inscriptions collectés',
            adminMoney(b.collectedXaf),
            _RowKind.neutral
          ),
          (
            '— Payouts versés',
            '-${adminMoney(b.payoutsXaf)}',
            _RowKind.negative
          ),
          (
            '— Frais processeur',
            '-${adminMoney(b.processorFeesXaf)}',
            _RowKind.negative
          ),
          (
            '= Marge nette',
            '${adminMoney(b.marginXaf)} XAF',
            _RowKind.positive
          ),
        ];
        return DesktopUltraCard(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 172),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'DÉCOMPOSITION',
                  style: ArenaText.section.copyWith(fontSize: 22),
                ),
                for (final r in rows)
                  _BreakdownRow(label: r.$1, value: r.$2, kind: r.$3),
              ],
            ),
          ),
        );
      },
    );
  }
}

enum _RowKind { neutral, negative, positive }

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    required this.kind,
  });

  final String label;
  final String value;
  final _RowKind kind;

  @override
  Widget build(BuildContext context) {
    final (labelColor, color) = switch (kind) {
      _RowKind.neutral => (ArenaColors.silver, ArenaColors.bone),
      _RowKind.negative => (
          ArenaColors.silver,
          deskLight(ArenaColors.neonRed),
        ),
      _RowKind.positive => (_accent, _accent),
    };
    return Row(
      children: [
        Expanded(
          child: Text(label, style: deskMuted.copyWith(color: labelColor)),
        ),
        const SizedBox(width: ArenaSpacing.sm),
        Text(
          value,
          style: ArenaText.cta.copyWith(fontSize: 25, color: color),
        ),
      ],
    );
  }
}

class _CompetitionsTable extends StatelessWidget {
  const _CompetitionsTable({required this.async});

  final AsyncValue<List<CompetitionRevenue>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => _loadingCard,
      error: (e, _) => InfoBar(
        title: const Text('Revenu par compétition indisponible'),
        content: Text('$e'),
        severity: InfoBarSeverity.error,
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return const DesktopUltraCard(
            child: DeskEmpty(
              icon: FluentIcons.trophy2,
              message: 'Aucune compétition active.',
            ),
          );
        }
        return ArenaRowGroup(
          padding: const EdgeInsets.symmetric(
            horizontal: ArenaSpacing.xl,
            vertical: ArenaSpacing.sm,
          ),
          children: [
            _headerRow(),
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Row(
                        children: [
                          DesktopAvatar(
                            name: r.name,
                            color: ArenaColors.signalBlue,
                            size: 34,
                          ),
                          const SizedBox(width: ArenaSpacing.md),
                          Expanded(
                            child: Text(
                              r.name,
                              style: ArenaText.h3.copyWith(fontSize: 14),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('${r.registeredCount}', style: ArenaText.mono),
                    ),
                    _money(adminMoney(r.revenueXaf), _accent),
                    _money(
                      adminMoney(r.commissionXaf),
                      ArenaColors.tierGoldWarm,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _headerRow() {
    final s = deskOverline;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
      child: Row(
        children: [
          Expanded(flex: 5, child: Text('COMPÉTITION', style: s)),
          Expanded(flex: 2, child: Text('INSCRITS', style: s)),
          Expanded(flex: 3, child: Text('REVENU', style: s)),
          Expanded(flex: 3, child: Text('COMMISSION', style: s)),
        ],
      ),
    );
  }

  Widget _money(String value, Color color) {
    return Expanded(
      flex: 3,
      child: Text(
        value,
        style: ArenaText.cta.copyWith(fontSize: 26, color: color),
      ),
    );
  }
}

Future<void> _showResult(
  BuildContext context,
  String message, {
  required bool isError,
}) async {
  await displayInfoBar(
    context,
    builder: (ctx, close) => InfoBar(
      title: Text(isError ? 'Échec' : 'Succès'),
      content: Text(message),
      severity: isError ? InfoBarSeverity.error : InfoBarSeverity.success,
      onClose: close,
    ),
  );
}
