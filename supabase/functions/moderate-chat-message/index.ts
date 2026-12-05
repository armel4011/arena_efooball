// =============================================================================
// ARENA — Edge Function : moderate-chat-message
// =============================================================================
// Invoquée par trigger Postgres AFTER INSERT sur `chat_messages`. Cherche
// les `banned_words` dans le contenu, et si match :
//   1. Marque le row `is_moderated=true` + `moderated_reason="banned_word:..."`
//      + remplace les mots interdits par "***" de même longueur.
//   2. Log un `anti_cheat_events` (type='chat_abuse') si severity ≥ 2
//      — la modération chat alimente le compteur d'abus utilisé par le
//      super-admin (cf. RPC admin_filter_users dans [[admin-broadcast]]).
//
// Auth : pas de JWT (verify_jwt=false). Re-check du `WEBHOOK_SECRET`
// pour empêcher qu'un curl anonyme déclenche la fonction.
//
// Inputs : payload Database Webhook standard `{type, table, schema,
// record, old_record}` — on s'attend uniquement à `INSERT chat_messages`.
// On ne fait confiance qu'à `record.id` : le contenu et surtout `sender_id`
// (qui alimente le compteur d'abus 3-strikes) sont RE-LUS depuis la DB, pas
// pris dans le payload — un webhook forgé ne peut donc pas piéger un tiers.
// =============================================================================

import { ALLOWED_ORIGIN, serveWithCors } from "../_shared/cors.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.108.2";
import { timingSafeEqual } from "../_shared/timing.ts";
import { safeDetail } from "../_shared/errors.ts";
import { type BannedWord, scanMessage } from "./logic.ts";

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

interface ChatMessageRecord {
  id: string;
  channel_id: string;
  sender_id: string | null;
  content: string;
  type: string;
  is_moderated: boolean;
  created_at: string;
}

interface WebhookPayload {
  type: "INSERT" | "UPDATE" | "DELETE";
  table: string;
  schema: string;
  record: ChatMessageRecord;
  old_record: unknown;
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

  let payload: WebhookPayload;
  try {
    payload = await req.json();
  } catch (_) {
    return jsonResponse({ error: "bad_json" }, 400);
  }

  if (payload.type !== "INSERT" || payload.table !== "chat_messages") {
    return jsonResponse({ ignored: true });
  }

  // Durcissement audit 2026-07-18 (P3) : on ne fait confiance qu'à l'`id` du
  // payload. `sender_id` / `content` / `type` / `is_moderated` sont RE-LUS
  // depuis la DB via service-role. Ainsi un webhook forgé (si le WEBHOOK_SECRET
  // fuitait) ne peut PAS modérer un message tiers ni — surtout — logger un
  // anti_cheat_events (qui alimente le compteur 3-strikes/ban) contre un
  // `profile_id` arbitraire : le sender_id provient de la ligne réelle.
  const recordId = payload.record?.id;
  if (!recordId) {
    return jsonResponse({ ignored: true });
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ error: "server_misconfigured" }, 500);
  }
  const sb = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // Source de vérité = la ligne réelle, jamais le payload du webhook.
  const { data: msg, error: fetchErr } = await sb
    .from("chat_messages")
    .select("id, channel_id, sender_id, content, type, is_moderated")
    .eq("id", recordId)
    .maybeSingle();
  if (fetchErr) {
    return jsonResponse(
      { error: "message_lookup_failed", detail: safeDetail(fetchErr.message, "moderate-chat-message") },
      500,
    );
  }
  if (!msg || !msg.content || msg.is_moderated) {
    // Introuvable (supprimé entre-temps) / vide / déjà modéré → no-op idempotent.
    return jsonResponse({ ignored: true });
  }
  if (msg.type !== "text") {
    // Seul le texte passe par la liste de mots. Les messages 'system'
    // viennent du backend (résultats matchs, etc.) et 'image' n'a pas
    // de payload texte à filtrer.
    return jsonResponse({ skipped: "non_text" });
  }

  // On charge tous les banned_words. V1 = quelques dizaines max ;
  // si on dépasse 1000 il faudra passer à une lookup indexée trigram
  // côté Postgres ou un Bloom filter en mémoire.
  const { data: bannedRows, error: bannedErr } = await sb
    .from("banned_words")
    .select("word, language, severity, category");
  if (bannedErr) {
    return jsonResponse(
      { error: "banned_words_lookup_failed", detail: safeDetail(bannedErr.message, "moderate-chat-message") },
      500,
    );
  }
  const banned: BannedWord[] = bannedRows ?? [];
  if (banned.length === 0) {
    return jsonResponse({ skipped: "empty_dictionary" });
  }

  const scan = scanMessage(msg.content, banned);
  if (scan === null) {
    return jsonResponse({ clean: true });
  }
  const { maxSeverity, offendingWords, redacted, reason } = scan;

  // UPDATE message — `is_moderated` true pour que l'UI puisse afficher
  // un badge "modéré" et éviter la re-modération en boucle si on
  // ré-insert (cf. guard plus haut).
  const { error: updateErr } = await sb
    .from("chat_messages")
    .update({
      content: redacted,
      is_moderated: true,
      moderated_at: new Date().toISOString(),
      moderated_reason: reason,
    })
    .eq("id", msg.id);
  if (updateErr) {
    return jsonResponse(
      { error: "moderation_update_failed", detail: safeDetail(updateErr.message, "moderate-chat-message") },
      500,
    );
  }

  // anti_cheat_events seulement si severity ≥ 2 — sinon on noierait
  // le super-admin sous des "merde" et autres jurons mineurs.
  if (maxSeverity >= 2 && msg.sender_id) {
    const { error: aceErr } = await sb.from("anti_cheat_events").insert({
      profile_id: msg.sender_id,
      type: "chat_abuse",
      severity: maxSeverity,
      data: {
        message_id: msg.id,
        channel_id: msg.channel_id,
        words: offendingWords,
        original_excerpt: msg.content.slice(0, 200),
      },
    });
    if (aceErr) {
      console.error("anti_cheat_events insert failed:", aceErr.message);
    }
  }

  return jsonResponse({
    moderated: true,
    matchedWords: offendingWords,
    maxSeverity,
  });
});
