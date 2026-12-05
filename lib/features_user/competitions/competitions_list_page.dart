import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/utils/date_formatter.dart';
import 'package:arena/data/models/competition.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/tutorial_video.dart';
import 'package:arena/data/repositories/competition_repository.dart';
import 'package:arena/data/repositories/game_settings_repository.dart';
import 'package:arena/data/repositories/payment_repository.dart';
import 'package:arena/features_shared/widgets/arena_perspective_gallery.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_shared/widgets/error_state.dart';
import 'package:arena/features_user/competitions/widgets/competition_filter_chips.dart';
import 'package:arena/features_user/competitions/widgets/competition_list_card.dart';
import 'package:arena/features_user/home/widgets/tutorial_video_section.dart';
import 'package:arena/features_user/payments/payment_method.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// PHASE 4 — list of competitions, organised by game in a [TabBar].
///
/// Maps to screen #10 of `arena_v2.html`. Lot C.1 avait consolidé les chips
/// dans un `ArenaFilterMenu`. Évolution : il n'y a plus d'onglet « Tous » —
/// **un onglet par jeu** ([GameType]), chacun ne montrant que ses compétitions
/// (filtrage serveur via `competitionsListProvider(game)`). Chaque onglet
/// conserve son **propre** filtrage statut + tarif, indépendant des autres
/// (état préservé d'un onglet à l'autre via [AutomaticKeepAliveClientMixin]).
///
/// Le rendu des cards et la logique des filtres (enums `StatusBucket` /
/// `PricingBucket`) sont extraits dans `widgets/`.
///
/// Les onglets ne montrent que les jeux ACTIFS (réglage super-admin) ; si un
/// jeu est (dés)activé, la clé change et les onglets sont reconstruits avec un
/// TabController de la bonne longueur.
class CompetitionsListPage extends ConsumerWidget {
  const CompetitionsListPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final games = enabledGamesOf(ref, order: _orderedGames);
    return _GameTabs(
      key: ValueKey(games.map((g) => g.value).join(',')),
      games: games,
    );
  }
}

class _GameTabs extends StatefulWidget {
  const _GameTabs({required this.games, super.key});

  final List<GameType> games;

  @override
  State<_GameTabs> createState() => _CompetitionsListPageState();
}

/// Ordre d'affichage des onglets — **Dames en 1er**, eFootball en 2e, EA FC
/// en 3e. Liste LOCALE (l'enum [GameType] garde son ordre natif pour ne pas
/// casser les effets de bord ailleurs) : on mappe systématiquement l'index
/// d'onglet → jeu via cette liste.
const _orderedGames = <GameType>[
  GameType.draughts,
  GameType.efootball,
  GameType.eaSportsFc,
  GameType.dreamLeague,
  GameType.chess,
];

/// Couleur d'accent par jeu (indicateur + label actif de l'onglet).
Color _gameAccent(GameType g) => switch (g) {
      GameType.draughts => ArenaColors.gameDraughts,
      GameType.efootball => ArenaColors.gameEfoot,
      GameType.eaSportsFc => ArenaColors.gameFc,
      GameType.dreamLeague => ArenaColors.gameDream,
      GameType.chess => ArenaColors.gameChess,
    };

class _CompetitionsListPageState extends State<_GameTabs>
    with SingleTickerProviderStateMixin {
  List<GameType> get _games => widget.games;

  // Un onglet par jeu. (Le « Prochain match » vit désormais sur chaque page
  // de compétition, pas ici.)
  late final TabController _tab =
      TabController(length: _games.length, vsync: this);

  @override
  void initState() {
    super.initState();
    // Recalcule l'accent (indicateur + label actif) à chaque changement
    // d'onglet — y compris pendant le swipe (index courant suivi).
    _tab.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tab
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _gameAccent(_games[_tab.index]);
    return ArenaScreenBackground(
      child: Column(
        children: [
          const TutorialBannerSection(page: TutorialPage.competitions),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              ArenaSpacing.md,
              ArenaSpacing.sm,
              ArenaSpacing.md,
              0,
            ),
            child: TabBar(
              controller: _tab,
              // Les tuiles illustrées portent elles-mêmes leur état : pas de
              // pilule derrière.
              indicator: const BoxDecoration(),
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              tabs: [
                for (var i = 0; i < _games.length; i++)
                  Tab(
                    height: 88,
                    child: _GameTile(
                      game: _games[i],
                      accent: accent,
                      active: _tab.index == i,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                for (final g in _games)
                  _CompetitionTab(key: ValueKey(g), game: g),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tuile illustrée d'un jeu : visuel, libellé en pied, contour lumineux et halo
/// quand elle est active.
class _GameTile extends StatelessWidget {
  const _GameTile({
    required this.game,
    required this.accent,
    required this.active,
  });

  final GameType game;
  final Color accent;
  final bool active;

  static const double _radius = 16;

  static String _visual(GameType g) => switch (g) {
        GameType.efootball => ArenaVisuals.football,
        GameType.draughts => ArenaVisuals.draughts,
        GameType.eaSportsFc => ArenaVisuals.mobileFc,
        GameType.dreamLeague => ArenaVisuals.dreamLeague,
        GameType.chess => ArenaVisuals.chess,
      };

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 84,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radius),
        boxShadow: active ? ArenaUltra.glow(accent) : null,
      ),
      child: CustomPaint(
        foregroundPainter: ArenaEdgePainter(
          gradient: active ? ArenaUltra.edge(accent) : ArenaUltra.glassEdge,
          radius: _radius,
          width: active ? 2 : 1,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius),
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: active ? 1 : 0.5,
                  child: ArenaVisual(
                    asset: _visual(game),
                    veil: ArenaVeil.bottom, opaque: true,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _tabLabel(game),
                      style: ArenaText.cta.copyWith(
                        fontSize: 16,
                        color: active ? ArenaColors.bone : ArenaColors.pearl,
                      ),
                    ),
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

/// Libellé court et pro (sans emoji) pour l'onglet d'un jeu — `GameType.label`
/// peut être long (« Dream League Soccer »).
String _tabLabel(GameType g) => switch (g) {
      GameType.draughts => 'Dames',
      GameType.efootball => 'eFootball',
      GameType.eaSportsFc => 'Mobile FC',
      GameType.dreamLeague => 'Dream League',
      GameType.chess => 'Échecs',
    };

/// Onglet d'un jeu : la liste filtrée d'un seul [GameType], avec son propre
/// état de filtres (statut + tarif) maintenu indépendamment des autres onglets.
class _CompetitionTab extends ConsumerStatefulWidget {
  const _CompetitionTab({required this.game, super.key});

  final GameType game;

  @override
  ConsumerState<_CompetitionTab> createState() => _CompetitionTabState();
}

class _CompetitionTabState extends ConsumerState<_CompetitionTab>
    with AutomaticKeepAliveClientMixin {
  // L'onglet démarre sur « À venir » (plus de menu de filtres groupé : les
  // statuts sont exposés directement en chips ci-dessous). Pas d'option
  // « Toutes » côté user, cf. #168.
  StatusBucket _bucket = StatusBucket.upcoming;
  // Filtre tarif : « Toutes » par défaut (gratuites + payantes).
  PricingBucket _pricing = PricingBucket.all;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context); // requis par AutomaticKeepAliveClientMixin
    final l10n = AppLocalizations.of(context);
    final async = ref.watch(competitionsListProvider(widget.game));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ArenaSpacing.lg,
            ArenaSpacing.md,
            ArenaSpacing.lg,
            ArenaSpacing.sm,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StatusChips(
                current: _bucket,
                onChanged: (b) => setState(() => _bucket = b),
              ),
              _PricingChips(
                current: _pricing,
                onChanged: (p) => setState(() => _pricing = p),
              ),
            ],
          ),
        ),
        Expanded(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(
              description: e.toString(),
              onRetry: () =>
                  ref.invalidate(competitionsListProvider(widget.game)),
            ),
            data: (items) {
              final filtered = items
                  .where((c) => _bucket.matches(c.status))
                  .where((c) => _pricing.matches(c))
                  .toList();
              if (filtered.isEmpty) {
                return EmptyState(
                  icon: Icons.sports_esports_outlined,
                  title: '${l10n.compListEmptyTitleGamePrefix}'
                      '${widget.game.label}',
                  description: l10n.compListEmptyDesc,
                );
              }
              final registeredIds =
                  ref.watch(myRegisteredCompetitionIdsProvider).valueOrNull ??
                      const <String>{};
              final pendingByComp =
                  ref.watch(myPendingPaymentByCompetitionProvider);
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(competitionsListProvider(widget.game));
                  await ref.read(competitionsListProvider(widget.game).future);
                },
                child: ArenaPerspectiveGallery(
                  // Changer de filtre repart de la première carte.
                  key: ValueKey((_bucket, _pricing)),
                  ids: [for (final c in filtered) c.id],
                  itemBuilder: (context, i) {
                    final c = filtered[i];
                    final isReg = registeredIds.contains(c.id);
                    final pending = pendingByComp[c.id];
                    return CompetitionListCard(
                      competition: c,
                      isRegistered: isReg,
                      hasPendingPayment: pending != null,
                      onTap: () => _onCardTap(
                        context,
                        c,
                        registeredIds,
                        pending,
                      ),
                      onRegister: !isReg && c.canRegister
                          ? () => _onRegisterTap(context, c, pending)
                          : null,
                    );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }

}

/// Chips de filtre de statut — remplacent l'ancien menu groupé
/// `ArenaFilterMenu`. Pas d'option « Toutes » (cf. #168) ; trois statuts :
/// à venir / en cours / terminé. L'onglet démarre sur « À venir ».
class _StatusChips extends StatelessWidget {
  const _StatusChips({required this.current, required this.onChanged});

  final StatusBucket current;
  final ValueChanged<StatusBucket> onChanged;

  static const _options = <(StatusBucket, Color)>[
    (StatusBucket.upcoming, ArenaColors.signalBlue),
    (StatusBucket.ongoing, ArenaColors.statusWarn),
    (StatusBucket.toReprogram, ArenaColors.statusWarn),
    (StatusBucket.completed, ArenaColors.silver),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (b, accent) in _options) ...[
            _FilterPill(
              label: b.labelOf(l10n),
              accent: accent,
              active: b == current,
              onTap: () => onChanged(b),
            ),
            const SizedBox(width: ArenaSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// Chips de filtre tarif (Toutes / Gratuites / Payantes). « Toutes » par
/// défaut afin d'afficher gratuites + payantes.
class _PricingChips extends StatelessWidget {
  const _PricingChips({required this.current, required this.onChanged});

  final PricingBucket current;
  final ValueChanged<PricingBucket> onChanged;

  static const _options = <(PricingBucket, Color)>[
    (PricingBucket.all, ArenaColors.signalBlue),
    (PricingBucket.free, ArenaColors.statusOk),
    (PricingBucket.paid, ArenaColors.tierGoldWarm),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (p, accent) in _options) ...[
            _FilterPill(
              label: p.labelOf(l10n),
              accent: accent,
              active: p == current,
              onTap: () => onChanged(p),
            ),
            const SizedBox(width: ArenaSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// Pastille de filtre générique (statut ou tarif) : verre teinté si active,
/// verre neutre sinon. Libellé toujours clair, zone tactile de 44 px.
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.accent,
    required this.active,
    required this.onTap,
  });

  final String label;
  final Color accent;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(ArenaRadius.round),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            gradient: active ? ArenaUltra.tint(accent) : ArenaUltra.glass,
            borderRadius: BorderRadius.circular(ArenaRadius.round),
            border: Border.all(
              color: active ? accent : ArenaColors.borderHi,
              width: active ? 1.5 : 1,
            ),
          ),
          child: Text(
            label,
            style: ArenaText.button.copyWith(
              color: active ? ArenaColors.bone : ArenaColors.silver,
            ),
          ),
        ),
      ),
    );
  }
}

void _onCardTap(
  BuildContext context,
  Competition c,
  Set<String> registeredIds,
  PaymentRecord? pending,
) {
  // Si déjà inscrit → accès direct au détail (bracket / matches / etc).
  if (registeredIds.contains(c.id)) {
    context.push(UserRoutes.competitionPath(c.id));
    return;
  }
  // Si la comp n'accepte plus d'inscription (annulée/terminée/etc.) →
  // on ouvre la vue gated du détail qui explique pourquoi, plutôt que
  // de pousser inutilement vers la confirmation d'inscription.
  if (!c.canRegister) {
    context.push(UserRoutes.competitionPath(c.id));
    return;
  }
  // Sinon, s'il y a un paiement en attente, on saute la confirmation
  // et P1/P2 et on ré-ouvre P3 directement.
  _onRegisterTap(context, c, pending);
}

void _onRegisterTap(
  BuildContext context,
  Competition c,
  PaymentRecord? pending,
) {
  if (pending != null) {
    _resumeProcessing(context, c, pending);
    return;
  }
  _openInscriptionFlow(context, c);
}

void _resumeProcessing(
  BuildContext context,
  Competition c,
  PaymentRecord pending,
) {
  context.push(
    UserRoutes.paymentProcessing,
    extra: PaymentProcessingArgs(
      paymentId: pending.id,
      operator: PaymentOperator.fromCode(
        pending.payerMethod ?? 'MTN_MOMO',
        label: pending.operatorLabel,
      ),
      amountXaf: pending.amountLocal.round(),
      competitionName: c.name,
      maskedPhone: pending.payerPhone ?? '+••• •• •• ••',
    ),
  );
}

void _openInscriptionFlow(BuildContext context, Competition c) {
  // Le contrôle d'installation (jeux externes) est affiché AU-DESSUS du
  // checkout (RegistrationConfirmPage), plus depuis la liste.
  final l10n = AppLocalizations.of(context);
  final dateLabel = formatRelativeDate(c.startDate);
  context.push(
    UserRoutes.registrationConfirmPath(c.id),
    extra: RegistrationConfirmArgs(
      competitionName: c.name,
      game: c.game,
      gameLabel: c.game.label,
      gameEmoji: _gameEmoji(c.game),
      dateLabel: dateLabel,
      formatLabel: _formatLabel(l10n, c.format),
      entryFeeXaf: c.registrationFee.round(),
      totalPrizeXaf: c.prizePoolLocal.round(),
      prizeDistribution: c.prizeDistribution,
      prizeGifts: c.prizeGifts,
      androidStoreUrl: c.androidStoreUrl,
      iosStoreUrl: c.iosStoreUrl,
      currency: c.registrationCurrency,
    ),
  );
}

String _gameEmoji(GameType g) => switch (g) {
      GameType.efootball => '⚽',
      GameType.draughts => '🔴',
      GameType.eaSportsFc => '🎮',
      GameType.dreamLeague => '🥅',
      GameType.chess => '♟️',
    };

String _formatLabel(AppLocalizations l10n, TournamentFormat f) => switch (f) {
      TournamentFormat.singleElimination => l10n.compListFormatSingleElim,
      TournamentFormat.groupsThenKnockout => l10n.compListFormatGroupsKnockout,
      TournamentFormat.roundRobin => l10n.compListFormatRoundRobin,
    };
