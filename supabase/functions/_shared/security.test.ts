import { assertEquals } from "jsr:@std/assert@1";
import { clientIp, jwtSessionId } from "./security.ts";

function fakeJwt(payload: Record<string, unknown>): string {
  const b64 = (o: unknown) =>
    btoa(JSON.stringify(o)).replace(/\+/g, "-").replace(/\//g, "_")
      .replace(/=+$/, "");
  return `Bearer ${b64({ alg: "HS256" })}.${b64(payload)}.sig`;
}

Deno.test("jwtSessionId : lit le claim session_id", () => {
  const sid = "0b8a3c2e-1111-4222-8333-444455556666";
  assertEquals(jwtSessionId(fakeJwt({ sub: "u", session_id: sid })), sid);
});

Deno.test("jwtSessionId : null si absent, mal formé ou pas un uuid", () => {
  assertEquals(jwtSessionId(fakeJwt({ sub: "u" })), null);
  assertEquals(jwtSessionId(fakeJwt({ session_id: "x' or 1=1" })), null);
  assertEquals(jwtSessionId("Bearer pas.un-jwt"), null);
  assertEquals(jwtSessionId(null), null);
});

Deno.test("clientIp : Cloudflare d'abord, puis 1re entrée XFF", () => {
  const r1 = new Request("https://x", {
    headers: { "cf-connecting-ip": "1.2.3.4", "x-forwarded-for": "9.9.9.9" },
  });
  assertEquals(clientIp(r1), "1.2.3.4");
  const r2 = new Request("https://x", {
    headers: { "x-forwarded-for": "5.6.7.8, 10.0.0.1" },
  });
  assertEquals(clientIp(r2), "5.6.7.8");
  assertEquals(clientIp(new Request("https://x")), null);
});
