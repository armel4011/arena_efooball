// =============================================================================
// ARENA — _shared/security.ts (audit sécurité 2026-12-05)
// =============================================================================
// Outils communs aux Edge Functions :
//   - clientIp(req)            : IP réelle (Cloudflare / proxy Supabase)
//   - jwtSessionId(authHeader) : claim `session_id` du JWT (déjà vérifié par
//                                auth.getUser() avant usage)
//   - logSecurityEvent(...)    : trace dans public.security_events
//   - rateLimitHit(...)        : plafond de requêtes (public.edge_rate_hit)
// Les deux derniers n'échouent jamais : une panne du journal ou du compteur
// ne doit pas bloquer un utilisateur légitime (le compteur s'ouvre, mais la
// panne est tracée dans les logs de la fonction).
// =============================================================================

// deno-lint-ignore no-explicit-any
type ServiceClient = any;

export function clientIp(req: Request): string | null {
  const cf = req.headers.get("cf-connecting-ip");
  if (cf) return cf.trim().slice(0, 64);
  const xff = req.headers.get("x-forwarded-for");
  if (xff) return xff.split(",")[0].trim().slice(0, 64);
  return null;
}

/** `session_id` du JWT Supabase, ou null s'il est absent / illisible. */
export function jwtSessionId(authHeader: string | null): string | null {
  if (!authHeader?.startsWith("Bearer ")) return null;
  const parts = authHeader.slice(7).split(".");
  if (parts.length !== 3) return null;
  try {
    const b64 = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const padded = b64 + "=".repeat((4 - (b64.length % 4)) % 4);
    const payload = JSON.parse(atob(padded));
    const sid = payload?.session_id;
    return typeof sid === "string" &&
        /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
          sid,
        )
      ? sid
      : null;
  } catch (_) {
    return null;
  }
}

export async function logSecurityEvent(
  service: ServiceClient,
  eventType: string,
  opts: {
    req?: Request;
    userId?: string | null;
    source?: string;
    severity?: "info" | "warning" | "critical";
    details?: Record<string, unknown>;
  } = {},
): Promise<void> {
  try {
    const { error } = await service.rpc("log_security_event", {
      p_event_type: eventType,
      p_severity: opts.severity ?? "warning",
      p_user_id: opts.userId ?? null,
      p_ip: opts.req ? clientIp(opts.req) : null,
      p_source: opts.source ?? null,
      p_details: opts.details ?? {},
    });
    if (error) console.error("[security] log failed:", error.message);
  } catch (e) {
    console.error("[security] log failed:", String(e));
  }
}

/** true = autorisé ; false = plafond atteint (répondre 429). */
export async function rateLimitHit(
  service: ServiceClient,
  bucket: string,
  max: number,
  windowSeconds: number,
): Promise<boolean> {
  try {
    const { data, error } = await service.rpc("edge_rate_hit", {
      p_bucket: bucket,
      p_max: max,
      p_window_seconds: windowSeconds,
    });
    if (error) {
      console.error("[rate-limit] indisponible:", error.message);
      return true;
    }
    return data !== false;
  } catch (e) {
    console.error("[rate-limit] indisponible:", String(e));
    return true;
  }
}

/**
 * Enregistre la session courante comme « validée par TOTP »
 * (profiles.totp_session_id). C'est ce que is_admin() vérifie côté base
 * quand app_config.admin_2fa_enforced = true. `null` efface (reset TOTP).
 */
export async function markTotpSession(
  service: ServiceClient,
  userId: string,
  authHeader: string | null,
  clear = false,
): Promise<boolean> {
  const sid = clear ? null : jwtSessionId(authHeader);
  if (!clear && !sid) {
    console.error("[totp] session_id absent du JWT : session non enregistrée");
    return false;
  }
  const { error } = await service
    .from("profiles")
    .update({ totp_session_id: sid })
    .eq("id", userId);
  if (error) console.error("[totp] session non enregistrée:", error.message);
  return !error;
}
