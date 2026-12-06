// =============================================================================
// ARENA — Edge Function : draughts-game (AUTORITÉ serveur du jeu de dames).
// =============================================================================
// Validation serveur dure de chaque coup (décision d'audit). Le client peut
// jouer en optimistic, mais SEUL le serveur fait foi : il rejoue les règles
// internationales (moteur _shared/draughts), tient l'horloge, détecte la fin
// de partie et écrit le résultat sur `matches` (service_role → contourne le
// guard de colonnes ; déclenche `cascade_match_winner` → le bracket avance).
//
// Auth : JWT joueur requis (Authorization: Bearer <user_jwt>).
//
// Actions (POST JSON { action, matchId, move? }) :
//   * start   : crée/retourne la partie active (couleurs : home_player = blancs)
//   * move    : { from, to, captured? } — valide & applique un coup
//   * timeout : réclame la chute de drapeau de l'adversaire au trait
//   * resign  : l'appelant abandonne (à tout moment) → l'adversaire gagne
//               le match (même en mort subite)
//
// Fin de partie :
//   * décisive → matches.completed + winner_id (score 1-0)
//   * nulle en élimination directe (pas de group_id) → MORT SUBITE : nouvelle
//     partie (couleurs inversées, horloges neuves), le match reste ouvert
//   * nulle en poule (group_id) → matches.completed, winner_id null (1-1... ici 0-0)
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import {
  applyMove,
  encodeFen,
  initialBoard,
  type Move,
  Outcome,
  outcome,
  Side,
  stateFromFen,
  stateLegalMoves,
  toFen,
} from "../_shared/draughts/mod.ts";
import {
  assignColors,
  chargeClock,
  colorOf,
  DEFAULT_CLOCK_MS,
  hashFen,
  matchRefusal,
  needsSuddenDeath,
  resignWinner,
  selectMove,
  winnerSideOf,
} from "./logic.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL");
const SUPABASE_ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY");
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

const corsHeaders = {
  "Access-Control-Allow-Origin": ALLOWED_ORIGIN,
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

const INITIAL_FEN = encodeFen(initialBoard(), Side.White);

// deno-lint-ignore no-explicit-any
type ServiceClient = any;

function sideToTurn(s: Side): string {
  return s === Side.White ? "white" : "black";
}

/// Clôt partie et match en une transaction. `false` : déjà réglé entre-temps.
async function finishGame(
  service: ServiceClient,
  gameId: string,
  winnerSide: Side | null,
  byUid: string,
): Promise<boolean> {
  const { data, error } = await service.rpc("draughts_finish", {
    p_game_id: gameId,
    p_winner: winnerSide === null ? "draw" : sideToTurn(winnerSide),
    p_by: byUid,
  });
  if (error) throw new Error(`draughts_finish: ${error.message}`);
  return data === true;
}

serveWithCors(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY || !SERVICE_ROLE_KEY) {
    return jsonResponse({ error: "server_misconfigured" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }
  const userClient = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
    global: { headers: { Authorization: authHeader } },
  });
  const { data: userResult, error: userErr } = await userClient.auth.getUser();
  if (userErr || !userResult.user) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }
  const uid = userResult.user.id;

  let body: {
    action?: unknown;
    matchId?: unknown;
    move?: { from?: unknown; to?: unknown; captured?: unknown };
  };
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "bad_json" }, 400);
  }
  const action = typeof body.action === "string" ? body.action : "";
  const matchId = typeof body.matchId === "string" ? body.matchId : "";
  if (!matchId) return jsonResponse({ error: "matchId_required" }, 400);

  const service = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Charge le match et vérifie que l'appelant en est un joueur.
  const { data: match, error: matchErr } = await service
    .from("matches")
    .select(
      "id, player1_id, player2_id, home_player_id, group_id, status, scheduled_at, competitions!inner(game)",
    )
    .eq("id", matchId)
    .maybeSingle();
  if (matchErr) {
    return jsonResponse({ error: "match_lookup_failed" }, 500);
  }
  if (!match) return jsonResponse({ error: "match_not_found" }, 404);
  if (uid !== match.player1_id && uid !== match.player2_id) {
    return jsonResponse({ error: "not_a_player" }, 403);
  }
  // `competitions` est un embed to-one : objet (ou tableau selon le typage).
  const comp = Array.isArray(match.competitions)
    ? match.competitions[0]
    : match.competitions;
  const refusal = matchRefusal(comp?.game ?? null, match.status);
  if (refusal !== null) return jsonResponse({ error: refusal }, 409);

  // ─────────────────────────────── start ────────────────────────────────
  if (action === "start") {
    const { data: existing } = await service
      .from("draughts_games")
      .select("*")
      .eq("match_id", matchId)
      .eq("status", "active")
      .order("game_number", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (existing) {
      return jsonResponse({ game: existing, created: false });
    }
    // Fenêtre planifiée ouverte (jeu et statut sont vérifiés plus haut, pour
    // toutes les actions).
    if (
      match.scheduled_at &&
      new Date(match.scheduled_at).getTime() > Date.now()
    ) {
      return jsonResponse({ error: "match_not_started_yet" }, 409);
    }
    const colors = assignColors(
      match.home_player_id ?? null,
      match.player1_id,
      match.player2_id,
    );
    // Un match rejoué a déjà eu des parties : on prend le numéro suivant.
    const { data: last } = await service
      .from("draughts_games")
      .select("game_number")
      .eq("match_id", matchId)
      .order("game_number", { ascending: false })
      .limit(1)
      .maybeSingle();
    const { data: created, error: createErr } = await service
      .from("draughts_games")
      .insert({
        match_id: matchId,
        game_number: Math.max(0, last?.game_number ?? 0) + 1,
        white_id: colors.whiteId,
        black_id: colors.blackId,
        current_turn: "white",
        board_fen: INITIAL_FEN,
        ply: 0,
        sterile_plies: 0,
        endgame_plies: 0,
        position_counts: { [INITIAL_FEN]: 1 },
        status: "active",
        white_clock_ms: DEFAULT_CLOCK_MS,
        black_clock_ms: DEFAULT_CLOCK_MS,
        last_move_at: new Date().toISOString(),
      })
      .select("*")
      .single();
    if (createErr || !created) {
      // Les deux joueurs ont démarré en même temps : la partie existe déjà.
      const { data: raced } = await service
        .from("draughts_games")
        .select("*")
        .eq("match_id", matchId)
        .eq("status", "active")
        .maybeSingle();
      if (raced) return jsonResponse({ game: raced, created: false });
      return jsonResponse({ error: "start_failed" }, 500);
    }
    return jsonResponse({ game: created, created: true });
  }

  // Charge la partie active pour move / timeout / resign.
  const { data: game } = await service
    .from("draughts_games")
    .select("*")
    .eq("match_id", matchId)
    .eq("status", "active")
    .order("game_number", { ascending: false })
    .limit(1)
    .maybeSingle();
  if (!game) return jsonResponse({ error: "no_active_game" }, 404);

  const callerSide = colorOf(uid, game.white_id, game.black_id);
  if (callerSide === null) return jsonResponse({ error: "not_a_player" }, 403);

  const turnSide = game.current_turn === "white" ? Side.White : Side.Black;
  const elapsedMs = Date.now() - new Date(game.last_move_at).getTime();

  // ────────────────────────────── resign ────────────────────────────────
  if (action === "resign") {
    // Abandon : permis à tout moment, au trait ou non.
    const winnerSide = resignWinner(callerSide);
    if (!await finishGame(service, game.id, winnerSide, uid)) {
      return jsonResponse({ error: "move_conflict" }, 409);
    }
    return jsonResponse({ status: "finished", reason: "resign", winnerSide });
  }

  // ────────────────────────────── timeout ───────────────────────────────
  if (action === "timeout") {
    // Défense en profondeur : ne jamais octroyer une victoire au temps avant
    // l'ouverture de la fenêtre planifiée du match (le gate `start` empêche
    // déjà la création prématurée de la partie).
    if (
      match.scheduled_at &&
      new Date(match.scheduled_at).getTime() > Date.now()
    ) {
      return jsonResponse({ error: "match_not_started_yet" }, 409);
    }
    const clockOfTurn = turnSide === Side.White
      ? game.white_clock_ms
      : game.black_clock_ms;
    const charged = chargeClock(clockOfTurn, elapsedMs);
    if (!charged.flagged) {
      return jsonResponse({ error: "not_flagged", flagged: false }, 409);
    }
    // Le joueur au trait a épuisé son temps → l'adversaire gagne.
    const winnerSide = turnSide === Side.White ? Side.Black : Side.White;
    if (!await finishGame(service, game.id, winnerSide, uid)) {
      return jsonResponse({ error: "move_conflict" }, 409);
    }
    return jsonResponse({ status: "finished", reason: "timeout", winnerSide });
  }

  // ─────────────────────────────── move ─────────────────────────────────
  if (action !== "move") {
    return jsonResponse({ error: "unknown_action" }, 400);
  }
  if (callerSide !== turnSide) {
    return jsonResponse({ error: "not_your_turn" }, 409);
  }

  const from = typeof body.move?.from === "number" ? body.move.from : -1;
  const to = typeof body.move?.to === "number" ? body.move.to : -1;
  const capturedHint = Array.isArray(body.move?.captured)
    ? (body.move.captured as number[])
    : null;
  if (from < 0 || to < 0) {
    return jsonResponse({ error: "move_from_to_required" }, 400);
  }

  // Horloge : le temps écoulé est imputé au joueur au trait (= l'appelant).
  const callerClock = callerSide === Side.White
    ? game.white_clock_ms
    : game.black_clock_ms;
  const charged = chargeClock(callerClock, elapsedMs);
  if (charged.flagged) {
    const winnerSide = callerSide === Side.White ? Side.Black : Side.White;
    if (!await finishGame(service, game.id, winnerSide, uid)) {
      return jsonResponse({ error: "move_conflict" }, 409);
    }
    return jsonResponse({ status: "finished", reason: "timeout", winnerSide });
  }

  // Validation dure : on rejoue les règles côté serveur.
  const state = stateFromFen(
    game.board_fen,
    game.sterile_plies,
    game.endgame_plies ?? 0,
    (game.position_counts as Record<string, number> | null) ?? undefined,
  );
  const legal = stateLegalMoves(state);
  const chosen: Move | null = selectMove(legal, from, to, capturedHint);
  if (chosen === null) {
    return jsonResponse({ error: "illegal_move" }, 422);
  }

  const next = applyMove(state, chosen);
  const newFen = toFen(next);
  const newPly = game.ply + 1;

  const whiteMs = callerSide === Side.White
    ? charged.remaining
    : game.white_clock_ms;
  const blackMs = callerSide === Side.Black
    ? charged.remaining
    : game.black_clock_ms;
  const result = outcome(next);
  const winnerSide = winnerSideOf(result);
  const issue = result === Outcome.Ongoing
    ? "ongoing"
    : winnerSide !== null
    ? sideToTurn(winnerSide)
    : needsSuddenDeath(match.group_id ?? null)
    ? "sudden_death"
    : "draw";

  // Coup, horloge et issue en UNE transaction : un échec ne laisse rien derrière.
  const { data: committed, error: commitErr } = await service.rpc(
    "draughts_commit",
    {
      p: {
        game_id: game.id,
        ply: newPly,
        player_id: uid,
        move: {
          from: chosen.from,
          to: chosen.to,
          captured: chosen.captured,
          path: chosen.path,
        },
        fen: newFen,
        parent_hash: hashFen(game.board_fen),
        turn: sideToTurn(next.turn),
        sterile: next.sterilePlies,
        endgame: next.endgamePlies,
        positions: next.positionCounts,
        white_ms: whiteMs,
        black_ms: blackMs,
        result: issue,
        initial_fen: INITIAL_FEN,
        clock_ms: DEFAULT_CLOCK_MS,
      },
    },
  );
  if (commitErr) return jsonResponse({ error: "move_failed" }, 500);
  if (committed?.ok !== true) {
    // Coup concurrent, rejoué, ou partie close entre-temps.
    return jsonResponse({ error: "move_conflict" }, 409);
  }

  if (issue === "ongoing") {
    return jsonResponse({
      status: "ongoing",
      board_fen: newFen,
      turn: sideToTurn(next.turn),
      ply: newPly,
    });
  }
  if (issue === "sudden_death") {
    return jsonResponse({
      status: "sudden_death",
      game: committed.game,
      gameNumber: game.game_number + 1,
    });
  }
  return jsonResponse({
    status: "finished",
    reason: issue === "draw" ? "draw" : "decisive",
    winnerSide,
  });
});
