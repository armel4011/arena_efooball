// =============================================================================
// ARENA — _shared/cors.ts (audit sécurité 2026-12-05)
// =============================================================================
// Avant : chaque Edge Function répondait `Access-Control-Allow-Origin: *`,
// donc n'importe quel site pouvait appeler les fonctions depuis le navigateur
// d'un utilisateur connecté à la version web.
//
// Maintenant : seules les origines d'ARENA sont autorisées (liste
// surchargeable par le secret CORS_ALLOWED_ORIGINS, séparée par des virgules,
// ex. pour un serveur de dev local). Les apps Android / Windows n'envoient pas
// d'en-tête Origin : elles ne sont pas concernées par CORS.
//
// `serveWithCors(handler)` remplace `Deno.serve(handler)` : il pose sur
// chaque réponse l'origine exacte de la requête si elle est autorisée (le
// site répond sur arena237.com ET www.arena237.com), la première sinon.
// =============================================================================

const DEFAULT_ORIGINS = ["https://arena237.com", "https://www.arena237.com"];

export function allowedOrigins(
  raw: string | undefined = Deno.env.get("CORS_ALLOWED_ORIGINS"),
): string[] {
  const list = (raw ?? "")
    .split(",")
    .map((o) => o.trim().replace(/\/+$/, ""))
    .filter((o) => /^https?:\/\/[^\s/]+$/.test(o));
  return list.length > 0 ? list : DEFAULT_ORIGINS;
}

/** Origine par défaut, pour les en-têtes statiques (préflight inclus). */
export const ALLOWED_ORIGIN = allowedOrigins()[0];

/** Origine à renvoyer : celle de la requête si elle est autorisée. */
export function corsOriginFor(
  origin: string | null,
  allowed: string[] = allowedOrigins(),
): string {
  return origin !== null && allowed.includes(origin) ? origin : allowed[0];
}

type Handler = (req: Request) => Response | Promise<Response>;

export function serveWithCors(handler: Handler) {
  return Deno.serve(async (req: Request): Promise<Response> => {
    const res = await handler(req);
    const origin = corsOriginFor(req.headers.get("Origin"));
    try {
      res.headers.set("Access-Control-Allow-Origin", origin);
      res.headers.append("Vary", "Origin");
      return res;
    } catch (_) {
      // En-têtes immuables (réponse relayée telle quelle) : on recopie.
      const headers = new Headers(res.headers);
      headers.set("Access-Control-Allow-Origin", origin);
      headers.append("Vary", "Origin");
      return new Response(res.body, {
        status: res.status,
        statusText: res.statusText,
        headers,
      });
    }
  });
}
