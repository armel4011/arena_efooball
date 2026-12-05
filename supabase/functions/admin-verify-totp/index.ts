// =============================================================================
// ARENA — Edge Function : admin-verify-totp
// =============================================================================
// Vérifie le code TOTP juste après le sign-in email + password de l'admin.
//
// Flow côté Flutter :
//   1. `LoginAdminScreen` → `signInAdmin(email, password)` → Supabase
//      crée une session standard, le router redirige vers
//      `TotpVerifyScreen` si `profile.totp_enabled == true`.
//   2. L'écran appelle cette EF avec le code 6 chiffres (ou un backup
//      code single-use). Sur 200, le router file vers le dashboard.
//      Sur 401, on incrémente le compteur d'échecs et on demande un
//      nouveau code.
//
// Important : la session Supabase est déjà valide à ce stade (le user a
// fourni son password). Cette EF n'attribue pas de session, elle
// confirme juste que le 2e facteur a passé. Les actions sensibles
// déclenchent ensuite `admin-stepup-totp` au cas par cas.
//
// Inputs (POST JSON) : { code: string }
// Output             : { profile: {...} } (subset Profile pour le client)
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { logSecurityEvent, markTotpSession } from "../_shared/security.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import { verifySecondFactor } from "../_shared/totp_verify.ts";
import {
  hasBearer,
  canUseTotp,
  isUsableAccount,
  isBackupCodeFormat,
  isSixDigitCode,
} from "../_shared/auth_guards.ts";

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

serveWithCors(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const hmacKey = Deno.env.get("TOTP_BACKUP_HMAC_KEY");
  if (!supabaseUrl || !anonKey || !serviceKey || !hmacKey) {
    return jsonResponse({ error: "server_misconfigured" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!hasBearer(authHeader)) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }

  let body: { code?: unknown };
  try {
    body = await req.json();
  } catch (_) {
    return jsonResponse({ error: "bad_json" }, 400);
  }
  const code = typeof body.code === "string" ? body.code.trim() : "";
  if (!isSixDigitCode(code) && !isBackupCodeFormat(code)) {
    return jsonResponse({ error: "bad_code_format" }, 400);
  }

  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser();
  if (userErr || !userData.user) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }
  const user = userData.user;

  const service = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // On lit le profil complet (`select *`) puis on retire `totp_secret`
  // avant de retourner — c'est plus robuste qu'une allowlist qui dérive
  // à chaque ajout de colonne. Le freezed Profile.fromJson côté Flutter
  // ignore aussi `backup_codes` / `totp_secret` via son `_normalize`.
  const { data: profile, error: profileErr } = await service
    .from("profiles")
    .select("*")
    .eq("id", user.id)
    .maybeSingle();
  if (profileErr || !profile) {
    return jsonResponse({ error: "profile_not_found" }, 404);
  }
  if (!canUseTotp(profile.role) || !isUsableAccount(profile)) {
    return jsonResponse({ error: "forbidden_role" }, 403);
  }
  if (!profile.totp_enabled || !profile.totp_secret) {
    return jsonResponse({ error: "totp_not_configured" }, 412);
  }

  const factor = await verifySecondFactor(service, profile, code, hmacKey);
  if (!factor.ok) {
    await logSecurityEvent(service, "totp_failed", {
      req,
      userId: user.id,
      source: "admin-verify-totp",
      details: { status: factor.status },
    });
    return jsonResponse(factor.body, factor.status);
  }
  await markTotpSession(service, user.id, authHeader);

  const safeProfile: Record<string, unknown> = { ...profile };
  for (
    const k of [
      "totp_secret",
      "backup_codes",
      "last_totp_step",
      "fcm_token",
      "voip_token",
      "device_id",
      "totp_session_id",
    ]
  ) delete safeProfile[k];
  return jsonResponse({ method: factor.method, profile: safeProfile });
});
