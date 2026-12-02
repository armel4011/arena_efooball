import 'package:arena/core/router/admin_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/repositories/admin/admin_competitions_repository.dart';
import 'package:arena/features_admin/competitions_admin/widgets/competition_form_widgets.dart'
    show AdminOptionChip, adminGameVisual;
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_badge.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_shared/widgets/arena_perspective_gallery.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · A7 — admin competitions list.
///
/// Reads `competitions` via [adminCompetitionsProvider]. Filters are
/// applied client-side (cf. repo doc). Tap a card → detail; the chip
/// counts reflect the filtered subset of the realtime feed.
///
/// Maps to screen A7 of `arena_v2.html`.
class AdminCompetitionsListPage extends ConsumerStatefulWidget {
  const AdminCompetitionsListPage({super.key});

  @override
  ConsumerState<AdminCompetitionsListPage> createState() =>
      _AdminCompetitionsListPageState();
}

class _AdminCompetitionsListPageState
    extends ConsumerState<AdminCompetitionsListPage> {
  CompetitionStatus? _statusFilter;
  GameType? _gameFilter;

  @override
  Widget build(BuildContext context) {
    final filter = AdminCompetitionsFilter(
      status: _statusFilter,
      game: _gameFilter,
    );
    final list = ref.watch(adminCompetitionsProvider(filter));

    return Scaffold(
      appBar: ArenaAppBar(
        title: 'TOURNOIS',
        actions: [
          ArenaSurface(
            radius: 14,
            padding: EdgeInsets.zero,
            child: IconButton(
              icon: const Icon(Icons.add, color: ArenaColors.bone),
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
              onPressed: () => context.push(AdminRoutes.competitionsCreate),
            ),
          ),
        ],
      ),
      body: ArenaScreenBackground(
        accent: ArenaColors.neonRed,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  ArenaSpacing.lg,
                  ArenaSpacing.lg,
                  ArenaSpacing.lg,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ArenaSectionTitle(
                      'FILTRES',
                      color: ArenaColors.neonRed,
                    ),
                    const SizedBox(height: ArenaSpacing.sm),
                    _StatusChipsRow(
                      current: _statusFilter,
                      onTap: (s) => setState(() => _statusFilter = s),
                    ),
                    const SizedBox(height: ArenaSpacing.sm),
                    _GameChipsRow(
                      current: _gameFilter,
                      onTap: (g) => setState(() => _gameFilter = g),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: list.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(ArenaSpacing.lg),
                      child: Text(
                        'Erreur de chargement : $e',
                        style: ArenaText.bodyMuted,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  data: (comps) => comps.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(ArenaSpacing.lg),
                            child: Text(
                              'Aucune compétition pour ce filtre.',
                              style: ArenaText.bodyMuted,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ArenaPerspectiveGallery(
                          // Changer de filtre repart de la première carte.
                          key: ValueKey((_statusFilter, _gameFilter)),
                          ids: [for (final c in comps) c.id],
                          itemBuilder: (context, i) =>
                              _CompCard(competition: comps[i]),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChipsRow extends StatelessWidget {
  const _StatusChipsRow({required this.current, required this.onTap});
  final CompetitionStatus? current;
  final ValueChanged<CompetitionStatus?> onTap;

  // Pas d'option « Toutes » : aucune sélection (current == null) = tous les
  // statuts. Re-toucher la puce active la désélectionne (retour à « tous »).
  static const _items = <(CompetitionStatus, String)>[
    (CompetitionStatus.ongoing, 'Live'),
    (CompetitionStatus.registrationOpen, 'À venir'),
    (CompetitionStatus.toReprogram, 'À reprogrammer'),
    (CompetitionStatus.draft, 'Draft'),
    (CompetitionStatus.completed, 'Terminées'),
    (CompetitionStatus.cancelled, 'Annulées'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (status, label) in _items)
            Padding(
              padding: const EdgeInsets.only(right: ArenaSpacing.sm),
              child: AdminOptionChip(
                label: label,
                active: status == current,
                onTap: () => onTap(status == current ? null : status),
              ),
            ),
        ],
      ),
    );
  }
}

class _GameChipsRow extends StatelessWidget {
  const _GameChipsRow({required this.current, required this.onTap});
  final GameType? current;
  final ValueChanged<GameType?> onTap;

  static const _items = <(GameType?, String)>[
    (null, 'Tous'),
    (GameType.efootball, 'eFoot'),
    (GameType.draughts, 'Dames'),
    (GameType.eaSportsFc, 'Mobile FC'),
    (GameType.dreamLeague, 'Dream League'),
    (GameType.chess, 'Échecs'),
  ];

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (game, label) in _items)
            Padding(
              padding: const EdgeInsets.only(right: ArenaSpacing.sm),
              child: AdminOptionChip(
                label: label,
                active: game == current,
                color: ArenaColors.signalBlueDark,
                onTap: () => onTap(game),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompCard extends ConsumerWidget {
  const _CompCard({required this.competition});
  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = _visualFor(competition.status);
    final kvs = _kvsFor(competition);
    final showActions = competition.status == CompetitionStatus.ongoing ||
        competition.status == CompetitionStatus.registrationOpen;
    final isSuperAdmin = ref.watch(currentProfileProvider).maybeWhen(
          data: (p) => p?.isSuperAdmin ?? false,
          orElse: () => false,
        );
    final footerNote = competition.status == CompetitionStatus.draft
        ? 'Brouillon, pas publié'
        : null;

    return ArenaSurface(
      accent: visual.color,
      image: adminGameVisual(competition.game),
      onTap: () =>
          context.push(AdminRoutes.competitionDetailPath(competition.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: ArenaBadge(
                    label: visual.label,
                    variant: visual.variant,
                  ),
                ),
              ),
              const SizedBox(width: ArenaSpacing.sm),
              Text(
                '#${competition.id.substring(0, 6).toUpperCase()}',
                style: ArenaText.mono,
              ),
            ],
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Text(
            competition.name.toUpperCase(),
            style: ArenaText.display.copyWith(fontSize: 38),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Wrap(
            spacing: ArenaSpacing.xxl,
            runSpacing: ArenaSpacing.sm,
            children: [
              for (final (k, v) in kvs)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v, style: ArenaText.h1.copyWith(fontSize: 26)),
                    Text(
                      k,
                      style:
                          ArenaText.bodyMuted.copyWith(color: ArenaColors.bone),
                    ),
                  ],
                ),
            ],
          ),
          if (footerNote != null)
            Padding(
              padding: const EdgeInsets.only(top: ArenaSpacing.xs),
              child: Text(footerNote, style: ArenaText.body),
            ),
          if (showActions) ...[
            const SizedBox(height: ArenaSpacing.md),
            Row(
              children: [
                Expanded(
                  child: ArenaButton(
                    label: 'VOIR',
                    variant: ArenaButtonVariant.secondary,
                    fullWidth: true,
                    onPressed: () => context.push(
                      AdminRoutes.competitionDetailPath(competition.id),
                    ),
                  ),
                ),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: ArenaButton(
                    label: 'BRACKET',
                    variant: ArenaButtonVariant.secondary,
                    fullWidth: true,
                    onPressed: () => context.push(
                      AdminRoutes.bracketPath(competition.id),
                    ),
                  ),
                ),
                const SizedBox(width: ArenaSpacing.sm),
                Expanded(
                  child: ArenaButton(
                    label: 'ANNULER',
                    variant: ArenaButtonVariant.danger,
                    fullWidth: true,
                    onPressed: () => _confirmCancel(context, ref),
                  ),
                ),
              ],
            ),
          ],
          if (isSuperAdmin) ...[
            const SizedBox(height: ArenaSpacing.sm),
            ArenaButton(
              label: '🗑 SUPPRIMER',
              variant: ArenaButtonVariant.secondary,
              fullWidth: true,
              onPressed: () => _confirmDelete(context, ref),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirmCancel(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Annuler la compétition ?'),
        content: Text(
          "L'opération est irréversible côté joueurs : la compétition "
          'passe en cancelled. Les remboursements seront déclenchés en '
          'PHASE 11bis.',
          style: ArenaTypography.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('NON'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
            child: const Text('OUI, ANNULER'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(adminCompetitionsRepositoryProvider)
          .cancel(competition.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('« ${competition.name} » annulée.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : $e')),
      );
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Supprimer définitivement ?'),
        content: Text(
          'Cette compétition et tous ses paiements liés seront effacés '
          'de la DB. Les inscriptions et matches cascadent automatiquement. '
          'Cette action est IRRÉVERSIBLE.',
          style: ArenaTypography.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: const Text('NON'),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.neonRed),
            child: const Text('OUI, SUPPRIMER'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(adminCompetitionsRepositoryProvider)
          .delete(competition.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Compétition supprimée.')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Échec : $e')),
      );
    }
  }
}

class _StatusVisual {
  const _StatusVisual({
    required this.label,
    required this.color,
    required this.variant,
  });
  final String label;
  final Color color;
  final ArenaBadgeVariant variant;
}

_StatusVisual _visualFor(CompetitionStatus status) {
  switch (status) {
    case CompetitionStatus.ongoing:
      return const _StatusVisual(
        label: 'LIVE',
        color: ArenaColors.neonRed,
        variant: ArenaBadgeVariant.live,
      );
    case CompetitionStatus.registrationOpen:
      return const _StatusVisual(
        label: 'À VENIR',
        color: ArenaColors.signalBlue,
        variant: ArenaBadgeVariant.info,
      );
    case CompetitionStatus.registrationClosed:
      return const _StatusVisual(
        label: 'INSCRIPTIONS CLOSES',
        color: ArenaColors.statusWarn,
        variant: ArenaBadgeVariant.warn,
      );
    case CompetitionStatus.toReprogram:
      return const _StatusVisual(
        label: 'À REPROGRAMMER',
        color: ArenaColors.statusWarn,
        variant: ArenaBadgeVariant.warn,
      );
    case CompetitionStatus.draft:
      return const _StatusVisual(
        label: 'DRAFT',
        color: ArenaColors.statusWarn,
        variant: ArenaBadgeVariant.warn,
      );
    case CompetitionStatus.completed:
      return const _StatusVisual(
        label: 'TERMINÉ',
        color: ArenaColors.silver,
        variant: ArenaBadgeVariant.neutral,
      );
    case CompetitionStatus.cancelled:
      return const _StatusVisual(
        label: 'ANNULÉ',
        color: ArenaColors.neonRed,
        variant: ArenaBadgeVariant.danger,
      );
  }
}

List<(String, String)> _kvsFor(Competition c) {
  final fmt = NumberFormat('#,###', 'fr_FR');
  final prize = fmt.format(c.prizePoolLocal.round()).replaceAll(',', ' ');
  final out = <(String, String)>[
    ('Inscrits', '${c.currentPlayers}/${c.maxPlayers}'),
  ];
  if (c.prizePoolLocal > 0) {
    out.add(
      (
        'Récompense',
        '$prize ${c.prizePoolCurrency ?? c.registrationCurrency}',
      ),
    );
  }
  if (c.status == CompetitionStatus.registrationOpen ||
      c.status == CompetitionStatus.draft) {
    out.add(('Démarre', DateFormat("dd/MM HH'h'").format(c.startDate)));
  }
  return out;
}
