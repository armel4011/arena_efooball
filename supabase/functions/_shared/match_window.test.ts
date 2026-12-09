// Lancer : deno test --allow-read  (depuis supabase/functions/)
import { assertEquals } from "jsr:@std/assert@1";
import { START_EARLY_MS, startWindowOpen } from "./match_window.ts";

const at = "2026-12-08T19:48:13.400Z";
const atMs = new Date(at).getTime();

Deno.test("même fenêtre que la garde SQL : 10 minutes", () => {
  assertEquals(START_EARLY_MS, 10 * 60 * 1000);
});

Deno.test("incident du 2026-12-08 : démarrage à T-4 min accepté", () => {
  // Match passé in_progress à 19:43:47 pour une heure prévue à 19:48:13.
  assertEquals(
    startWindowOpen(at, new Date("2026-12-08T19:43:49Z").getTime()),
    true,
  );
});

Deno.test("limite exacte T-10 min acceptée, T-10 min 1 s refusée", () => {
  assertEquals(startWindowOpen(at, atMs - START_EARLY_MS), true);
  assertEquals(startWindowOpen(at, atMs - START_EARLY_MS - 1000), false);
});

Deno.test("après l'heure prévue : accepté", () => {
  assertEquals(startWindowOpen(at, atMs + 60_000), true);
});

Deno.test("heure absente ou illisible : pas de blocage", () => {
  assertEquals(startWindowOpen(null, atMs), true);
  assertEquals(startWindowOpen(undefined, atMs), true);
  assertEquals(startWindowOpen("n'importe quoi", atMs), true);
});
