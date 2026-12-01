import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/admin/super_admin_dashboard_repository.dart';
import 'package:arena/features_admin/super_admin/super_admin_ultra.dart';
import 'package:arena/features_shared/admin/admin_formatters.dart';
import 'package:arena/features_shared/excel_csv.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_card.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · SA4 — super-admin revenue & accounting.
///
/// Lot B : branché sur la DB via `superAdminRevenueBreakdownProvider` et
/// `superAdminRevenuePerCompetitionProvider`. Le selector de période
/// alimente `selectedRevenuePeriodProvider` (StateProvider) qui
/// invalide automatiquement le breakdown. Export CSV ship en 11.7.
class SuperAdminRevenue extends ConsumerWidget {
  const SuperAdminRevenue({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodChoice = ref.watch(_selectedPeriodChipProvider);
    final breakdownAsync = ref.watch(superAdminRevenueBreakdownProvider);
    final perCompAsync = ref.watch(superAdminRevenuePerCompetitionProvider);

    return Scaffold(
      appBar: ArenaAppBar(
        title: 'REVENUS',
        actions: [
          TextButton(
            onPressed: () => _exportCsv(context, ref),
            child: Text(
              'CSV ↓',
              style: ArenaText.body.copyWith(
                color: ArenaColors.statusOk,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.statusOk,
        child: SafeArea(
          child: RefreshIndicator(
            color: ArenaColors.signalBlue,
            onRefresh: () async {
              ref
                ..invalidate(superAdminRevenueBreakdownProvider)
                ..invalidate(superAdminRevenuePerCompetitionProvider);
              await ref.read(superAdminRevenueBreakdownProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              children: [
                _PeriodChipsRow(
                  current: periodChoice,
                  onTap: (label) {
                    ref.read(_selectedPeriodChipProvider.notifier).state =
                        label;
                    ref.read(selectedRevenuePeriodProvider.notifier).state =
                        _resolvePeriod(label);
                  },
                ),
                const SizedBox(height: ArenaSpacing.md),
                _RevenueHero(async: breakdownAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle(
                  'DÉCOMPOSITION',
                  color: ArenaColors.statusOk,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                _BreakdownCard(async: breakdownAsync),
                const SizedBox(height: ArenaSpacing.lg),
                const ArenaSectionTitle(
                  'PAR COMPÉTITION',
                  color: ArenaColors.statusOk,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                _CompetitionsTable(async: perCompAsync),
                const SizedBox(height: ArenaSpacing.lg),
                ArenaButton(
                  variant: ArenaButtonVariant.success,
                  label: '📥 EXPORT CSV (comptable)',
                  fullWidth: true,
                  size: ArenaButtonSize.large,
                  onPressed: () => _exportCsv(context, ref),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Lot B.3 — Génère un CSV avec la décomposition + la table par
  /// compétition et déclenche un téléchargement natif via `file_saver`.
  /// Sur Android, le fichier est écrit dans `Downloads/` (MediaStore
  /// API) ; sur iOS il ouvre le picker "Enregistrer dans Fichiers".
  Future<void> _exportCsv(BuildContext context, WidgetRef ref) async {
    final scaffold = ScaffoldMessenger.of(context);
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
        [],
        ['DÉCOMPOSITION'],
        ['Frais inscriptions collectés (XAF)', breakdown.collectedXaf.round()],
        ['Payouts versés (XAF)', -breakdown.payoutsXaf.round()],
        ['Frais processeur (XAF)', -breakdown.processorFeesXaf.round()],
        ['Marge nette (XAF)', breakdown.marginXaf.round()],
        ['Marge %', breakdown.marginPct.toStringAsFixed(1)],
        [],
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

      // file_picker.saveFile() ouvre le SAF picker natif Android :
      // l'utilisateur choisit le dossier de destination (Downloads,
      // Documents, Google Drive…). Sur iOS, ouvre la fenêtre Files.
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Enregistrer le CSV ARENA',
        fileName: 'arena-revenue-$periodLabel.csv',
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );

      if (savedPath == null) {
        scaffold.showSnackBar(
          const SnackBar(content: Text('Export CSV annulé.')),
        );
        return;
      }

      scaffold.showSnackBar(
        SnackBar(
          content: Text('CSV téléchargé : $savedPath'),
          backgroundColor: ArenaColors.statusOk,
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      scaffold.showSnackBar(
        SnackBar(content: Text('Export CSV échoué : $e')),
      );
    }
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
}

final _selectedPeriodChipProvider = StateProvider<String>(
  (_) => 'Mois en cours',
);

class _PeriodChipsRow extends StatelessWidget {
  const _PeriodChipsRow({required this.current, required this.onTap});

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
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final l in _labels)
            Padding(
              padding: const EdgeInsets.only(right: ArenaSpacing.xs),
              child: SuperPill(
                label: l,
                selected: l == current,
                color: ArenaColors.statusOk,
                onTap: () => onTap(l),
              ),
            ),
        ],
      ),
    );
  }
}

class _RevenueHero extends StatelessWidget {
  const _RevenueHero({required this.async});
  final AsyncValue<RevenueBreakdown> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      data: (b) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Revenus période', style: ArenaText.body),
          ArenaBigValue(
            adminMoney(b.collectedXaf),
            unit: 'XAF',
            color: ArenaColors.statusOk,
            size: 96,
          ),
          Text(
            'Marge nette : ${adminMoney(b.marginXaf)} XAF',
            style: ArenaText.body,
          ),
        ],
      ),
      loading: () => const ArenaSurface(
        accent: ArenaColors.statusOk,
        child: Center(
          child: CircularProgressIndicator(color: ArenaColors.statusOk),
        ),
      ),
      error: (e, _) => ArenaNotice(
        color: ArenaColors.neonRed,
        icon: Icons.error_outline,
        message: 'Erreur breakdown : $e',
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
            '— Frais processeur (V1 : 0)',
            '-${adminMoney(b.processorFeesXaf)}',
            _RowKind.negative
          ),
          (
            '= MARGE NETTE',
            '${adminMoney(b.marginXaf)} XAF',
            _RowKind.positive
          ),
        ];
        return ArenaCard(
          borderColor: ArenaColors.statusOk,
          child: Row(
            children: [
              Column(
                children: [
                  SuperRing(
                    ratio: b.marginPct / 100,
                    value: '${b.marginPct.round()}%',
                    color: ArenaColors.statusOk,
                    size: 108,
                  ),
                  const SizedBox(height: ArenaSpacing.sm),
                  Text(
                    'Marge ${b.marginPct.toStringAsFixed(1)}%',
                    style: ArenaText.h3,
                  ),
                ],
              ),
              const SizedBox(width: ArenaSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final r in rows)
                      _BreakdownRow(label: r.$1, value: r.$2, kind: r.$3),
                  ],
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const ArenaSurface(
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Erreur : $e',
        style: ArenaText.body.copyWith(color: ArenaColors.neonRed),
      ),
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
    final color = switch (kind) {
      _RowKind.neutral => ArenaColors.bone,
      _RowKind.negative => ArenaColors.neonRed,
      _RowKind.positive => ArenaColors.statusOk,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: ArenaText.bodyMuted),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              style: ArenaText.h1.copyWith(
                color: color,
                fontSize: kind == _RowKind.positive ? 28 : 24,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompetitionsTable extends StatelessWidget {
  const _CompetitionsTable({required this.async});
  final AsyncValue<List<CompetitionRevenue>> async;

  @override
  Widget build(BuildContext context) {
    return async.when(
      data: (rows) {
        if (rows.isEmpty) {
          return const ArenaNotice(
            color: ArenaColors.silver,
            icon: Icons.info_outline,
            message: 'Aucune compétition active à afficher.',
          );
        }
        final top = rows.fold<double>(
          1,
          (acc, r) => r.revenueXaf > acc ? r.revenueXaf : acc,
        );
        return Column(
          children: [
            for (final r in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                child: ArenaSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: SuperName(r.name, maxLines: null)),
                          const SizedBox(width: ArenaSpacing.md),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('Revenu', style: ArenaText.bodyMuted),
                              Text(
                                adminMoney(r.revenueXaf),
                                style: ArenaText.h1.copyWith(
                                  color: ArenaColors.statusOk,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Text(
                        'Inscrits ${r.registeredCount} · '
                        'Commission ${adminMoney(r.commissionXaf)}',
                        style: ArenaText.body,
                      ),
                      const SizedBox(height: ArenaSpacing.sm),
                      SuperBar(
                        value: r.revenueXaf / top,
                        color: ArenaColors.statusOk,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
      loading: () => const Padding(
        padding: EdgeInsets.all(ArenaSpacing.lg),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Text(
        'Erreur : $e',
        style: ArenaText.body.copyWith(color: ArenaColors.neonRed),
      ),
    );
  }
}
