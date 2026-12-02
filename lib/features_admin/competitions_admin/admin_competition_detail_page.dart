import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra_kit.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_actions_tab.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_header.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_infos_tab.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_matches_tab.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_ranking_tab.dart';
import 'package:arena/features_admin/competitions_admin/widgets/admin_competition_registrants_tab.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// PHASE 11 · A9 — admin competition detail with 5 tabs.
///
/// Reads the competition via the existing user-facing
/// [competitionByIdProvider] (it's already realtime and public). Les
/// matchs sont chargés par l'onglet dédié (`AdminCompetitionMatchesTab`).
/// Chaque onglet est extrait dans `widgets/` (PR 2026-05-17, refacto P1
/// audit followup) pour garder cette page sous la barre des 100 lignes.
///
/// Maps to screen A9 of `arena_v2.html`.
class AdminCompetitionDetailPage extends ConsumerWidget {
  const AdminCompetitionDetailPage({
    required this.competitionId,
    super.key,
  });

  final String competitionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compAsync = ref.watch(competitionByIdProvider(competitionId));

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: const ArenaAppBar(title: 'TOURNOI'),
        body: ArenaScreenBackground(
          accent: ArenaColors.neonRed,
          child: SafeArea(
            child: compAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(ArenaSpacing.lg),
                child: Text('Erreur : $e', style: ArenaText.bodyMuted),
              ),
              data: (comp) {
                if (comp == null) {
                  return Center(
                    child: Text(
                      'Compétition introuvable.',
                      style: ArenaText.bodyMuted,
                    ),
                  );
                }
                // La tête défile, les onglets restent en haut.
                return NestedScrollView(
                  headerSliverBuilder: (_, __) => [
                    SliverToBoxAdapter(
                      child: AdminCompetitionHeader(competition: comp),
                    ),
                    if (comp.lastBracketError != null)
                      SliverToBoxAdapter(
                        child: _BracketErrorBanner(
                          error: comp.lastBracketError!,
                          at: comp.lastBracketErrorAt,
                        ),
                      ),
                  ],
                  body: Column(
                    children: [
                      const SizedBox(height: ArenaSpacing.sm),
                      const TabBar(
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        padding: EdgeInsets.symmetric(
                          horizontal: ArenaSpacing.lg,
                        ),
                        tabs: [
                          Tab(text: 'INFOS'),
                          Tab(text: 'INSCRITS'),
                          Tab(text: 'MATCHS'),
                          Tab(text: 'CLASSEMENT'),
                          Tab(text: 'ACTIONS'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            AdminCompetitionInfosTab(competition: comp),
                            AdminCompetitionRegistrantsTab(
                              competitionId: comp.id,
                            ),
                            AdminCompetitionMatchesTab(competitionId: comp.id),
                            AdminCompetitionRankingTab(competitionId: comp.id),
                            AdminCompetitionActionsTab(competition: comp),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau d'alerte affiché quand la génération/scheduling AUTO du bracket a
/// échoué (colonne `competitions.last_bracket_error`, alimentée par les
/// triggers DB). Rend visible un échec autrement avalé en WARNING.
class _BracketErrorBanner extends StatelessWidget {
  const _BracketErrorBanner({required this.error, this.at});

  final String error;
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final whenLabel = at == null
        ? null
        : DateFormat('d MMM y · HH:mm', 'fr').format(at!.toLocal());
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ArenaSpacing.lg,
        ArenaSpacing.sm,
        ArenaSpacing.lg,
        0,
      ),
      child: ArenaNotice(
        color: ArenaColors.statusWarn,
        icon: Icons.warning_amber_rounded,
        title: 'Échec auto-bracket',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(error, style: ArenaText.body),
            if (whenLabel != null) ...[
              const SizedBox(height: 2),
              Text(whenLabel, style: ArenaText.monoSmall),
            ],
          ],
        ),
      ),
    );
  }
}
