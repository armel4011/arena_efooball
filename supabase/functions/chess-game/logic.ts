// =============================================================================
// ARENA — Edge Function chess-game : logique pure (testable sans DB).
// =============================================================================
// Règles d'échecs complètes via chess.js (roque, prise en passant, promotion,
// mat, pat, matériel insuffisant). La triple répétition est comptée ici sur
// `position_counts` (persisté), car la partie est rechargée depuis sa FEN à
// chaque coup.
// =============================================================================

import { Chess } from "npm:chess.js@1.0.0";

export type Side = "white" | "black";
export type Issue = "ongoing" | Side | "draw";

export const INITIAL_FEN =
  "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1";
export const DEFAULT_CLOCK_MS = 10 * 60 * 1000; // cadence rapide 10+0

/// Le `home_player` (sinon player1) a les Blancs.
export function assignColors(
  homePlayerId: string | null,
  player1Id: string,
  player2Id: string,
): { whiteId: string; blackId: string } {
  const white = homePlayerId === player2Id ? player2Id : player1Id;
  const black = white === player1Id ? player2Id : player1Id;
  return { whiteId: white, blackId: black };
}

export function colorOf(
  uid: string,
  whiteId: string,
  blackId: string,
): Side | null {
  if (uid === whiteId) return "white";
  if (uid === blackId) return "black";
  return null;
}

export function otherSide(s: Side): Side {
  return s === "white" ? "black" : "white";
}

/// Temps restant (≥ 0) et chute du drapeau. `clockMs` null = sans horloge.
export function chargeClock(
  clockMs: number | null,
  elapsedMs: number,
): { remaining: number | null; flagged: boolean } {
  if (clockMs === null) return { remaining: null, flagged: false };
  const remaining = clockMs - Math.max(0, elapsedMs);
  if (remaining <= 0) return { remaining: 0, flagged: true };
  return { remaining, flagged: false };
}

/// Refus d'une action : le match doit être une compétition d'échecs en cours.
export function matchRefusal(game: string | null, status: string): string | null {
  if (game !== "chess") return "not_a_chess_match";
  if (status !== "in_progress") return "match_not_in_progress";
  return null;
}

/// Clé de répétition : placement, trait, roques, et case de prise en passant
/// seulement si une prise en passant est réellement jouable.
export function positionKey(chess: Chess): string {
  const [board, turn, castling, ep] = chess.fen().split(" ");
  const epLive = ep !== "-" &&
    chess.moves({ verbose: true }).some((m) => m.flags.includes("e"));
  return `${board} ${turn} ${castling} ${epLive ? ep : "-"}`;
}

export function initialPositions(): Record<string, number> {
  return { [positionKey(new Chess(INITIAL_FEN))]: 1 };
}

export interface MoveRequest {
  from: string;
  to: string;
  promotion?: "q" | "r" | "b" | "n";
}

const SQUARE = /^[a-h][1-8]$/;

/// Valide la forme du coup envoyé par le client (pas sa légalité).
export function parseMoveRequest(raw: unknown): MoveRequest | null {
  if (typeof raw !== "object" || raw === null) return null;
  const r = raw as Record<string, unknown>;
  if (typeof r.from !== "string" || !SQUARE.test(r.from)) return null;
  if (typeof r.to !== "string" || !SQUARE.test(r.to)) return null;
  if (r.promotion === undefined || r.promotion === null) {
    return { from: r.from, to: r.to };
  }
  if (r.promotion !== "q" && r.promotion !== "r" && r.promotion !== "b" &&
    r.promotion !== "n") return null;
  return { from: r.from, to: r.to, promotion: r.promotion };
}

export interface PlayedMove {
  fen: string;
  san: string;
  uci: string;
  turn: Side;
  positions: Record<string, number>;
  issue: Issue;
  reason: string | null;
}

/// Joue le coup sur la position `fen`. `null` = coup illégal (ou position
/// corrompue). La promotion est obligatoire pour un pion qui atteint la
/// dernière rangée : sans elle, le coup est refusé.
export function playMove(
  fen: string,
  positions: Record<string, number>,
  req: MoveRequest,
): PlayedMove | null {
  let chess: Chess;
  try {
    chess = new Chess(fen);
  } catch {
    return null;
  }
  const legal = chess.moves({ verbose: true }).filter((m) =>
    m.from === req.from && m.to === req.to
  );
  if (legal.length === 0) return null;
  const isPromotion = legal.some((m) => m.promotion !== undefined);
  if (isPromotion && req.promotion === undefined) return null;
  if (!isPromotion && req.promotion !== undefined) return null;

  const mover: Side = chess.turn() === "w" ? "white" : "black";
  let san: string;
  try {
    san = chess.move({ from: req.from, to: req.to, promotion: req.promotion })
      .san;
  } catch {
    return null;
  }
  const key = positionKey(chess);
  const nextPositions = { ...positions, [key]: (positions[key] ?? 0) + 1 };
  const halfmove = Number(chess.fen().split(" ")[4] ?? "0");

  let issue: Issue = "ongoing";
  let reason: string | null = null;
  if (chess.isCheckmate()) {
    issue = mover;
    reason = "checkmate";
  } else if (chess.isStalemate()) {
    issue = "draw";
    reason = "stalemate";
  } else if (chess.isInsufficientMaterial()) {
    issue = "draw";
    reason = "insufficient";
  } else if (nextPositions[key] >= 3) {
    issue = "draw";
    reason = "threefold";
  } else if (halfmove >= 100) {
    issue = "draw";
    reason = "fifty_moves";
  }

  return {
    fen: chess.fen(),
    san,
    uci: `${req.from}${req.to}${req.promotion ?? ""}`,
    turn: chess.turn() === "w" ? "white" : "black",
    positions: nextPositions,
    issue,
    reason,
  };
}

/// Le camp ne possède plus que son roi ?
export function hasBareKing(fen: string, side: Side): boolean {
  const board = fen.split(" ")[0] ?? "";
  const pieces = side === "white" ? /[PNBRQ]/ : /[pnbrq]/;
  return !pieces.test(board);
}

/// Issue d'une chute de drapeau du camp `flagged` : défaite, sauf si
/// l'adversaire n'a plus que son roi (nulle, règle FIDE).
export function timeoutIssue(
  fen: string,
  flagged: Side,
): { issue: Issue; reason: string } {
  const winner = otherSide(flagged);
  if (hasBareKing(fen, winner)) {
    return { issue: "draw", reason: "timeout_insufficient" };
  }
  return { issue: winner, reason: "timeout" };
}
