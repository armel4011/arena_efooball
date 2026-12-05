import { assertEquals } from "jsr:@std/assert@1";
import { allowedOrigins, corsOriginFor } from "./cors.ts";

Deno.test("allowedOrigins : défaut = domaines ARENA", () => {
  assertEquals(allowedOrigins(""), [
    "https://arena237.com",
    "https://www.arena237.com",
  ]);
});

Deno.test("allowedOrigins : liste du secret, nettoyée, entrées invalides ignorées", () => {
  assertEquals(
    allowedOrigins(
      " http://localhost:8080/ , pas-une-origine, https://a.test ",
    ),
    ["http://localhost:8080", "https://a.test"],
  );
});

Deno.test("corsOriginFor : renvoie l'origine autorisée, sinon la première", () => {
  const allowed = ["https://arena237.com", "https://www.arena237.com"];
  assertEquals(
    corsOriginFor("https://www.arena237.com", allowed),
    "https://www.arena237.com",
  );
  assertEquals(corsOriginFor("https://evil.example", allowed), allowed[0]);
  assertEquals(corsOriginFor(null, allowed), allowed[0]);
});
