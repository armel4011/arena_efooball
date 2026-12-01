part of 'desktop_competition_detail_page.dart';

// ─────────────────────────────────────────────────────────────────────
// Header
// ─────────────────────────────────────────────────────────────────────

class _CompetitionHeaderBar extends StatelessWidget {
  const _CompetitionHeaderBar({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final visual = competitionStatusVisual(competition.status);
    return ArenaSurface(
      accent: visual.color,
      image: desktopGameVisual(competition.game),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              DesktopStatusBadge(visual: visual),
              const SizedBox(width: 16),
              Text(
                '#${competition.id.substring(0, 6).toUpperCase()}',
                style: ArenaText.mono.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaChromeText(
            competition.name,
            style: ArenaText.display,
            fit: true,
          ),
          Text(
            '${competition.game.label} · '
            '${competitionFormatLabel(competition.format)}',
            style: ArenaText.body.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────
// Onglet Infos
// ─────────────────────────────────────────────────────────────────────

class _InfosTab extends StatelessWidget {
  const _InfosTab({required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final facts = ArenaRowGroup(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      children: [
        _InfoRow(label: 'Jeu', value: c.game.label),
        _InfoRow(
          label: 'Format',
          value: competitionFormatLabel(c.format),
        ),
        _InfoRow(
          label: 'Joueurs',
          value: '${c.currentPlayers}/${c.maxPlayers}',
        ),
        _InfoRow(
          label: 'Début',
          value: DateFormat('dd/MM/yyyy HH:mm', 'fr')
              .format(c.startDate.toLocal()),
        ),
        if (c.registrationFee > 0)
          _InfoRow(
            label: 'Inscription',
            value: '${c.registrationFee} ${c.registrationCurrency}',
          ),
        _InfoRow(
          label: 'Commission',
          value: '${c.commissionPct.round()}%',
        ),
        _InfoRow(
          label: 'Bracket auto',
          value: c.autoGenerateBracket ? 'Activé' : 'Désactivé',
        ),
        _InfoRow(
          label: 'Intervalle rounds',
          value: _intervalLabel(c.matchIntervalMinutes),
        ),
        _InfoRow(
          label: 'Inscriptions restantes',
          value: c.spotsLeft == 0 ? 'Quota atteint' : '${c.spotsLeft} place(s)',
        ),
        _InfoRow(
          label: 'À la une',
          value: c.isPinned ? '📌 Épinglée' : 'Non épinglée',
        ),
      ],
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 104,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _KeyFigure(
                  label: 'Joueurs',
                  value: '${c.currentPlayers}/${c.maxPlayers}',
                  color: ArenaColors.signalBlue,
                ),
              ),
              if (c.registrationFee > 0) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: _KeyFigure(
                    label: 'Inscription (${c.registrationCurrency})',
                    value: NumberFormat('#,##0.##', 'fr')
                        .format(c.registrationFee),
                    color: ArenaColors.tierGoldWarm,
                  ),
                ),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: _KeyFigure(
                  label: 'Commission',
                  value: '${c.commissionPct.round()}%',
                  color: ArenaColors.statusOk,
                ),
              ),
            ],
          ),
        ),
        if (c.description != null && c.description!.isNotEmpty) ...[
          const SizedBox(height: 20),
          const ArenaSectionTitle('DESCRIPTION'),
          const SizedBox(height: 8),
          Text(
            c.description!,
            style: ArenaText.body.copyWith(fontSize: 13),
          ),
        ],
      ],
    );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 16),
      children: [
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 760
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [summary, const SizedBox(height: 16), facts],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 37, child: summary),
                    const SizedBox(width: 20),
                    Expanded(flex: 63, child: facts),
                  ],
                ),
        ),
      ],
    );
  }

  static String _intervalLabel(int minutes) {
    if (minutes < 60) return '$minutes min';
    if (minutes < 1440) return '${minutes ~/ 60} h';
    final d = minutes ~/ 1440;
    return d == 1 ? '1 jour' : '$d jours';
  }
}

/// Tuile compacte « libellé + chiffre géant ».
class _KeyFigure extends StatelessWidget {
  const _KeyFigure({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => DesktopUltraCard(
        accent: color,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: ArenaText.body),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: ArenaBigValue(value, size: 46, color: null),
              ),
            ),
          ],
        ),
      );
}

/// Ligne de fiche : libellé gris, valeur en gras à droite.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Text(label, style: ArenaText.bodyMuted.copyWith(fontSize: 13)),
            const SizedBox(width: ArenaSpacing.md),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: ArenaText.h3,
              ),
            ),
          ],
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────
// Onglet Inscrits
// ─────────────────────────────────────────────────────────────────────

const List<DesktopColumn> _registrantColumns = [
  DesktopColumn('JOUEUR', flex: 6),
  DesktopColumn('PAYS', flex: 2),
  DesktopColumn('INSCRIPTION', flex: 3),
  DesktopColumn('STATUT', flex: 2),
];

class _RegistrantsTab extends ConsumerWidget {
  const _RegistrantsTab({required this.competitionId});

  final String competitionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminCompetitionRegistrantsProvider(competitionId));
    return async.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: InfoBar(
          title: const Text('Erreur'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Center(child: Text('Aucun inscrit pour le moment.'));
        }
        final confirmed = list.where((r) => r.status == 'confirmed').length;
        return ListView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          children: [
            Text(
              '${list.length} inscrit(s) · $confirmed confirmé(s)',
              style: ArenaText.h3.copyWith(color: ArenaColors.silver),
            ),
            const SizedBox(height: 12),
            DesktopTable(
              columns: _registrantColumns,
              rows: [
                for (final r in list)
                  DesktopTableRow(
                    columns: _registrantColumns,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 9,
                    ),
                    cells: [
                      Row(
                        children: [
                          DesktopAvatar(
                            name: r.username,
                            color: _registrantStatusVisual(r.status).color,
                            size: 30,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              r.username,
                              style: ArenaText.h3,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (r.role == UserRole.admin ||
                              r.role == UserRole.superAdmin) ...[
                            const SizedBox(width: 8),
                            DesktopStatusBadge(
                              visual: DesktopStatusVisual(
                                label: r.role == UserRole.superAdmin
                                    ? 'SUPER'
                                    : 'ADMIN',
                                color: ArenaColors.signalBlue,
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        r.countryCode,
                        style: ArenaText.body.copyWith(fontSize: 13),
                      ),
                      Text(
                        DateFormat('dd/MM/yyyy HH:mm', 'fr')
                            .format(r.registeredAt.toLocal()),
                        style: ArenaText.mono,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: DesktopStatusBadge(
                          visual: _registrantStatusVisual(r.status),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  static DesktopStatusVisual _registrantStatusVisual(String s) {
    switch (s) {
      case 'confirmed':
        return const DesktopStatusVisual(
          label: 'PAYÉ',
          color: ArenaColors.statusOk,
        );
      case 'pending':
        return const DesktopStatusVisual(
          label: 'EN ATTENTE',
          color: ArenaColors.statusWarn,
        );
      case 'refunded':
        return const DesktopStatusVisual(
          label: 'REMBOURSÉ',
          color: ArenaColors.neonRed,
        );
      case 'withdrawn':
        return const DesktopStatusVisual(
          label: 'RETRAIT',
          color: ArenaColors.neonRed,
        );
      default:
        return DesktopStatusVisual(
          label: s.toUpperCase(),
          color: ArenaColors.silver,
        );
    }
  }
}
