import 'package:arena/core/router/user_router.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/competition_enums.dart';
import 'package:arena/data/models/match_status.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_shared/widgets/arena_app_bar.dart';
import 'package:arena/features_shared/widgets/arena_screen_background.dart';
import 'package:arena/features_shared/widgets/empty_state.dart';
import 'package:arena/features_shared/widgets/error_state.dart';
import 'package:arena/features_user/auth/auth_providers.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:arena/features_user/match_room/widgets/match_locked_view.dart';
import 'package:arena/features_user/match_room/widgets/match_players_header.dart';
import 'package:arena/features_user/match_room/widgets/match_recording_lifecycle.dart';
import 'package:arena/features_user/match_room/widgets/match_role_intro.dart';
import 'package:arena/features_user/match_room/widgets/match_room_auto_refresh.dart';
import 'package:arena/features_user/match_room/widgets/match_room_join_marker.dart';
import 'package:arena/features_user/match_room/widgets/match_step_body.dart';
import 'package:arena/features_user/match_room/widgets/match_step_indicator.dart';
import 'package:arena/features_user/match_room/widgets/match_sync_view.dart';
import 'package:arena/features_user/match_room/widgets/match_ultra_parts.dart';
import 'package:arena/features_user/streaming/start_streaming_banner.dart';
import 'package:arena/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Where the current user stands relative to the match.
enum MatchRole {
  player1,
  player2,
  observer;

  bool isHomeOf(ArenaMatch m) {
    final selfMap = switch (this) {
      MatchRole.player1 => m.player1Id,
      MatchRole.player2 => m.player2Id,
      MatchRole.observer => null,
    };
    return selfMap != null && selfMap == m.homePlayerId;
  }

  static MatchRole resolve({required ArenaMatch match, String? selfId}) {
    if (selfId == null) return MatchRole.observer;
    if (selfId == match.player1Id) return MatchRole.player1;
    if (selfId == match.player2Id) return MatchRole.player2;
    return MatchRole.observer;
  }
}

/// Politique d'accès « T-5 min » à la salle de match : on n'entre qu'à partir
/// de 5 minutes avant `scheduledAt`. Retourne `null` si l'accès est ouvert,
/// sinon un record dont `opensAt` est l'heure d'ouverture (`null` = match pas
/// encore programmé → verrouillé sans rebours). Un match déjà actif ou terminé
/// n'est jamais verrouillé (on n'enferme pas un match en cours / clôturé).
({DateTime? opensAt})? matchAccessLock(ArenaMatch m) {
  const openOnceReached = {
    MatchStatus.inProgress,
    MatchStatus.scorePending,
    MatchStatus.awaitingValidation,
    MatchStatus.disputed,
    MatchStatus.completed,
    MatchStatus.forfeited,
    MatchStatus.cancelled,
  };
  if (openOnceReached.contains(m.status)) return null;
  final at = m.scheduledAt;
  if (at == null) return (opensAt: null);
  final opensAt = at.subtract(const Duration(minutes: 5));
  if (DateTime.now().isBefore(opensAt)) return (opensAt: opensAt);
  return null;
}

/// PHASE 5 + v2 redesign — Match Room shell.
///
/// Layout per `docs/arena_v2.html` #11 : ArenaAppBar → 4-step progress →
/// player avatars (HOME/AWAY) → step-specific body. The scoring,
/// recording-lifecycle and streaming-banner wiring from v1 stays intact ;
/// only the chrome and the share-code / room-ready surfaces are restyled
/// to match the v2 mockup.
///
/// Tous les widgets (header, steps, score flow, ...) sont extraits dans
/// `widgets/` (PR 2026-05-17, refacto P1 audit followup) pour garder
/// cette page sous la barre des 150 lignes.
class MatchRoomPage extends ConsumerWidget {
  const MatchRoomPage({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final l10n = AppLocalizations.of(context);
    final async = widgetRef.watch(matchByIdProvider(matchId));
    final selfId = widgetRef.watch(currentSessionProvider)?.user.id;
    final loadedMatch = async.value;
    final isPlayer = loadedMatch != null &&
        MatchRole.resolve(match: loadedMatch, selfId: selfId) !=
            MatchRole.observer;

    return PopScope(
      // The bracket reads `competitionMatchesProvider` as a Future ;
      // refresh it on every exit so a status change here shows up
      // without a manual pull-to-refresh.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) widgetRef.invalidate(competitionMatchesProvider);
      },
      child: Scaffold(
        appBar: ArenaAppBar(
          title: switch (async.value?.matchNumber) {
            null => l10n.matchRoomTitleDefault,
            final n => l10n.matchRoomTitleNumbered(n),
          },
          onBack: () {
            widgetRef.invalidate(competitionMatchesProvider);
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(UserRoutes.home);
            }
          },
          actions: [
            if (isPlayer)
              IconButton(
                icon: const Icon(
                  Icons.chat_bubble_outline,
                  color: ArenaColors.gameEfoot,
                ),
                tooltip: l10n.matchRoomChatTooltip,
                onPressed: () =>
                    context.push(UserRoutes.matchChatPath(matchId)),
              ),
          ],
        ),
        body: ArenaScreenBackground(
          child: async.when(
            // Garde la dernière donnée pendant un reload (re-souscription du
            // stream realtime) au lieu de flasher un spinner plein écran.
            skipLoadingOnReload: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(
              description: e.toString(),
              onRetry: () => widgetRef.invalidate(matchByIdProvider(matchId)),
            ),
            data: (m) {
              if (m == null) {
                return EmptyState(
                  icon: Icons.search_off_outlined,
                  title: l10n.matchRoomNotFoundTitle,
                  description: l10n.matchRoomNotFoundDescription,
                );
              }
              // Verrou d'accès : la salle n'ouvre qu'à T-5 min avant le coup
              // d'envoi planifié. L'app user n'héberge aucun admin
              // (enforceRoleForFlavor) → ce verrou s'applique à tous ses
              // utilisateurs (joueurs + observateurs) ; les admins gèrent les
              // matchs via l'app admin, non verrouillée.
              final lock = matchAccessLock(m);
              if (lock != null) {
                return MatchLockedView(
                  matchId: matchId,
                  scheduledAt: m.scheduledAt,
                  opensAt: lock.opensAt,
                );
              }
              final role = MatchRole.resolve(match: m, selfId: selfId);
              return _MatchRoomBody(match: m, role: role, selfId: selfId);
            },
          ),
        ),
      ),
    );
  }
}

class _MatchRoomBody extends ConsumerWidget {
  const _MatchRoomBody({
    required this.match,
    required this.role,
    required this.selfId,
  });

  final ArenaMatch match;
  final MatchRole role;
  final String? selfId;

  /// ÉTAPE 0 — vrai tant que les deux joueurs (football) n'ont pas confirmé que
  /// leur jeu est ouvert. Dames exclues (partie in-app), observateur exclu.
  bool _needsSyncGate(GameType? game) =>
      game != null &&
      !game.isInApp &&
      role != MatchRole.observer &&
      (match.status == MatchStatus.pending ||
          match.status == MatchStatus.scheduled) &&
      !(match.player1Ready && match.player2Ready);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final players = ref.watch(matchPlayersProvider(match.id));
    final gameTypeAsync = ref.watch(matchGameTypeProvider(match.id));
    final needsSync = _needsSyncGate(gameTypeAsync.valueOrNull);
    final step = needsSync ? MatchStep.sync : MatchStep.fromMatch(match);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: ArenaSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Filet de secours Realtime : re-fetch le match au retour au premier
          // plan (sortie/retour d'eFootball) → l'étape ne reste plus figée si un
          // événement Realtime n'a pas été délivré. Widget invisible.
          MatchRoomAutoRefresh(matchId: match.id),
          // Bandeau duel plein cadre ; pastille du jeu de la compétition
          // (eFootball / Mobile FC / Dream League / Dames) en haut à droite.
          PlayersHeader(
            match: match,
            role: role,
            p1: players.value?.p1,
            p2: players.value?.p2,
            badge: gameTypeAsync.valueOrNull == null
                ? null
                : _GameBadge(game: gameTypeAsync.value!),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
            child: StepIndicator(step: step),
          ),
          const SizedBox(height: ArenaSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
            child: StepLabel(step: step),
          ),
          // Le type de jeu décide tout le bas de la room (plateau de dames
          // in-app vs flux déclaratif code + preuve). On ATTEND sa résolution :
          // un défaut « non-dames » afficherait le formulaire de preuve sur une
          // room de dames pendant le chargement (flash de demande de preuve).
          gameTypeAsync.when(
            // Idem : pas de spinner si le provider se recalcule alors qu'on a
            // déjà le type de jeu (évite le clignotement du bas de la room).
            skipLoadingOnReload: true,
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: ArenaSpacing.xxl),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.xxl),
              child: ErrorState(
                description: e.toString(),
                onRetry: () =>
                    ref.invalidate(matchGameTypeProvider(match.id)),
              ),
            ),
            data: (gameType) {
              final isInApp = gameType.isInApp;
              final isPlayer = role != MatchRole.observer;
              final body = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Intro de rôle (DOMICILE/EXTÉRIEUR) : montée AVANT l'étape 0
                  // — elle s'affiche dès l'entrée en salle, avant la synchro, et
                  // le déroulé ne continue qu'après « J'ai compris ». Clé stable
                  // → l'intro n'est PAS re-déclenchée quand on passe de l'étape 0
                  // au reste (one-shot par rôle, garde serveur). Foot + joueur.
                  if (!isInApp && isPlayer)
                    MatchRoleIntroGate(
                      key: const ValueKey('role-intro-gate'),
                      match: match,
                      role: role,
                      game: gameType,
                    ),
                  // ÉTAPE 0 — Synchronisation : tant que les deux joueurs n'ont
                  // pas confirmé que leur jeu est ouvert, on n'affiche QUE la vue
                  // de synchro (ni enregistrement, ni StepBody).
                  if (_needsSyncGate(gameType))
                    MatchSyncView(match: match, role: role)
                  else ...[
                    // Trace `room_joined` dès l'entrée en salle — signal de
                    // présence pour l'arbitrage du no-show : l'EXTÉRIEUR au
                    // foot, les DEUX joueurs aux dames et aux échecs (forfait
                    // automatique si la partie ne démarre jamais).
                    if (isPlayer && (isInApp || !role.isHomeOf(match)))
                      MatchRoomJoinMarker(matchId: match.id),
                    // Anti-cheat recording banner (Android-only, no-op ailleurs).
                    // Inutile pour les dames : la partie est jouée in-app, le
                    // serveur tient l'historique des coups (pas d'écran à filmer).
                    if (!isInApp)
                      MatchRecordingLifecycle(match: match, selfId: selfId),
                    if (isPlayer) StartStreamingBanner(matchId: match.id),
                    const SizedBox(height: ArenaSpacing.lg),
                    StepBody(
                      match: match,
                      role: role,
                      selfId: selfId,
                      inAppGame: isInApp ? gameType : null,
                    ),
                  ],
                ],
              );
              return Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: ArenaSpacing.lg),
                child: body,
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Badge indiquant le jeu de la compétition (emoji + nom, teinté à la couleur
/// du jeu). Affiché en tête de la salle pour que le joueur sache immédiatement
/// sur quel jeu se joue le match.
class _GameBadge extends StatelessWidget {
  const _GameBadge({required this.game});

  final GameType game;

  @override
  Widget build(BuildContext context) {
    return MatchPill(
      label: game.label,
      color: _gameColor(game),
      filled: false,
      leading: Text(_gameEmoji(game), style: const TextStyle(fontSize: 12)),
    );
  }
}

String _gameEmoji(GameType g) => switch (g) {
      GameType.efootball => '⚽',
      GameType.draughts => '🔴',
      GameType.eaSportsFc => '🎮',
      GameType.dreamLeague => '🥅',
      GameType.chess => '♟️',
    };

Color _gameColor(GameType g) => switch (g) {
      GameType.efootball => ArenaColors.gameEfoot,
      GameType.draughts => ArenaColors.gameDraughts,
      GameType.eaSportsFc => ArenaColors.gameFc,
      GameType.dreamLeague => ArenaColors.gameDream,
      GameType.chess => ArenaColors.gameChess,
    };
