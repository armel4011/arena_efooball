// =============================================================================
// ARENA — Edge Function : cleanup-deleted-accounts
// =============================================================================
// Job RGPD : ANONYMISE les comptes soft-deleted depuis plus de 30 jours.
//
// ⚠️ On n'appelle PLUS `auth.admin.deleteUser` (fix audit C-1) : les FK
// `ON DELETE RESTRICT` de payments/payouts/competition_registrations bloquaient
// la suppression du profile (cascade depuis auth.users) pour tout utilisateur
// ayant transigé → le compte restait en limbe indéfiniment. Décision produit :
// anonymiser en place et CONSERVER les pièces comptables (obligation légale).
//
// Workflow par compte :
//   1. Purge les médias storage personnels (match-proofs/recordings).
//   2. `anonymize_deleted_account(id)` (RPC service_role) : scrub les PII du
//      profile + pose `anonymized_at`.
//   3. Scrub l'identité côté auth.users (email anonymisé, métadonnées vidées,
//      mot de passe aléatoire, login banni) — on GARDE la ligne car
//      `profiles.id REFERENCES auth.users` et les FK compta y pendent.
//
// Idempotence : filtre `anonymized_at IS NULL` → un compte déjà anonymisé
// n'est jamais retraité.
//
// Auth : webhook secret partagé (même secret que dispatch_notification).
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import { timingSafeEqual } from "../_shared/timing.ts";
import { safeDetail } from "../_shared/errors.ts";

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

  // Auth : shared bearer entre pg_cron et l'EF (même secret que
  // dispatch_notification). On bloque même si verify_jwt=false côté
  // platform, pour éviter qu'un curl anonyme déclenche le job.
  const expected = `Bearer ${Deno.env.get("WEBHOOK_SECRET") ?? ""}`;
  const got = req.headers.get("authorization") ?? "";
  if (expected.length < "Bearer ".length + 8 || !timingSafeEqual(got, expected)) {
    return jsonResponse({ error: "unauthorized" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ error: "server_misconfigured" }, 500);
  }

  const service = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Fenêtre RGPD : anonymisation 30 jours après le soft-delete. Le user a eu
  // cette période pour annuler en se reconnectant.
  const cutoff = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000)
    .toISOString();

  const { data: candidates, error: queryErr } = await service
    .from("profiles")
    .select("id, deleted_at")
    .lt("deleted_at", cutoff)
    .eq("is_active", false)
    .is("anonymized_at", null) // idempotence : pas de retraitement.
    .order("deleted_at")
    .limit(20); // reste sous la durée maximale d'une fonction
  if (queryErr) {
    return jsonResponse(
      { error: "candidates_lookup_failed", detail: safeDetail(queryErr.message, "cleanup-deleted-accounts") },
      500,
    );
  }
  if (!candidates || candidates.length === 0) {
    return jsonResponse({ processed: 0, anonymized: 0, errors: [] });
  }

  const errors: Array<{ id: string; step: string; message: string }> = [];
  let anonymized = 0;

  for (const profile of candidates) {
    const userId = profile.id as string;
    // Étape en échec → on s'arrête là pour ce compte : il sera repris demain.
    // `anonymized_at` n'est posé qu'à la toute fin.
    const fail = (step: string, message: string) =>
      errors.push({ id: userId, step, message });

    // 1. Fichiers personnels, tous compartiments.
    const { data: objects, error: objErr } = await service.rpc(
      "personal_storage_objects",
      { p_user_id: userId },
    );
    if (objErr) {
      fail("storage:list", objErr.message);
      continue;
    }
    const byBucket = new Map<string, string[]>();
    for (const o of (objects ?? []) as Array<{ bucket: string; path: string }>) {
      byBucket.set(o.bucket, [...(byBucket.get(o.bucket) ?? []), o.path]);
    }
    let storageOk = true;
    for (const [bucket, paths] of byBucket) {
      for (let k = 0; k < paths.length; k += 500) {
        const { error: rmErr } = await service.storage
          .from(bucket)
          .remove(paths.slice(k, k + 500));
        if (rmErr) {
          fail(`storage:${bucket}`, rmErr.message);
          storageOk = false;
        }
      }
    }
    if (!storageOk) continue;

    // 2. Connexion : email anonymisé, mot de passe aléatoire, bannie. On garde la
    //    ligne auth.users (profiles et pièces comptables y sont rattachés).
    const { error: authErr } = await service.auth.admin.updateUserById(userId, {
      email: `${userId}@deleted.invalid`,
      password: crypto.randomUUID() + crypto.randomUUID(),
      ban_duration: "876000h", // ~100 ans : login définitivement désactivé.
    });
    if (authErr && !/not found|404/i.test(authErr.message ?? "")) {
      fail("auth.updateUserById", authErr.message ?? "");
      continue;
    }

    // 3. Données personnelles + marque « traité ».
    const { error: rpcErr } = await service.rpc("anonymize_deleted_account", {
      p_user_id: userId,
    });
    if (rpcErr) {
      fail("anonymize_rpc", rpcErr.message);
      continue;
    }
    anonymized++;
  }

  return jsonResponse({ processed: candidates.length, anonymized, errors, cutoff });
});
