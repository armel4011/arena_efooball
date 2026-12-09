// =============================================================================
// ARENA — Échecs : salle d'attente et partie en cours (match room).
// =============================================================================
// Même déroulé que les dames : la partie démarre quand les deux joueurs sont
// dans la salle ; l'état vient du stream `chessActiveGameProvider` (autorité
// serveur) et les coups partent vers l'Edge Function `chess-game`.
// Horloges affichées en live ; à 0, on réclame le temps (le serveur tranche).
// =============================================================================

import 'dart:async';

import 'package:arena/core/services/server_clock.dart';
import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/arena_ultra.dart';
import 'package:arena/core/theme/chess_board_theme.dart';
import 'package:arena/data/models/arena_match.dart';
import 'package:arena/data/models/chess_game_row.dart';
import 'package:arena/data/models/profile.dart';
import 'package:arena/data/repositories/chess_repository.dart';
import 'package:arena/data/repositories/match_repository.dart';
import 'package:arena/features_shared/widgets/arena_button.dart';
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:arena/features_user/chess/ui/chess_board_view.dart';
import 'package:arena/features_user/draughts/ui/draughts_clock.dart'
    show formatClock;
import 'package:arena/features_user/match_room/inapp_game_start.dart';
import 'package:arena/features_user/match_room/match_player_presence.dart';
import 'package:arena/features_user/match_room/match_room_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Message lisible pour un code d'erreur de l'Edge Function.
String chessErrorMessage(String code) => switch (code) {
      'illegal_move' => 'Coup illégal',
      'not_your_turn' => "Ce n'est pas votre tour",
      'move_conflict' => 'Coup déjà joué',
      'no_active_game' => 'Aucune partie en cours',
      'match_not_started_yet' => "Le match n'a pas encore commencé",
      _ => 'Coup refusé',
    };

/// Libellé de la fin d'une partie (bandeau sous l'échiquier).
String? chessEndLabel(String? reason) => switch (reason) {
      'checkmate' => 'Échec et mat',
      'resign' => 'Abandon',
      'timeout' => 'Temps écoulé',
      'stalemate' => 'Pat : partie nulle',
      'insufficient' => 'Matériel insuffisant : partie nulle',
      'threefold' => 'Triple répétition : partie nulle',
      'fifty_moves' => 'Règle des 50 coups : partie nulle',
      'timeout_insufficient' => 'Temps écoulé face à un roi seul : nulle',
      _ => null,
    };

/// Salle d'attente : démarrage direct, dès que les deux joueurs sont là.
class ChessLobbyView extends ConsumerStatefulWidget {
  const ChessLobbyView({required this.match, required this.selfId, super.key});

  final ArenaMatch match;
  final String? selfId;

  @override
  ConsumerState<ChessLobbyView> createState() => _ChessLobbyViewState();
}

class _ChessLobbyViewState extends ConsumerState<ChessLobbyView> {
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
            accent: ArenaColors.gameChess,
            image: ArenaVisuals.chess,
            padding: const EdgeInsets.all(ArenaSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ArenaChromeText(
                  "Partie d'échecs",
                  style: ArenaText.display.copyWith(fontSize: 46),
                  fit: true,
                ),
                const SizedBox(height: ArenaSpacing.sm),
                Text(
                  'Cadence rapide : 10 minutes par joueur.\n'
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

/// Partie en cours : échiquier jouable câblé au serveur.
class ChessMatchView extends ConsumerStatefulWidget {
  const ChessMatchView({
    required this.match,
    required this.selfId,
    this.spectator = false,
    super.key,
  });

  final ArenaMatch match;
  final String? selfId;

  /// Observateur : échiquier en lecture seule, aucune action.
  final bool spectator;

  @override
  ConsumerState<ChessMatchView> createState() => _ChessMatchViewState();
}

class _ChessMatchViewState extends ConsumerState<ChessMatchView> {
  Timer? _ticker;
  final _start = InAppStartController();
  bool _sending = false;
  String? _timeoutClaimedForGame;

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

  void _ensureStarted(ChessGameRow? game, {required bool bothHere}) {
    // On ne crée la partie (et donc on ne lance les horloges) QUE lorsque les
    // deux joueurs sont présents dans la salle. Après un refus, nouvel essai
    // espacé (l'écran se reconstruit toutes les 500 ms) et motif affiché.
    if (widget.spectator || game != null || !bothHere || !_start.canAttempt) {
      return;
    }
    Future<void>.microtask(() async {
      await _start.attempt(
        () => ref.read(chessRepositoryProvider).start(widget.match.id),
        codeOf: (e) => e is ChessActionException ? e.code : null,
        scheduledAt: widget.match.scheduledAt,
      );
      if (mounted) setState(() {});
    });
  }


  Future<void> _onMove(ChessMoveIntent m) async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(chessRepositoryProvider).move(widget.match.id, m);
    } on ChessActionException catch (e) {
      _snack(chessErrorMessage(e.code));
    } catch (_) {
      _snack('Coup refusé');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmResign() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Abandonner la partie ?', style: ArenaText.section),
        content: Text(
          'Ton adversaire remportera la partie.',
          style: ArenaText.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            key: const ValueKey('chess-resign-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(chessRepositoryProvider).resign(widget.match.id);
    } on ChessActionException catch (e) {
      _snack(chessErrorMessage(e.code));
    } catch (_) {
      _snack("Impossible d'abandonner");
    }
  }

  void _maybeClaimTimeout(ChessGameRow g) {
    if (widget.spectator || !g.isActive || _timeoutClaimedForGame == g.id) {
      return;
    }
    final ms = _displayMs(g, g.turn);
    if (ms != null && ms <= 0) {
      _timeoutClaimedForGame = g.id;
      Future<void>.microtask(() async {
        try {
          await ref.read(chessRepositoryProvider).claimTimeout(widget.match.id);
        } catch (_) {
          _timeoutClaimedForGame = null;
        }
      });
    }
  }

  int? _displayMs(ChessGameRow g, ChessSide side) {
    final base = side == ChessSide.white ? g.whiteClockMs : g.blackClockMs;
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
    final gameAsync = ref.watch(chessActiveGameProvider(widget.match.id));
    // Mesure (une fois) du décalage d'horloge appareil/serveur.
    ref.watch(serverClockOffsetProvider);
    final players = ref.watch(matchPlayersProvider(widget.match.id));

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
          if (!widget.spectator && !bothHere) {
            return _waiting("En attente de l'adversaire…");
          }
          return _waiting(_start.lastError ?? 'Démarrage de la partie…');
        }
        _maybeClaimTimeout(game);

        final position = game.toPosition();
        final myColor = game.colorOf(widget.selfId);
        final myClockMs = myColor == null ? null : _displayMs(game, myColor);
        final interactive = !widget.spectator &&
            !_sending &&
            game.isActive &&
            myColor != null &&
            myColor == game.turn &&
            (myClockMs == null || myClockMs > 0);

        final p1 = players.value?.p1;
        final p2 = players.value?.p2;
        final whiteName =
            game.whiteId == widget.match.player1Id ? _name(p1) : _name(p2);
        final blackName =
            game.blackId == widget.match.player1Id ? _name(p1) : _name(p2);
        // Le camp du joueur en bas, l'adversaire en haut.
        final bottom = myColor ?? ChessSide.white;
        final top =
            bottom == ChessSide.white ? ChessSide.black : ChessSide.white;

        Widget bar(ChessSide side) {
          final ms = _displayMs(game, side);
          return ChessPlayerBar(
            name: side == ChessSide.white ? whiteName : blackName,
            isWhite: side == ChessSide.white,
            active: game.isActive && game.turn == side,
            clockMs: ms,
            low: (ms ?? 99999) <= 30000,
          );
        }

        final endLabel = game.isActive ? null : chessEndLabel(game.endReason);
        final String? status;
        if (endLabel != null) {
          status = endLabel;
        } else if (!game.isActive) {
          status = null;
        } else if (position.inCheck) {
          status = 'Échec !';
        } else if (!interactive) {
          status = widget.spectator
              ? 'Vous regardez la partie'
              : myColor == null
                  ? 'Partie en cours'
                  : "En attente de l'adversaire…";
        } else {
          status = null;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (game.gameNumber > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: ArenaSpacing.sm),
                child: Text(
                  'Partie ${game.gameNumber} · départage après nulle',
                  textAlign: TextAlign.center,
                  style: ArenaText.bodyMuted,
                ),
              ),
            bar(top),
            const SizedBox(height: ArenaSpacing.md),
            AspectRatio(
              aspectRatio: 1,
              child: ChessBoardView(
                position: position,
                interactive: interactive,
                flip: myColor == ChessSide.black,
                lastMoveFrom: game.lastMoveFrom,
                lastMoveTo: game.lastMoveTo,
                onMove: _onMove,
              ),
            ),
            const SizedBox(height: ArenaSpacing.md),
            bar(bottom),
            if (status != null)
              Padding(
                padding: const EdgeInsets.only(top: ArenaSpacing.sm),
                child: Text(
                  status,
                  key: const ValueKey('chess-status'),
                  textAlign: TextAlign.center,
                  style: ArenaText.section,
                ),
              ),
            if (!widget.spectator && myColor != null && game.isActive) ...[
              const SizedBox(height: ArenaSpacing.md),
              ArenaButton(
                key: const ValueKey('chess-resign'),
                label: 'Abandonner',
                icon: Icons.flag_outlined,
                variant: ArenaButtonVariant.ghost,
                fullWidth: true,
                onPressed: _confirmResign,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Barre d'un joueur : couleur, nom, horloge (surlignée quand il a le trait).
class ChessPlayerBar extends StatelessWidget {
  const ChessPlayerBar({
    required this.name,
    required this.isWhite,
    required this.active,
    required this.clockMs,
    this.low = false,
    super.key,
  });

  final String name;
  final bool isWhite;
  final bool active;
  final int? clockMs;
  final bool low;

  @override
  Widget build(BuildContext context) {
    return ArenaSurface(
      accent: active ? ChessBoardTheme.selection : null,
      glow: active,
      edgeWidth: active ? 1.6 : 1,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: Text(
                chessGlyph(ChessPieceKind.king),
                style: ArenaText.body.copyWith(
                  fontSize: 28,
                  height: 1,
                  color: isWhite
                      ? ChessBoardTheme.whitePiece
                      : ChessBoardTheme.blackPieceEdge,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ArenaText.section.copyWith(
                color: active ? ArenaColors.bone : ArenaColors.silver,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatClock(clockMs),
            style: ArenaText.display.copyWith(
              fontSize: 40,
              height: 1.1,
              color: low ? ArenaColors.neonRed : ArenaColors.bone,
            ),
          ),
        ],
      ),
    );
  }
}
