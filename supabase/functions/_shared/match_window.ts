// =============================================================================
// ARENA — Fenêtre de démarrage d'un match joué dans l'app (dames, échecs).
// =============================================================================
// Un joueur peut passer son match `in_progress` jusqu'à 10 minutes avant
// `scheduled_at` (trigger `guard_matches_player_whitelist`). Les Edge
// Functions `draughts-game` et `chess-game` doivent accepter la même fenêtre :
// sinon le match est « en cours » mais la partie refuse de se créer, et il
// reste bloqué (incident du 2026-12-08).
//
// À garder identique à l'intervalle de la garde SQL.
// =============================================================================

export const START_EARLY_MS = 10 * 60 * 1000;

/** Vrai si la partie peut démarrer (ou une victoire au temps être réclamée). */
export function startWindowOpen(
  scheduledAt: string | null | undefined,
  nowMs: number = Date.now(),
): boolean {
  if (!scheduledAt) return true;
  const at = new Date(scheduledAt).getTime();
  if (Number.isNaN(at)) return true;
  return at - START_EARLY_MS <= nowMs;
}
