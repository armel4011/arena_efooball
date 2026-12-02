// Tests de la logique pure de l'autorité échecs (chess-game/logic.ts).
// Lancer : deno test --allow-all  (depuis supabase/functions/)

import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  assignColors,
  chargeClock,
  hasBareKing,
  INITIAL_FEN,
  initialPositions,
  matchRefusal,
  parseMoveRequest,
  type PlayedMove,
  playMove,
  timeoutIssue,
} from "./logic.ts";

/// Joue une suite de coups UCI depuis la position initiale.
function playAll(ucis: string[]) {
  let fen = INITIAL_FEN;
  let positions = initialPositions();
  let last: PlayedMove | null = null;
  for (const u of ucis) {
    const req = parseMoveRequest({
      from: u.slice(0, 2),
      to: u.slice(2, 4),
      promotion: u.length > 4 ? u[4] : undefined,
    });
    assert(req !== null, `forme invalide ${u}`);
    last = playMove(fen, positions, req);
    assert(last !== null, `coup refusé ${u}`);
    fen = last.fen;
    positions = last.positions;
  }
  return last!;
}

Deno.test("assignColors : home_player = blancs, sinon player1", () => {
  assertEquals(assignColors("p2", "p1", "p2").whiteId, "p2");
  assertEquals(assignColors(null, "p1", "p2").whiteId, "p1");
});

Deno.test("matchRefusal : échecs en cours uniquement", () => {
  assertEquals(matchRefusal("chess", "in_progress"), null);
  assertEquals(matchRefusal("draughts", "in_progress"), "not_a_chess_match");
  assertEquals(matchRefusal("chess", "completed"), "match_not_in_progress");
});

Deno.test("chargeClock : décompte et drapeau", () => {
  assertEquals(chargeClock(1000, 400), { remaining: 600, flagged: false });
  assertEquals(chargeClock(1000, 1500), { remaining: 0, flagged: true });
  assertEquals(chargeClock(null, 99999), { remaining: null, flagged: false });
});

Deno.test("parseMoveRequest : refuse les formes invalides", () => {
  assertEquals(parseMoveRequest({ from: "e2", to: "e4" }), {
    from: "e2",
    to: "e4",
  });
  assertEquals(parseMoveRequest({ from: "e9", to: "e4" }), null);
  assertEquals(parseMoveRequest({ from: "e7", to: "e8", promotion: "k" }), null);
  assertEquals(parseMoveRequest("e2e4"), null);
});

Deno.test("playMove : coup légal, SAN et trait", () => {
  const r = playAll(["e2e4"]);
  assertEquals(r.san, "e4");
  assertEquals(r.turn, "black");
  assertEquals(r.issue, "ongoing");
});

Deno.test("playMove : coup illégal refusé", () => {
  const req = parseMoveRequest({ from: "e2", to: "e5" })!;
  assertEquals(playMove(INITIAL_FEN, initialPositions(), req), null);
});

Deno.test("mat du berger : les blancs gagnent", () => {
  const r = playAll(["e2e4", "e7e5", "f1c4", "b8c6", "d1h5", "g8f6", "h5f7"]);
  assertEquals(r.issue, "white");
  assertEquals(r.reason, "checkmate");
  assertEquals(r.san, "Qxf7#");
});

Deno.test("triple répétition : nulle", () => {
  const r = playAll([
    "g1f3", "g8f6", "f3g1", "f6g8",
    "g1f3", "g8f6", "f3g1", "f6g8",
  ]);
  assertEquals(r.issue, "draw");
  assertEquals(r.reason, "threefold");
});

Deno.test("promotion : obligatoire et appliquée", () => {
  const fen = "8/P6k/8/8/8/8/8/K7 w - - 0 1";
  assertEquals(
    playMove(fen, {}, parseMoveRequest({ from: "a7", to: "a8" })!),
    null,
  );
  const r = playMove(
    fen,
    {},
    parseMoveRequest({ from: "a7", to: "a8", promotion: "q" })!,
  )!;
  assertEquals(r.san, "a8=Q");
  assertEquals(r.uci, "a7a8q");
});

Deno.test("pat : nulle", () => {
  const r = playMove(
    "k7/8/1Q6/8/8/8/8/7K w - - 0 1",
    {},
    parseMoveRequest({ from: "b6", to: "c7" })!,
  )!;
  assertEquals(r.issue, "draw");
  assertEquals(r.reason, "stalemate");
});

Deno.test("temps : défaite, sauf face à un roi seul", () => {
  const fen = "4k3/8/8/8/8/8/8/R3K3 b - - 0 40";
  assertEquals(timeoutIssue(fen, "black"), { issue: "white", reason: "timeout" });
  assertEquals(timeoutIssue(fen, "white"), {
    issue: "draw",
    reason: "timeout_insufficient",
  });
  assert(hasBareKing(fen, "black"));
  assert(!hasBareKing(fen, "white"));
});
