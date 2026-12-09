// =============================================================================
// ARENA — Edge Function : chess-game (AUTORITÉ serveur du jeu d'échecs).
// =============================================================================
// Chaque coup est rejoué côté serveur (chess.js) ; le serveur tient l'horloge,
// détecte la fin de partie et écrit le résultat via chess_commit / chess_finish
// (une transaction par coup). Même déroulé que `draughts-game`.
//
// Auth : JWT joueur requis (Authorization: Bearer <user_jwt>).
//
// Actions (POST JSON { action, matchId, move? }) :
//   * start   : crée/retourne la partie active (home_player = Blancs)
//   * move    : { from: "e2", to: "e4", promotion?: "q"|"r"|"b"|"n" }
//   * timeout : réclame la chute de drapeau de l'adversaire au trait
//   * resign  : l'appelant abandonne
//
// Nulle en élimination directe → mort subite (nouvelle partie, couleurs
// inversées) ; en poule → match terminé sans vainqueur. Décidé en base
// (chess_finish).
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { startWindowOpen } from "../_shared/match_window.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import {
  assignColors,
  chargeClock,
  colorOf,
  DEFAULT_CLOCK_MS,
  INITIAL_FEN,
  initialPositions,
  type Issue,
  matchRefusal,
  otherSide,
  parseMoveRequest,
  playMove,
  timeoutIssue,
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

// deno-lint-ignore no-explicit-any
type ServiceClient = any;

/// Clôt la partie (et le match, sauf mort subite). `null` : déjà réglé.
async function finishGame(
  service: ServiceClient,
  gameId: string,
  issue: Issue,
  reason: string,
  byUid: string,
): Promise<{ ok: boolean; game?: unknown }> {
  const { data, error } = await service.rpc("chess_finish", {
    p_game_id: gameId,
    p_winner: issue,
    p_reason: reason,
    p_by: byUid,
  });
  if (error) throw new Error(`chess_finish: ${error.message}`);
  return data ?? { ok: false };
}

function finishedResponse(
  res: { ok: boolean; game?: unknown },
  issue: Issue,
  reason: string,
): Response {
  if (!res.ok) return jsonResponse({ error: "move_conflict" }, 409);
  if (res.game) {
    return jsonResponse({ status: "sudden_death", reason, game: res.game });
  }
  return jsonResponse({ status: "finished", reason, result: issue });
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

  let body: { action?: unknown; matchId?: unknown; move?: unknown };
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

  const { data: match, error: matchErr } = await service
    .from("matches")
    .select(
      "id, player1_id, player2_id, home_player_id, status, scheduled_at, competitions!inner(game)",
    )
    .eq("id", matchId)
    .maybeSingle();
  if (matchErr) return jsonResponse({ error: "match_lookup_failed" }, 500);
  if (!match) return jsonResponse({ error: "match_not_found" }, 404);
  if (uid !== match.player1_id && uid !== match.player2_id) {
    return jsonResponse({ error: "not_a_player" }, 403);
  }
  const comp = Array.isArray(match.competitions)
    ? match.competitions[0]
    : match.competitions;
  const refusal = matchRefusal(comp?.game ?? null, match.status);
  if (refusal !== null) return jsonResponse({ error: refusal }, 409);
  // Même fenêtre que la garde SQL qui laisse passer le match `in_progress`.
  const notStartedYet = !startWindowOpen(match.scheduled_at);

  const activeGame = () =>
    service
      .from("chess_games")
      .select("*")
      .eq("match_id", matchId)
      .eq("status", "active")
      .order("game_number", { ascending: false })
      .limit(1)
      .maybeSingle();

  // ─────────────────────────────── start ────────────────────────────────
  if (action === "start") {
    const { data: existing } = await activeGame();
    if (existing) return jsonResponse({ game: existing, created: false });
    if (notStartedYet) {
      return jsonResponse({ error: "match_not_started_yet" }, 409);
    }
    const colors = assignColors(
      match.home_player_id ?? null,
      match.player1_id,
      match.player2_id,
    );
    // Un match rejoué a déjà eu des parties : on prend le numéro suivant.
    const { data: last } = await service
      .from("chess_games")
      .select("game_number")
      .eq("match_id", matchId)
      .order("game_number", { ascending: false })
      .limit(1)
      .maybeSingle();
    const { data: created, error: createErr } = await service
      .from("chess_games")
      .insert({
        match_id: matchId,
        game_number: Math.max(0, last?.game_number ?? 0) + 1,
        white_id: colors.whiteId,
        black_id: colors.blackId,
        current_turn: "white",
        fen: INITIAL_FEN,
        ply: 0,
        position_counts: initialPositions(),
        status: "active",
        clock_initial_ms: DEFAULT_CLOCK_MS,
        white_clock_ms: DEFAULT_CLOCK_MS,
        black_clock_ms: DEFAULT_CLOCK_MS,
        last_move_at: new Date().toISOString(),
      })
      .select("*")
      .single();
    if (createErr || !created) {
      // Les deux joueurs ont démarré en même temps : la partie existe déjà.
      const { data: raced } = await activeGame();
      if (raced) return jsonResponse({ game: raced, created: false });
      return jsonResponse({ error: "start_failed" }, 500);
    }
    return jsonResponse({ game: created, created: true });
  }

  const { data: game } = await activeGame();
  if (!game) return jsonResponse({ error: "no_active_game" }, 404);

  const callerSide = colorOf(uid, game.white_id, game.black_id);
  if (callerSide === null) return jsonResponse({ error: "not_a_player" }, 403);
  const turnSide = game.current_turn === "white" ? "white" : "black";
  const elapsedMs = Date.now() - new Date(game.last_move_at).getTime();

  try {
    // ─────────────────────────────── resign ───────────────────────────────
    if (action === "resign") {
      const issue = otherSide(callerSide);
      return finishedResponse(
        await finishGame(service, game.id, issue, "resign", uid),
        issue,
        "resign",
      );
    }

    // ────────────────────────────── timeout ───────────────────────────────
    if (action === "timeout") {
      if (notStartedYet) {
        return jsonResponse({ error: "match_not_started_yet" }, 409);
      }
      const clockOfTurn = turnSide === "white"
        ? game.white_clock_ms
        : game.black_clock_ms;
      if (!chargeClock(clockOfTurn, elapsedMs).flagged) {
        return jsonResponse({ error: "not_flagged", flagged: false }, 409);
      }
      const t = timeoutIssue(game.fen, turnSide);
      return finishedResponse(
        await finishGame(service, game.id, t.issue, t.reason, uid),
        t.issue,
        t.reason,
      );
    }

    // ─────────────────────────────── move ─────────────────────────────────
    if (action !== "move") {
      return jsonResponse({ error: "unknown_action" }, 400);
    }
    if (callerSide !== turnSide) {
      return jsonResponse({ error: "not_your_turn" }, 409);
    }
    const request = parseMoveRequest(body.move);
    if (request === null) return jsonResponse({ error: "bad_move" }, 400);

    // Le temps écoulé est imputé au joueur au trait (= l'appelant).
    const callerClock = callerSide === "white"
      ? game.white_clock_ms
      : game.black_clock_ms;
    const charged = chargeClock(callerClock, elapsedMs);
    if (charged.flagged) {
      const t = timeoutIssue(game.fen, callerSide);
      return finishedResponse(
        await finishGame(service, game.id, t.issue, t.reason, uid),
        t.issue,
        t.reason,
      );
    }

    const played = playMove(
      game.fen,
      (game.position_counts as Record<string, number> | null) ?? {},
      request,
    );
    if (played === null) return jsonResponse({ error: "illegal_move" }, 422);

    const { data: committed, error: commitErr } = await service.rpc(
      "chess_commit",
      {
        p: {
          game_id: game.id,
          ply: game.ply + 1,
          player_id: uid,
          uci: played.uci,
          san: played.san,
          fen: played.fen,
          turn: played.turn,
          positions: played.positions,
          last_move: {
            from: request.from,
            to: request.to,
            promotion: request.promotion ?? null,
            san: played.san,
          },
          white_ms: callerSide === "white"
            ? charged.remaining
            : game.white_clock_ms,
          black_ms: callerSide === "black"
            ? charged.remaining
            : game.black_clock_ms,
          result: played.issue,
          reason: played.reason,
        },
      },
    );
    if (commitErr) return jsonResponse({ error: "move_failed" }, 500);
    if (committed?.ok !== true) {
      return jsonResponse({ error: "move_conflict" }, 409);
    }
    if (played.issue === "ongoing") {
      return jsonResponse({
        status: "ongoing",
        fen: played.fen,
        san: played.san,
        turn: played.turn,
        ply: game.ply + 1,
      });
    }
    return finishedResponse(committed, played.issue, played.reason ?? "");
  } catch (e) {
    console.error("[chess-game]", e instanceof Error ? e.message : e);
    return jsonResponse({ error: "server_error" }, 500);
  }
});
