// =============================================================================
// ARENA — Edge Function : export-user-data
// =============================================================================
// Droit RGPD à la portabilité : agrège dans un JSON unique toutes les
// données personnelles du user appelant (profil + matchs + paiements +
// chats + notifs + …) et le retourne en download.
//
// Auth : JWT user requis (verify_jwt=true). On lit `auth.getUser()` et
// jamais un id passé dans le body — un user ne peut exporter que sa
// propre donnée. Super-admin peut techniquement exporter le sien comme
// tout autre user (pas d'endpoint cross-user en V1, ce serait un autre
// flux d'enquête).
//
// Inputs : POST sans body.
// Output : JSON contenant `{ format, exportedAt, userId, profile, matches,
//          competitionRegistrations, payments, payouts, notifications,
//          disputes, streams, chatMessages, antiCheatEvents,
//          reintegrationRequests }`. Headers Content-Disposition pour
//          forcer un download "arena-data-{userId}-{date}.json".
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { logSecurityEvent, rateLimitHit } from "../_shared/security.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import {
  buildExportBundle,
  disputesOrFilter,
  exportFilename,
  hasBearerToken,
  matchesOrFilter,
  stripSensitiveProfileFields,
} from "./logic.ts";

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
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return jsonResponse({ error: "server_misconfigured" }, 500);
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  if (!hasBearerToken(authHeader)) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }

  // Récupère l'identité depuis le JWT — on n'accepte *jamais* un userId
  // côté body, pour éviter qu'un user puisse exporter celui d'un autre.
  const userClient = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authHeader } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser();
  if (userErr || !userData.user) {
    return jsonResponse({ error: "unauthenticated" }, 401);
  }
  const userId = userData.user.id;

  // Pour la lecture on bypass RLS (service role) — sinon les tables avec
  // policies restrictives (anti_cheat_events, disputes) refuseraient. On
  // filtre *manuellement* par userId à chaque requête, double-checké.
  const service = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Plafond de requêtes (audit 2026-12-05).
  if (!(await rateLimitHit(service, `export:${userId}`, 3, 3600))) {
    await logSecurityEvent(service, "rate_limited", {
      req,
      userId: userId,
      source: "export-user-data",
    });
    return jsonResponse({ error: "too_many_requests" }, 429);
  }

  // Profile — on lit sans le secret TOTP, mais on garde les autres champs
  // (les colonnes de conformité RGPD doivent être visibles à l'export).
  const { data: profile, error: profileErr } = await service
    .from("profiles")
    .select("*")
    .eq("id", userId)
    .maybeSingle();
  if (profileErr || !profile) {
    return jsonResponse({ error: "profile_not_found" }, 404);
  }
  stripSensitiveProfileFields(profile as Record<string, unknown>);

  // Lecture complète, par pages : une erreur fait échouer l'export plutôt que de
  // livrer un fichier incomplet présenté comme complet.
  const all = async (
    table: string,
    filter: { eq?: string; or?: string },
    columns = "*",
  ): Promise<unknown[]> => {
    const rows: unknown[] = [];
    for (let from = 0; from < 50_000; from += 1000) {
      const q = service.from(table).select(columns);
      const { data, error } = await (filter.eq
        ? q.eq(filter.eq, userId)
        : q.or(filter.or as string)).range(from, from + 999);
      if (error) throw new Error(`${table}: ${error.message}`);
      rows.push(...(data ?? []));
      if (!data || data.length < 1000) break;
    }
    return rows;
  };

  const nowIso = new Date().toISOString();
  let bundle: Record<string, unknown>;
  try {
    const [
      registrations,
      matches,
      payments,
      payouts,
      notifications,
      disputes,
      streams,
      chatMessages,
      antiCheatEvents,
      reintegrationRequests,
      freeRewardCreditMoves,
      friendships,
      calls,
      draughtsGames,
      draughtsMoves,
      chessGames,
      chessMoves,
      matchEvents,
      streamComments,
      adminMessages,
      onboarding,
      tutorialViews,
      files,
    ] = await Promise.all([
      all("competition_registrations", { eq: "player_id" }),
      all("matches", { or: matchesOrFilter(userId) }),
      all("payments", { eq: "user_id" }),
      all("payouts", { eq: "user_id" }),
      all("notifications", { eq: "user_id" }),
      all("disputes", { or: disputesOrFilter(userId) }),
      all("streams", { eq: "player_id" }),
      all("chat_messages", { eq: "sender_id" }),
      all("anti_cheat_events", { eq: "profile_id" }),
      all("reintegration_requests", { eq: "user_id" }),
      all("free_reward_credit_moves", { eq: "player_id" }),
      all("friendships", {
        or: `requester_id.eq.${userId},addressee_id.eq.${userId}`,
      }),
      all("calls", { or: `caller_id.eq.${userId},callee_id.eq.${userId}` }),
      all("draughts_games", { or: `white_id.eq.${userId},black_id.eq.${userId}` }),
      all("draughts_moves", { eq: "player_id" }),
      all("chess_games", { or: `white_id.eq.${userId},black_id.eq.${userId}` }),
      all("chess_moves", { eq: "player_id" }),
      all("match_events", { eq: "created_by" }),
      all("stream_comments", { eq: "author_id" }),
      all("admin_chat_messages", { eq: "recipient_id" }),
      all("user_onboarding_seen", { eq: "user_id" }),
      all("tutorial_video_views", { eq: "user_id" }),
      service.rpc("personal_storage_objects", { p_user_id: userId }).then(
        ({ data, error }) => {
          if (error) throw new Error(`files: ${error.message}`);
          return (data ?? []) as unknown[];
        },
      ),
    ]);
    bundle = buildExportBundle(userId, nowIso, profile, {
      registrations,
      matches,
      payments,
      payouts,
      notifications,
      disputes,
      streams,
      chatMessages,
      antiCheatEvents,
      reintegrationRequests,
      freeRewardCreditMoves,
      extra: {
        friendships,
        calls,
        draughtsGames,
        draughtsMoves,
        chessGames,
        chessMoves,
        matchEvents,
        streamComments,
        adminMessages,
        onboarding,
        tutorialViews,
        files,
      },
    });
  } catch (e) {
    console.error("[export-user-data]", e instanceof Error ? e.message : e);
    return jsonResponse({ error: "export_failed" }, 500);
  }

  const filename = exportFilename(userId, nowIso);
  return new Response(JSON.stringify(bundle, null, 2), {
    status: 200,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Content-Disposition": `attachment; filename="${filename}"`,
    },
  });
});
