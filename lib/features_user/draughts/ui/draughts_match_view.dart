// =============================================================================
// ARENA — Jeu de dames : vue de match (Realtime + Edge Function d'autorité).
// =============================================================================
// Branchée dans la match room pour les compétitions `draughts` (Phase 6).
// L'état vient du stream `draughtsActiveGameProvider` (autorité serveur) ; les
// coups partent vers l'Edge Function `draughts-game` (validation dure). Le
// plateau anime localement (optimistic léger), le stream réconcilie.
//
// Horloges affichées en live (décompte local du côté au trait à partir de
// last_move_at) — l'autorité reste serveur ; à 0, on réclame le timeout (EF).
// =============================================================================

import 'dart:async';

import 'package:arena/core/services/server_clock.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/draughts_game_row.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/draughts_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/draughts/engine/draughts_engine.dart';
import 'package:arena/features_user/draughts/ui/draughts_board_view.dart';
import 'package:arena/features_user/draughts/ui/draughts_clock.dart';
import 'package:arena/features_user/match_room/inapp_game_start.dart';
import 'package:arena/features_user/match_room/match_player_presence.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Salle d'attente draughts : démarrage DIRECT (pas de code de room). Le
/// premier joueur qui lance bascule le match en `in_progress`.
class DraughtsLobbyView extends ConsumerStatefulWidget {
  const DraughtsLobbyView({
    required this.match,
    required this.selfId,
    super.key,
  });

  final ArenaMatch match;
  final String? selfId;

  @override
  ConsumerState<DraughtsLobbyView> createState() => _DraughtsLobbyViewState();
}

class _DraughtsLobbyViewState extends ConsumerState<DraughtsLobbyView> {
  bool _starting = false;

  Future<void> _start() async {
    setState(() => _starting = true);
    try {
      await ref.read(matchRepositoryProvider).markInProgress(widget.match.id);
    } catch (_) {
      if (mounted) {
        setState(() => _starting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossible de démarrer la partie')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selfId = widget.selfId;
    // Présence Realtime : la partie ne peut démarrer (plateau + horloges) que
    // lorsque les DEUX joueurs sont dans la salle — sinon un absent serait
    // flaggé au temps sans avoir jamais rejoint.
    final Set<String> present;
    if (selfId == null) {
      present = const <String>{};
    } else {
      final key = (matchId: widget.match.id, selfId: selfId);
      present =
          ref.watch(matchPresentUserIdsProvider(key)).value ?? const <String>{};
    }
    final bothHere = selfId != null && bothPlayersPresent(present, widget.match);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ArenaSurface(
            accent: ArenaColors.gameDraughts,
            image: ArenaVisuals.draughts,
            padding: const EdgeInsets.all(ArenaSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ArenaChromeText(
                  'Partie de dames',
                  style: ArenaText.display.copyWith(fontSize: 46),
                  fit: true,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  'Plateau 10×10 · 20 pions · cadence rapide.\n'
                  'La partie démarre quand les deux joueurs ont rejoint la '
                  'salle.',
                  style: ArenaText.body.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: ArenaSpacing.lg),
          if (!bothHere) ...[
            const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            const SizedBox(height: ArenaSpacing.sm),
            Text(
              "En attente de l'adversaire…",
              textAlign: TextAlign.center,
              style: ArenaText.bodyMuted,
            ),
          ],
          const SizedBox(height: ArenaSpacing.md),
          ArenaButton(
            label: _starting ? 'Démarrage…' : 'Démarrer la partie',
            icon: Icons.play_arrow_rounded,
            variant: ArenaButtonVariant.danger,
            size: ArenaButtonSize.large,
            fullWidth: true,
            onPressed: (_starting || !bothHere) ? null : _start,
          ),
        ],
      ),
    );
  }
}

/// Partie en cours : plateau jouable câblé au serveur.
class DraughtsMatchView extends ConsumerStatefulWidget {
  const DraughtsMatchView({
    required this.match,
    required this.selfId,
    this.spectator = false,
    super.key,
  });

  final ArenaMatch match;
  final String? selfId;

  /// Observateur (non-joueur) : plateau en lecture seule, aucune action
  /// (pas de démarrage, pas de coup, pas de réclamation de temps).
  final bool spectator;

  @override
  ConsumerState<DraughtsMatchView> createState() => _DraughtsMatchViewState();
}

class _DraughtsMatchViewState extends ConsumerState<DraughtsMatchView> {
  Timer? _ticker;
  final _start = InAppStartController();
  String? _timeoutClaimedForGame;
  bool _resigning = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _ensureStarted(DraughtsGameRow? game, {required bool bothHere}) {
    // On ne crée la partie (et donc on ne lance les horloges) QUE lorsque les
    // deux joueurs sont présents dans la salle. Après un refus, nouvel essai
    // espacé (l'écran se reconstruit toutes les 500 ms) et motif affiché.
    if (widget.spectator || game != null || !bothHere || !_start.canAttempt) {
      return;
    }
    Future<void>.microtask(() async {
      await _start.attempt(
        () => ref.read(draughtsRepositoryProvider).start(widget.match.id),
        codeOf: (e) => e is DraughtsActionException ? e.code : null,
        scheduledAt: widget.match.scheduledAt,
      );
      if (mounted) setState(() {});
    });
  }


  Future<void> _onMove(DraughtsMove m) async {
    try {
      await ref.read(draughtsRepositoryProvider).move(widget.match.id, m);
    } on DraughtsActionException catch (e) {
      _snack(_messageFor(e.code));
    } catch (_) {
      _snack('Coup refusé');
    }
  }

  void _maybeClaimTimeout(DraughtsGameRow g) {
    if (widget.spectator || !g.isActive || _timeoutClaimedForGame == g.id) {
      return;
    }
    final ms = _displayMs(g, g.turn);
    if (ms != null && ms <= 0) {
      _timeoutClaimedForGame = g.id;
      Future<void>.microtask(() async {
        try {
          await ref.read(draughtsRepositoryProvider).claimTimeout(widget.match.id);
        } catch (_) {
          _timeoutClaimedForGame = null;
        }
      });
    }
  }

  Future<void> _resign() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Abandonner la partie ?', style: ArenaText.section),
        content: Text(
          'Ton adversaire remportera le match. Cette décision est définitive.',
          style: ArenaText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            key: const ValueKey('draughts-resign-confirm'),
            style: TextButton.styleFrom(foregroundColor: ArenaColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _resigning = true);
    try {
      await ref.read(draughtsRepositoryProvider).resign(widget.match.id);
    } on DraughtsActionException catch (e) {
      _snack(
        e.code == 'move_conflict'
            ? 'La partie est déjà terminée'
            : "Impossible d'abandonner",
      );
    } catch (_) {
      _snack("Impossible d'abandonner");
    } finally {
      if (mounted) setState(() => _resigning = false);
    }
  }

  int? _displayMs(DraughtsGameRow g, Side side) {
    final base = side == Side.white ? g.whiteClockMs : g.blackClockMs;
    if (base == null) return null;
    if (g.isActive && g.turn == side) {
      final now = serverNow(ref.read(serverClockOffsetProvider).valueOrNull);
      final elapsed = now.difference(g.lastMoveAt).inMilliseconds;
      return (base - elapsed).clamp(0, base);
    }
    return base;
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _messageFor(String code) => switch (code) {
        'illegal_move' => 'Coup illégal',
        'not_your_turn' => "Ce n'est pas votre tour",
        'move_conflict' => 'Coup déjà joué',
        'no_active_game' => 'Aucune partie en cours',
        _ => 'Coup refusé',
      };

  String _name(Profile? p) => p?.username ?? 'Joueur';

  Widget _waiting(String message) => Padding(
        padding: const EdgeInsets.symmetric(vertical: ArenaSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: ArenaSpacing.md),
            Text(message, style: ArenaText.bodyMuted),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final gameAsync = ref.watch(draughtsActiveGameProvider(widget.match.id));
    // Mesure (une fois) du décalage d'horloge appareil/serveur.
    ref.watch(serverClockOffsetProvider);
    final players = ref.watch(matchPlayersProvider(widget.match.id));

    // Présence : la partie ne démarre (plateau + horloges) que lorsque les
    // deux joueurs ont rejoint la salle.
    final Set<String> present;
    if (widget.spectator || widget.selfId == null) {
      present = const <String>{};
    } else {
      final key = (matchId: widget.match.id, selfId: widget.selfId!);
      present =
          ref.watch(matchPresentUserIdsProvider(key)).value ?? const <String>{};
    }
    final bothHere = !widget.spectator &&
        widget.selfId != null &&
        bothPlayersPresent(present, widget.match);

    return gameAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: ArenaSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const Padding(
        padding: EdgeInsets.symmetric(vertical: ArenaSpacing.xxl),
        child: Center(child: Text('Partie indisponible')),
      ),
      data: (game) {
        _ensureStarted(game, bothHere: bothHere);
        if (game == null) {
          // Aucune partie encore créée : si on attend l'adversaire, message
          // dédié ; sinon spinner (démarrage en cours côté serveur).
          if (!widget.spectator && !bothHere) {
            return _waiting("En attente de l'adversaire…");
          }
          return _waiting(_start.lastError ?? 'Démarrage de la partie…');
        }
        _maybeClaimTimeout(game);

        final state = game.toState();
        final myColor = game.colorOf(widget.selfId);
        // On gèle l'interactivité dès que l'horloge du joueur atteint 0 : le
        // plateau s'arrête immédiatement (le timeout est réclamé en parallèle,
        // l'écran de score s'affiche dès la finalisation serveur).
        final myClockMs = myColor == null ? null : _displayMs(game, myColor);
        final interactive = game.isActive &&
            myColor != null &&
            myColor == game.turn &&
            (myClockMs == null || myClockMs > 0);

        final p1 = players.value?.p1;
        final p2 = players.value?.p2;
        final whiteName =
            game.whiteId == widget.match.player1Id ? _name(p1) : _name(p2);
        final blackName =
            game.blackId == widget.match.player1Id ? _name(p1) : _name(p2);

        return Column(
          children: [
            DraughtsPlayerBar(
              name: blackName,
              isWhite: false,
              active: game.isActive && game.turn == Side.black,
              clockMs: _displayMs(game, Side.black),
              low: (_displayMs(game, Side.black) ?? 99999) <= 30000,
            ),
            const SizedBox(height: ArenaSpacing.lg),
            AspectRatio(
              aspectRatio: 1,
              child: DraughtsBoardView(
                state: state,
                interactive: interactive,
                flip: myColor == Side.black,
                onMove: _onMove,
              ),
            ),
            const SizedBox(height: ArenaSpacing.lg),
            DraughtsPlayerBar(
              name: whiteName,
              isWhite: true,
              active: game.isActive && game.turn == Side.white,
              clockMs: _displayMs(game, Side.white),
              low: (_displayMs(game, Side.white) ?? 99999) <= 30000,
            ),
            if (!interactive && game.isActive)
              Padding(
                padding: const EdgeInsets.only(top: ArenaSpacing.sm),
                child: Text(
                  widget.spectator
                      ? 'Vous regardez la partie'
                      : myColor == null
                          ? 'Partie en cours'
                          : "En attente de l'adversaire…",
                  textAlign: TextAlign.center,
                  style: ArenaText.section,
                ),
              ),
            if (!widget.spectator && myColor != null && game.isActive) ...[
              const SizedBox(height: ArenaSpacing.lg),
              ArenaButton(
                key: const ValueKey('draughts-resign'),
                label: _resigning ? 'Abandon…' : 'Abandonner',
                icon: Icons.flag_outlined,
                variant: ArenaButtonVariant.ghost,
                fullWidth: true,
                onPressed: _resigning ? null : _resign,
              ),
            ],
          ],
        );
      },
    );
  }
}
