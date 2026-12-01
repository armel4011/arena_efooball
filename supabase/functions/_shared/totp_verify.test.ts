// Second facteur : un code = un succès, trois essais au plus, même en parallèle.
import { assert, assertEquals, assertFalse } from "jsr:@std/assert@1";
import { reserveAttempt, verifySecondFactor } from "./totp_verify.ts";
import { generateSecretBase32, hashBackupCodes } from "./totp.ts";

// deno-lint-ignore no-explicit-any
type Any = any;

const KEY = "ab".repeat(32);

/** Code TOTP courant (RFC 6238, SHA-1, 6 chiffres). */
async function totpNow(secret: string): Promise<string> {
  const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
  const bits = [...secret.replace(/=+$/, "")]
    .map((c) => abc.indexOf(c).toString(2).padStart(5, "0")).join("");
  const raw = new Uint8Array(Math.floor(bits.length / 8))
    .map((_, i) => parseInt(bits.slice(i * 8, i * 8 + 8), 2));
  const msg = new DataView(new ArrayBuffer(8));
  msg.setBigUint64(0, BigInt(Math.floor(Date.now() / 30000)));
  const key = await crypto.subtle.importKey(
    "raw",
    raw,
    { name: "HMAC", hash: "SHA-1" },
    false,
    ["sign"],
  );
  const h = new DataView(await crypto.subtle.sign("HMAC", key, msg.buffer));
  const n = h.getUint32(h.getUint8(19) & 15) & 0x7fffffff;
  return String(n % 1e6).padStart(6, "0");
}

/** Base en mémoire : compteur d'essais + ligne profil, mêmes règles que le SQL. */
function fakeDb(row: Any) {
  let count = 0;
  let locked = false;
  return {
    row,
    rpc(name: string) {
      if (name === "totp_check_lock") {
        return Promise.resolve({ data: { locked, retry_after_seconds: 1 } });
      }
      if (name === "totp_record_success") {
        count = 0;
        locked = false;
        return Promise.resolve({});
      }
      count++;
      let until: string | null = null;
      if (count >= 3) {
        count = 0;
        locked = true;
        until = "2099-01-01T00:00:00Z";
      }
      return Promise.resolve({
        data: { locked_until: until, attempts_remaining: 3 - count },
      });
    },
    from() {
      let patch: Any = {};
      let match = true;
      const q: Any = {
        update(p: Any) {
          patch = p;
          return q;
        },
        eq: () => q,
        or(f: string) {
          const v = Number(f.split(".lt.")[1]);
          match = row.last_totp_step == null || row.last_totp_step < v;
          return q;
        },
        filter(_c: string, _o: string, v: string) {
          match = JSON.stringify(row.backup_codes) === v;
          return q;
        },
        select() {
          if (match) Object.assign(row, patch);
          return Promise.resolve({ data: match ? [{ id: row.id }] : [] });
        },
      };
      return q;
    },
  };
}

Deno.test("rafale parallèle : 3 essais au plus", async () => {
  const db = fakeDb({ id: "u" });
  const all = await Promise.all(
    Array.from({ length: 10 }, () => reserveAttempt(db, "u")),
  );
  assert(all.filter((r) => "attempt" in r).length <= 3);
});

Deno.test("un code TOTP ne sert qu'une fois", async () => {
  const secret = generateSecretBase32();
  const db = fakeDb({ id: "u", totp_secret: secret, last_totp_step: null });
  const code = await totpNow(secret);
  const first = await verifySecondFactor(db, { ...db.row }, code, KEY);
  const again = await verifySecondFactor(db, { ...db.row, last_totp_step: null }, code, KEY);
  assert(first.ok);
  assertFalse(again.ok);
});

Deno.test("un code de secours ne sert qu'une fois, même en parallèle", async () => {
  const hashes = await hashBackupCodes(["ABCD-2345", "EFGH-6789"], KEY);
  const db = fakeDb({ id: "u", backup_codes: hashes });
  const snap = { id: "u", totp_secret: null, backup_codes: hashes };
  const res = await Promise.all([
    verifySecondFactor(db, { ...snap }, "ABCD-2345", KEY),
    verifySecondFactor(db, { ...snap }, "ABCD-2345", KEY),
  ]);
  assertEquals(res.filter((r) => r.ok).length, 1);
  assertEquals(db.row.backup_codes.length, 1);
});
