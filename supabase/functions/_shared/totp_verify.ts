// Vérification d'un second facteur, commune aux Edge Functions TOTP.
//
// Deux garanties, même sous requêtes parallèles :
//   * l'essai est compté AVANT la vérification → 3 essais au plus par verrou ;
//   * code et backup code sont consommés par compare-and-swap → un seul succès.

import { consumeBackupCodeHashed, verifyTotpStep } from "./totp.ts";
import {
  checkTotpLock,
  lockedBody,
  recordTotpFailure,
  recordTotpSuccess,
  type TotpLockState,
} from "./totp_rate_limit.ts";
import { isSixDigitCode } from "./auth_guards.ts";

// deno-lint-ignore no-explicit-any
type ServiceClient = any;

export interface FactorProfile {
  id: string;
  totp_secret: string | null;
  last_totp_step?: number | string | null;
  backup_codes?: unknown;
}

export type FactorResult =
  | { ok: true; method: "totp" | "backup"; step?: number; remaining?: string[] }
  | { ok: false; status: number; body: Record<string, unknown> };

/** Réserve un essai. `null` = refusé (verrou actif). */
export async function reserveAttempt(
  service: ServiceClient,
  userId: string,
): Promise<{ attempt: TotpLockState } | { refused: TotpLockState }> {
  const before = await checkTotpLock(service, userId);
  if (before.locked) return { refused: before };
  const attempt = await recordTotpFailure(service, userId);
  // L'essai qui déclenche le verrou est le 3e : il est encore vérifié. Ceux
  // arrivés après, en parallèle, voient le verrou et sont refusés.
  if (!attempt.locked) {
    const after = await checkTotpLock(service, userId);
    if (after.locked) return { refused: after };
  }
  return { attempt };
}

function failed(attempt: TotpLockState): FactorResult {
  return attempt.locked
    ? { ok: false, status: 429, body: lockedBody(attempt) }
    : {
      ok: false,
      status: 401,
      body: {
        error: "invalid_code",
        attempts_remaining: attempt.attemptsRemaining,
      },
    };
}

export async function verifySecondFactor(
  service: ServiceClient,
  profile: FactorProfile,
  code: string,
  hmacKey: string,
): Promise<FactorResult> {
  const slot = await reserveAttempt(service, profile.id);
  if ("refused" in slot) {
    return { ok: false, status: 429, body: lockedBody(slot.refused) };
  }

  if (isSixDigitCode(code)) {
    const step = await verifyTotpStep({
      secretBase32: profile.totp_secret ?? "",
      code,
    });
    if (step === null) return failed(slot.attempt);
    const value = Number(step);
    const { data, error } = await service
      .from("profiles")
      .update({ last_totp_step: value })
      .eq("id", profile.id)
      .or(`last_totp_step.is.null,last_totp_step.lt.${value}`)
      .select("id");
    if (error) {
      return { ok: false, status: 500, body: { error: "totp_step_persist_failed" } };
    }
    // Aucune ligne : code déjà utilisé (rejeu ou requête parallèle).
    if (!data || data.length === 0) return failed(slot.attempt);
    await recordTotpSuccess(service, profile.id);
    return { ok: true, method: "totp", step: value };
  }

  const stored = Array.isArray(profile.backup_codes)
    ? profile.backup_codes as string[]
    : [];
  const result = await consumeBackupCodeHashed(stored, code, hmacKey);
  if (!result.matched) return failed(slot.attempt);
  const { data, error } = await service
    .from("profiles")
    .update({ backup_codes: result.remaining })
    .eq("id", profile.id)
    .filter("backup_codes", "eq", JSON.stringify(stored))
    .select("id");
  if (error) {
    return { ok: false, status: 500, body: { error: "backup_consume_failed" } };
  }
  if (!data || data.length === 0) return failed(slot.attempt);
  await recordTotpSuccess(service, profile.id);
  return { ok: true, method: "backup", remaining: result.remaining };
}
