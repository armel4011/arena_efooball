// =============================================================================
// ARENA — Edge Function : cleanup-streams
// =============================================================================
// Maintenance horaire des streams Agora + des enregistrements stockés :
//
//   1. **Ferme les streams "stale"** — `is_active=true AND ended_at IS
//      NULL` mais le match est en `status='completed'` (admin a clos)
//      OU `started_at < now() - 6h` (le broadcaster a probablement
//      tué l'app sans ack). On flippe `is_active=false`, `is_public=false`,
//      `ended_at=now()` pour que la LiveStreamsPage ne montre plus le
//      flux et que le frontend n'essaye plus de réémettre un token Agora.
//
//   2. **Purge les ENREGISTREMENTS anti-triche à J+1** — vidéos
//      `match-recordings/{matchId}/...` (recorder natif + LiveKit Track
//      Egress). On ne les garde qu'UN JOUR après la fin de la capture,
//      SAUF si un litige est ouvert sur le match (on conserve alors la
//      preuve). On efface les blobs et on remet `streams.url`/`storage_path`
//      à null (l'historique de la row reste).
//
//   2b. **Purge les PREUVES anti-triche uploadées à la demande** — blobs
//      `match-recordings` référencés par une ligne `native_recorder` sans
//      `ended_at` mais avec `expires_at` échu (~J+30, posé par proof-verify).
//      Purge objet par objet (chaque joueur a sa propre échéance).
//
//   3. **Purge les PREUVES utilisateur à J+30** — screenshots/vidéos de
//      litige `match-proofs/{matchId}/...` (matchs completed > 30j). Pièces
//      de litige, conservées plus longtemps que les captures anti-triche.
//
//   4. **Balaye les BLOBS ORPHELINS** — objets `match-recordings/{matchId}/`
//      qu'aucune ligne `streams` ne référence (proof-verify jamais appelé),
//      pour des matchs terminaux anciens (>30j), hors litige. Conservateur :
//      on ne purge que si AUCUN blob du match n'est encore référencé.
//
// Auth : webhook secret partagé (même que cleanup-deleted-accounts).
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import type { ServiceClient } from "../_shared/db.ts";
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

/// Liste tous les fichiers sous `bucket/{matchId}/...` et les supprime.
/// Récursif sur 1 niveau (convention `{matchId}/{userId}/file.ext`).
async function purgeMatchStorage(
  client: ServiceClient,
  bucket: string,
  matchId: string,
): Promise<{ deleted: number; error?: string }> {
  // List les sous-dossiers du matchId (généralement `{userId}` ou un
  // niveau direct selon le bucket). On collecte tous les fichiers.
  const { data: rootEntries, error: listErr } = await client.storage
    .from(bucket)
    .list(matchId, { limit: 1000 });
  if (listErr) return { deleted: 0, error: listErr.message };
  if (!rootEntries || rootEntries.length === 0) return { deleted: 0 };

  const paths: string[] = [];
  for (const entry of rootEntries) {
    if (entry.id !== null) {
      // Fichier directement sous {matchId}/
      paths.push(`${matchId}/${entry.name}`);
      continue;
    }
    // Sous-dossier (e.g. {userId}) — liste son contenu.
    const subPrefix = `${matchId}/${entry.name}`;
    const { data: subFiles } = await client.storage
      .from(bucket)
      .list(subPrefix, { limit: 1000 });
    if (!subFiles) continue;
    for (const f of subFiles) {
      if (f.id === null) continue;
      paths.push(`${subPrefix}/${f.name}`);
    }
  }
  if (paths.length === 0) return { deleted: 0 };
  const { error: rmErr } = await client.storage.from(bucket).remove(paths);
  if (rmErr) return { deleted: 0, error: rmErr.message };
  return { deleted: paths.length };
}

serveWithCors(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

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
  const sb = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // ─────────────────────────────────────────────────────────────────
  // 1) Stale streams : actifs mais le match est fini ou l'overlay a
  //    démarré il y a plus de 6h sans envoyer d'ack.
  // ─────────────────────────────────────────────────────────────────
  const sixHoursAgo = new Date(Date.now() - 6 * 60 * 60 * 1000)
    .toISOString();

  // Step 1a — streams dont le match a déjà bouclé.
  const { data: finishedMatchStreams, error: fmsErr } = await sb
    .from("streams")
    .select("id, match_id, matches!inner(status)")
    .eq("is_active", true)
    .is("ended_at", null)
    .eq("matches.status", "completed");

  const staleIds: string[] = [];
  if (fmsErr) {
    // Log mais continue — pas de blocker.
    console.error("finished_match_streams query failed:", fmsErr.message);
  } else if (finishedMatchStreams) {
    for (const s of finishedMatchStreams) staleIds.push(s.id as string);
  }

  // Step 1b — streams dont le started_at est trop ancien (>6h) sans
  // qu'on connaisse le statut du match : couvre le cas "broadcaster
  // a kill l'app sans appeler stop()".
  const { data: ancientStreams, error: ancientErr } = await sb
    .from("streams")
    .select("id")
    .eq("is_active", true)
    .is("ended_at", null)
    .lt("started_at", sixHoursAgo);
  if (ancientErr) {
    console.error("ancient_streams query failed:", ancientErr.message);
  } else if (ancientStreams) {
    for (const s of ancientStreams) {
      if (!staleIds.includes(s.id as string)) staleIds.push(s.id as string);
    }
  }

  let streamsClosed = 0;
  if (staleIds.length > 0) {
    const { error: updErr, count } = await sb
      .from("streams")
      .update({
        is_active: false,
        is_public: false,
        ended_at: new Date().toISOString(),
      }, { count: "exact" })
      .in("id", staleIds);
    if (updErr) {
      return jsonResponse(
        { error: "stale_stream_close_failed", detail: safeDetail(updErr.message, "cleanup-streams") },
        500,
      );
    }
    streamsClosed = count ?? staleIds.length;
  }

  const purgeErrors: Array<{ matchId: string; bucket: string; msg: string }>
    = [];

  // ─────────────────────────────────────────────────────────────────
  // 2) Enregistrements anti-triche (match-recordings) — rétention J+1,
  //    sauf si un litige est ouvert sur le match.
  // ─────────────────────────────────────────────────────────────────
  const oneDayAgo = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString();
  // Statuts de litige « actif » (non résolus) — cf. disputes_status_check.
  const OPEN_DISPUTE_STATUS = ["open", "bot_review", "admin_review"];

  // Candidats : captures anti-triche (is_public=false) terminées depuis plus
  // d'un jour et dont un blob est encore référencé.
  const { data: recRows, error: recErr } = await sb
    .from("streams")
    .select("match_id")
    .eq("is_public", false)
    .eq("is_active", false)
    .lt("ended_at", oneDayAgo)
    .or("storage_path.not.is.null,url.not.is.null")
    .limit(500);
  if (recErr) {
    return jsonResponse(
      { error: "recordings_lookup_failed", detail: safeDetail(recErr.message, "cleanup-streams") },
      500,
    );
  }
  const candidateMatchIds = [
    ...new Set((recRows ?? []).map((r) => r.match_id as string)),
  ];

  // Exclure les matchs avec un litige ouvert (on garde la preuve).
  let recordingMatchIds = candidateMatchIds;
  if (candidateMatchIds.length > 0) {
    const { data: openDisputes, error: dispErr } = await sb
      .from("disputes")
      .select("match_id")
      .in("match_id", candidateMatchIds)
      .in("status", OPEN_DISPUTE_STATUS);
    if (dispErr) {
      // Litiges illisibles → on ne purge RIEN : mieux vaut garder une preuve de
      // trop qu'en perdre une. Rejoué au prochain passage.
      console.error("open_disputes query failed:", dispErr.message);
      recordingMatchIds = [];
    } else {
      const blocked = new Set(
        (openDisputes ?? []).map((d) => d.match_id as string),
      );
      recordingMatchIds = candidateMatchIds.filter((id) => !blocked.has(id));
    }
  }
  // La purge vide TOUT le dossier du match : on l'ajourne tant qu'un joueur y a
  // une preuve réclamée encore dans sa rétention (purgée ensuite en 2b).
  if (recordingMatchIds.length > 0) {
    const { data: retained, error: retErr } = await sb
      .from("streams")
      .select("match_id")
      .in("match_id", recordingMatchIds)
      .not("storage_path", "is", null)
      .gt("expires_at", new Date().toISOString());
    if (retErr) {
      console.error("retained_proofs query failed:", retErr.message);
      recordingMatchIds = [];
    } else {
      const keep = new Set((retained ?? []).map((r) => r.match_id as string));
      recordingMatchIds = recordingMatchIds.filter((id) => !keep.has(id));
    }
  }
  recordingMatchIds = recordingMatchIds.slice(0, 50); // batch horaire

  let recordingsDeleted = 0;
  for (const matchId of recordingMatchIds) {
    const r1 = await purgeMatchStorage(sb, "match-recordings", matchId);
    recordingsDeleted += r1.deleted;
    if (r1.error) {
      purgeErrors.push({ matchId, bucket: "match-recordings", msg: r1.error });
    }
    // Échec de suppression → on garde le lien, rejoué au prochain passage.
    if (r1.error) continue;
    // Reset url/storage_path des captures purgées (lien mort sinon). On ne
    // touche qu'aux rows anti-triche déjà terminées depuis > 1j.
    await sb
      .from("streams")
      .update({ url: null, storage_path: null })
      .eq("match_id", matchId)
      .eq("is_public", false)
      .lt("ended_at", oneDayAgo);
  }

  // ─────────────────────────────────────────────────────────────────
  // 2b) Preuves anti-triche uploadées À LA DEMANDE (proof-verify) — purge à
  //     l'échéance de LEUR rétention `expires_at` (~J+30). Ces lignes
  //     `native_recorder` n'ont JAMAIS de `ended_at` (audit 2026-07-07) : la
  //     section 2 (basée sur ended_at) ne les attrapait pas → blob retenu à
  //     vie. On purge OBJET PAR OBJET (via storage_path) car chaque joueur a
  //     sa propre échéance — on ne supprime pas tout le dossier du match, ce
  //     qui effacerait la preuve encore valide d'un co-joueur. Litiges ouverts
  //     exclus.
  // ─────────────────────────────────────────────────────────────────
  const nowIso = new Date().toISOString();
  const { data: expiredRows, error: expErr } = await sb
    .from("streams")
    .select("id, match_id, storage_path")
    .eq("is_public", false)
    .eq("is_active", false)
    .lt("expires_at", nowIso)
    .not("storage_path", "is", null)
    .limit(200);
  if (expErr) {
    console.error("expired_proofs query failed:", expErr.message);
  }

  let expiredProofsDeleted = 0;
  if (expiredRows && expiredRows.length > 0) {
    const expMatchIds = [
      ...new Set(expiredRows.map((r) => r.match_id as string)),
    ];
    const { data: expDisputes, error: expDispErr } = await sb
      .from("disputes")
      .select("match_id")
      .in("match_id", expMatchIds)
      .in("status", OPEN_DISPUTE_STATUS);
    if (expDispErr) {
      console.error("expired_proofs disputes query failed:", expDispErr.message);
    }
    const expBlocked = new Set(
      (expDisputes ?? []).map((d) => d.match_id as string),
    );
    for (const row of expiredRows.slice(0, 50)) {
      // Litiges illisibles → aucune purge ce passage-ci.
      if (expDispErr || expBlocked.has(row.match_id as string)) continue;
      const path = row.storage_path as string;
      // Le fichier doit appartenir au dossier de CE match.
      if (!path.startsWith(`${row.match_id}/`)) {
        console.error("expired_proofs: path outside match folder", row.id);
        continue;
      }
      const { error: rmErr } = await sb.storage
        .from("match-recordings")
        .remove([path]);
      if (rmErr) {
        purgeErrors.push({
          matchId: row.match_id as string,
          bucket: "match-recordings",
          msg: rmErr.message,
        });
        continue;
      }
      expiredProofsDeleted += 1;
      // Lien mort une fois le blob supprimé → on nettoie la row (historique gardé).
      await sb
        .from("streams")
        .update({ url: null, storage_path: null })
        .eq("id", row.id);
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // 3) Preuves utilisateur (match-proofs) et 4) blobs orphelins de
  //    match-recordings : dossiers de matchs terminés depuis plus de 30 jours,
  //    hors litige. On part des DOSSIERS présents (un dossier purgé disparaît),
  //    par lots de 100.
  //    Toute lecture en échec → le dossier est gardé.
  // ─────────────────────────────────────────────────────────────────
  const thirtyDaysAgo = new Date(Date.now() - 30 * 24 * 60 * 60 * 1000)
    .toISOString();

  const sweep = async (bucket: string, keepReferenced: boolean) => {
    let deleted = 0;
    let purged = 0;
    for (let offset = 0; offset < 2000 && purged < 30; offset += 100) {
      const { data: dirs, error: dirErr } = await sb.storage
        .from(bucket)
        .list("", { limit: 100, offset, sortBy: { column: "name", order: "asc" } });
      if (dirErr) {
        console.error(`${bucket} sweep list failed:`, dirErr.message);
        break;
      }
      const ids = (dirs ?? [])
        .filter((d) => d.id === null && /^[0-9a-f-]{36}$/i.test(d.name))
        .map((d) => d.name);
      if (ids.length > 0) {
        const { data: old, error: oldErr } = await sb
          .from("matches")
          .select("id")
          .in("id", ids)
          .in("status", ["completed", "cancelled", "forfeited"])
          .lt("finished_at", thirtyDaysAgo);
        const { data: disp, error: dispErr } = await sb
          .from("disputes")
          .select("match_id")
          .in("match_id", ids)
          .in("status", OPEN_DISPUTE_STATUS);
        const { data: refs, error: refErr } = keepReferenced
          ? await sb
            .from("streams")
            .select("match_id")
            .in("match_id", ids)
            .or("storage_path.not.is.null,url.not.is.null")
          : { data: [], error: null };
        if (oldErr || dispErr || refErr) {
          console.error(`${bucket} sweep lookup failed, nothing purged`);
          break;
        }
        const keep = new Set(
          [...(disp ?? []), ...(refs ?? [])].map((r) => r.match_id as string),
        );
        for (const m of old ?? []) {
          const matchId = m.id as string;
          if (keep.has(matchId) || purged >= 30) continue;
          const r = await purgeMatchStorage(sb, bucket, matchId);
          deleted += r.deleted;
          purged += 1;
          if (r.error) purgeErrors.push({ matchId, bucket, msg: r.error });
        }
      }
      if (!dirs || dirs.length < 100) break;
    }
    return { deleted, purged };
  };

  const proofs = await sweep("match-proofs", false);
  const orphans = await sweep("match-recordings", true);

  return jsonResponse({
    streamsClosed,
    recordingMatchesPurged: recordingMatchIds.length,
    recordingsDeleted,
    expiredProofsDeleted,
    orphanBlobsDeleted: orphans.deleted,
    proofsPurgedMatches: proofs.purged,
    proofsDeleted: proofs.deleted,
    purgeErrors,
  });
});
