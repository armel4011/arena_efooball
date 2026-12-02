import 'package:arena/core/theme/arena_fluent_theme.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/admin/admin_audit_log_repository.dart';
import 'package:arena/data/repositories/admin/admin_matches_repository.dart';
import 'package:arena/features_admin_desktop/competitions/desktop_competition_visuals.dart';
import 'package:arena/features_admin_desktop/shared/desktop_ultra.dart';
import 'package:arena/features_shared/auth_common/shared_auth_providers.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Liste desktop des matchs — tableau dense avec filtre de statut dans la
/// CommandBar. Réutilise [adminMatchesProvider] (stream realtime global).
///
/// Le paramètre [competitionId] permet d'afficher uniquement les matchs
/// d'une compétition (réutilisé comme onglet « Matchs » du détail). En
/// mode page complète (`competitionId == null`), affiche tous les matchs
/// de la plateforme dans une [ScaffoldPage] avec en-tête.
class DesktopMatchesListPage extends ConsumerStatefulWidget {
  const DesktopMatchesListPage({this.competitionId, super.key});

  /// Si non nul, filtre sur cette compétition et masque l'en-tête de page.
  final String? competitionId;

  @override
  ConsumerState<DesktopMatchesListPage> createState() =>
      _DesktopMatchesListPageState();
}

class _DesktopMatchesListPageState
    extends ConsumerState<DesktopMatchesListPage> {
  MatchStatus? _statusFilter;

  bool get _embedded => widget.competitionId != null;

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(
      adminMatchesProvider(
        AdminMatchesFilter(
          status: _statusFilter,
          competitionId: widget.competitionId,
        ),
      ),
    );

    final body = listAsync.when(
      loading: () => const Center(child: ProgressRing()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(ArenaDesktop.pagePadding),
        child: InfoBar(
          title: const Text('Impossible de charger les matchs'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
        ),
      ),
      data: (matches) {
        if (matches.isEmpty) {
          return const Center(child: Text('Aucun match pour ce filtre.'));
        }
        return _MatchesTable(matches: matches, embedded: _embedded);
      },
    );

    if (_embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
            child: Row(children: [_statusCombo()]),
          ),
          Expanded(child: body),
        ],
      );
    }

    return ScaffoldPage(
      padding: EdgeInsets.zero,
      header: DesktopPageTitle(
        'MATCHS',
        padding: kDesktopPageInsets,
        actions: [
          _statusCombo(),
          DesktopIconAction(
            icon: FluentIcons.refresh,
            tooltip: 'Actualiser',
            onPressed: () => ref.invalidate(adminMatchesProvider),
          ),
        ],
      ),
      content: body,
    );
  }

  Widget _statusCombo() {
    return SizedBox(
      width: 180,
      child: ComboBox<MatchStatus?>(
        value: _statusFilter,
        placeholder: const Text('Tous les statuts'),
        items: [
          const ComboBoxItem<MatchStatus?>(child: Text('Tous les statuts')),
          for (final s in _filterableStatuses)
            ComboBoxItem<MatchStatus?>(
              value: s,
              child: Text(matchStatusVisual(s).label),
            ),
        ],
        onChanged: (v) => setState(() => _statusFilter = v),
      ),
    );
  }

  static const _filterableStatuses = <MatchStatus>[
    MatchStatus.pending,
    MatchStatus.inProgress,
    MatchStatus.disputed,
    MatchStatus.completed,
  ];
}

// ─────────────────────────────────────────────────────────────────────
// Tableau
// ─────────────────────────────────────────────────────────────────────

class _MatchesTable extends StatelessWidget {
  const _MatchesTable({required this.matches, required this.embedded});

  final List<ArenaMatch> matches;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: embedded ? 0 : ArenaDesktop.pagePadding,
      ),
      children: [
        DesktopTable(
          columns: _matchColumns,
          rows: [for (final m in matches) _MatchRow(match: m)],
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

const List<DesktopColumn> _matchColumns = [
  DesktopColumn('RÉFÉRENCE', flex: 9),
  DesktopColumn('ROUND', flex: 5),
  DesktopColumn('JOUEURS', flex: 17),
  DesktopColumn('SCORE', flex: 7),
  DesktopColumn('STATUT', flex: 11),
  DesktopColumn('HORODATAGE', flex: 10),
  DesktopColumn('DIFFUSION', width: 118),
];

class _MatchRow extends ConsumerWidget {
  const _MatchRow({required this.match});

  final ArenaMatch match;

  /// Le HOME player détient la session de broadcast (fallback player1).
  String? get _homePlayerId => match.homePlayerId ?? match.player1Id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = matchStatusVisual(match.status);
    return DesktopTableRow(
      columns: _matchColumns,
      accent: switch (match.status) {
        MatchStatus.inProgress ||
        MatchStatus.scorePending ||
        MatchStatus.disputed ||
        MatchStatus.awaitingValidation =>
          visual.color,
        _ => null,
      },
      cells: [
        Text(
          'M-${match.id.substring(0, 6).toUpperCase()}',
          style: ArenaText.mono,
          overflow: TextOverflow.ellipsis,
        ),
        Text('${match.round ?? '—'}', style: ArenaText.h2),
        Row(
          children: [
            DesktopAvatar(
              name: _short(match.player1Id),
              color: visual.color,
              size: 30,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_short(match.player1Id)} vs ${_short(match.player2Id)}',
                style: ArenaText.h3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(_scoreText(match), style: ArenaText.h1),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: DesktopStatusBadge(visual: visual),
        ),
        Text(
          _timeText(match),
          style: ArenaText.mono.copyWith(color: ArenaColors.silver),
        ),
        _streamToggle(context, ref),
      ],
    );
  }

  /// Bouton de bascule de la diffusion live. Masqué si aucun joueur HOME
  /// n'est connu ou si le match est clôturé/annulé (rien à diffuser).
  Widget _streamToggle(BuildContext context, WidgetRef ref) {
    final homeId = _homePlayerId;
    final closed = match.status == MatchStatus.completed ||
        match.status == MatchStatus.cancelled;
    if (homeId == null || closed) return const SizedBox.shrink();

    final on = match.isStreamed;
    void onPressed() => _toggle(context, ref, homeId, enable: !on);
    return on
        ? DesktopCta(
            label: 'Couper',
            icon: FluentIcons.stop,
            onPressed: onPressed,
          )
        : DesktopGhostButton(
            label: 'Diffuser',
            icon: FluentIcons.streaming,
            onPressed: onPressed,
          );
  }

  Future<void> _toggle(
    BuildContext context,
    WidgetRef ref,
    String homePlayerId, {
    required bool enable,
  }) async {
    final adminId = ref.read(currentSessionProvider)?.user.id;
    if (adminId == null) return;
    try {
      await ref.read(adminMatchesRepositoryProvider).setManualStreaming(
            matchId: match.id,
            homePlayerId: homePlayerId,
            enabled: enable,
            adminId: adminId,
          );
      await ref.read(adminAuditLogRepositoryProvider).record(
        adminId: adminId,
        action: enable ? 'stream_enabled' : 'stream_disabled',
        targetType: 'match',
        targetId: match.id,
        afterState: {'home_player_id': homePlayerId, 'from': 'desktop_matches'},
      );
      if (!context.mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: Text(enable ? 'Diffusion activée' : 'Diffusion coupée'),
          severity: InfoBarSeverity.success,
          onClose: close,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      await displayInfoBar(
        context,
        builder: (context, close) => InfoBar(
          title: const Text('Échec de la bascule'),
          content: Text('$e'),
          severity: InfoBarSeverity.error,
          onClose: close,
        ),
      );
    }
  }

  static String _short(String? id) {
    if (id == null || id.length < 6) return 'TBD';
    return id.substring(0, 6);
  }

  static String _scoreText(ArenaMatch m) {
    final s1 = m.score1;
    final s2 = m.score2;
    if (s1 == null && s2 == null) return '—';
    return '${s1 ?? 0} - ${s2 ?? 0}';
  }

  static String _timeText(ArenaMatch m) {
    final t = m.finishedAt ?? m.startedAt ?? m.scheduledAt;
    if (t == null) return '—';
    return DateFormat('dd/MM HH:mm', 'fr').format(t.toLocal());
  }
}
