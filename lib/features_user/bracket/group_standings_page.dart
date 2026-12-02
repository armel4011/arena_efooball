import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/models/standings.dart';
import 'package:arena/data/repositories/profile_repository.dart';
import 'package:arena/data/repositories/standings_repository.dart';
import 'package:arena/features_shared/widgets/arena_avatar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_shared/widgets/error_state.dart';
import 'package:arena/features_user/match_room/widgets/match_players_header.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// PHASE 4.E — group-stage standings.
///
/// Renders one DataTable per group of the competition. Player display
/// names are stubbed (preview of the UUID) until the `profiles` join
/// lands in a later iteration.
class GroupStandingsPage extends ConsumerWidget {
  const GroupStandingsPage({required this.competitionId, super.key});

  final String competitionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(competitionStandingsProvider(competitionId));

    return ArenaScreenBackground(
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          description: e.toString(),
          onRetry: () =>
              ref.invalidate(competitionStandingsProvider(competitionId)),
        ),
        data: (buckets) {
          if (buckets.isEmpty) {
            return EmptyState(
              icon: Icons.table_chart_outlined,
              title: l10n.groupStandingsEmptyTitle,
              description: l10n.groupStandingsEmptyDescription,
            );
          }
          // Item 5 prompt 2026-05-19 — résout les profils des joueurs
          // une fois pour toutes les groupes (un seul round-trip) au lieu
          // d'afficher "Joueur abc123…" comme avant.
          final ids = <String>{
            for (final b in buckets)
              for (final r in b.rows) r.profileId,
          };
          final key = (ids.toList()..sort()).join(',');
          final peers = key.isEmpty
              ? const <String, Profile>{}
              : ref.watch(profilesByIdsProvider(key)).maybeWhen(
                    data: (m) => m,
                    orElse: () => const <String, Profile>{},
                  );
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(competitionStandingsProvider(competitionId));
              await ref
                  .read(competitionStandingsProvider(competitionId).future);
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(ArenaSpacing.lg),
              itemCount: buckets.length,
              itemBuilder: (_, i) =>
                  _GroupTable(bucket: buckets[i], peers: peers),
            ),
          );
        },
      ),
    );
  }
}

class _GroupTable extends StatelessWidget {
  const _GroupTable({required this.bucket, required this.peers});

  final StandingsBucket bucket;
  final Map<String, Profile> peers;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (bucket.rows.length >= 3)
            _Podium(bucket: bucket, peers: peers)
          else
            ArenaChromeText(
              bucket.group.name.toUpperCase(),
              style: ArenaText.display.copyWith(fontSize: 42),
              fit: true,
            ),
          const SizedBox(height: ArenaSpacing.sm),
          ArenaSurface(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DividerTheme(
                data: const DividerThemeData(color: ArenaColors.border),
                child: DataTable(
                headingRowHeight: 40,
                dataRowMinHeight: 52,
                dataRowMaxHeight: 56,
                columnSpacing: 12,
                horizontalMargin: 12,
                headingTextStyle: ArenaTypography.labelLarge.copyWith(
                  color: ArenaColors.textMuted,
                  fontSize: 11,
                ),
                dataTextStyle: ArenaTypography.bodyMedium,
                columns: [
                  const DataColumn(label: Text('#')),
                  DataColumn(label: Text(l10n.groupStandingsColPlayer)),
                  DataColumn(
                    label: Text(l10n.groupStandingsColPlayed),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColWins),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColDraws),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColLosses),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColGoalsFor),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColGoalsAgainst),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColDiff),
                    numeric: true,
                  ),
                  DataColumn(
                    label: Text(l10n.groupStandingsColPoints),
                    numeric: true,
                  ),
                ],
                rows: [
                  for (final r in bucket.rows)
                    _row(r, bucket.rows.length, l10n),
                ],
              ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  DataRow _row(GroupStandingRow r, int total, AppLocalizations l10n) {
    final pid = r.profileId;
    final peer = peers[pid];
    final label = peer?.username ??
        '${l10n.groupStandingsPlayerFallback}${pid.substring(0, 6)}…';
    final pos = r.position ?? bucket.rows.indexOf(r) + 1;
    final isLeader = pos == 1;
    return DataRow(
      color: isLeader
          ? WidgetStatePropertyAll(
              ArenaColors.warning.withValues(alpha: 0.14),
            )
          : null,
      cells: [
        DataCell(
          Text(
            '$pos',
            style: ArenaText.statValue.copyWith(
              color: isLeader ? ArenaColors.warning : ArenaColors.bone,
            ),
          ),
        ),
        DataCell(
          Row(
            children: [
              if (isLeader)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.emoji_events,
                    size: 14,
                    color: ArenaColors.warning,
                  ),
                ),
              Text(label),
            ],
          ),
        ),
        DataCell(Text('${r.played}')),
        DataCell(Text('${r.wins}')),
        DataCell(Text('${r.draws}')),
        DataCell(Text('${r.losses}')),
        DataCell(Text('${r.goalsFor}')),
        DataCell(Text('${r.goalsAgainst}')),
        DataCell(
          Text(
            r.goalDiff > 0 ? '+${r.goalDiff}' : '${r.goalDiff}',
            style: ArenaTypography.bodyMedium.copyWith(
              color: r.goalDiff > 0
                  ? ArenaColors.success
                  : (r.goalDiff < 0 ? ArenaColors.danger : null),
            ),
          ),
        ),
        DataCell(
          Text(
            '${r.points}',
            style: ArenaText.statValue.copyWith(color: ArenaColors.bone),
          ),
        ),
      ],
    );
  }
}

/// Trois premiers du groupe sur le visuel du podium.
class _Podium extends StatelessWidget {
  const _Podium({required this.bucket, required this.peers});

  final StandingsBucket bucket;
  final Map<String, Profile> peers;

  @override
  Widget build(BuildContext context) {
    int rank(GroupStandingRow r) => r.position ?? bucket.rows.indexOf(r) + 1;
    final rows = [...bucket.rows]
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    return ClipRRect(
      borderRadius: BorderRadius.circular(ArenaUltra.cardRadius),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ArenaVisual(
              asset: ArenaVisuals.podium,
              veil: ArenaVeil.screen, opaque: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(ArenaSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ArenaChromeText(
                  bucket.group.name.toUpperCase(),
                  style: ArenaText.display.copyWith(fontSize: 42),
                  fit: true,
                ),
                const SizedBox(height: ArenaSpacing.lg),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final i in const [1, 0, 2])
                      Expanded(
                        child: _PodiumSeat(
                          row: rows[i],
                          rank: rank(rows[i]),
                          peer: peers[rows[i].profileId],
                          first: i == 0,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PodiumSeat extends StatelessWidget {
  const _PodiumSeat({
    required this.row,
    required this.rank,
    required this.peer,
    required this.first,
  });

  final GroupStandingRow row;
  final int rank;
  final Profile? peer;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final name = peer?.username ?? '';
    final color = switch (rank) {
      1 => ArenaColors.warning,
      2 => ArenaColors.signalBlue,
      _ => ArenaColors.danger,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 2),
            ),
            child: ArenaAvatar(
              initials: name.isEmpty ? '?' : name.characters.first,
              color: matchAvatarColorFromHex(peer?.avatarColor) ??
                  ArenaAvatarColor.blue,
              size: first ? ArenaAvatarSize.xl : ArenaAvatarSize.lg,
              imageUrl: peer?.avatarUrl,
            ),
          ),
          const SizedBox(height: ArenaSpacing.xs),
          MatchPill(label: '$rank', color: color, dark: rank == 1),
          if (name.isNotEmpty)
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ArenaText.h3,
            ),
          // Points : même libellé que la colonne du tableau.
          Text(
            '${row.points} '
            '${AppLocalizations.of(context).groupStandingsColPoints}',
            textAlign: TextAlign.center,
            style: ArenaText.statValue.copyWith(color: ArenaColors.bone),
          ),
        ],
      ),
    );
  }
}
