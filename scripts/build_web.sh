#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════════
# ARENA — version web de l'app joueur (iPhone / navigateur)
# ════════════════════════════════════════════════════════════════════
# Compile en release dans build/web puis retire ce que l'app joueur ne
# charge jamais mais que Flutter web téléchargerait au démarrage :
#   - polices d'icônes fluent_ui (console Windows uniquement, ~950 Ko).
# et renomme assets/.env en assets/arena_env.txt (URL « .env » bloquée chez LWS).
#
# Usage : scripts/build_web.sh            (app servie sous /app/)
#         BASE_HREF=/ scripts/build_web.sh  (app à la racine d'un domaine)
# Prérequis : .env de production (servi tel quel : valeurs publiques).
# ════════════════════════════════════════════════════════════════════
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FLUTTER="${FLUTTER:-flutter}"
if ! command -v "$FLUTTER" >/dev/null 2>&1; then
  [[ -f /c/src/flutter/bin/flutter.bat ]] && FLUTTER=/c/src/flutter/bin/flutter.bat
fi

[[ -f .env ]] || { echo ".env manquant (il est servi avec l'app)." >&2; exit 1; }
if grep -qiE 'localhost|127\.0\.0\.1' .env; then
  echo ".env pointe vers une base locale : refus." >&2
  exit 1
fi
# Le .env est PUBLIC sur le web : aucun secret serveur ne doit y figurer.
if grep -vE '^[[:space:]]*#' .env | grep -qiE 'SERVICE_ROLE|sbp_|SECRET|PRIVATE|PASSWORD|_API_KEY|ACCESS_TOKEN'; then
  echo ".env contient une clé secrète : refus (il serait public sur le web)." >&2
  exit 1
fi

restore_generated() { git restore windows/flutter 2>/dev/null || true; }
trap restore_generated EXIT

# MSYS_NO_PATHCONV : Git Bash convertirait « /app/ » en chemin Windows.
MSYS_NO_PATHCONV=1 "$FLUTTER" build web --release --base-href "${BASE_HREF:-/app/}" -t lib/main_user.dart

OUT=build/web
python - "$OUT" <<'PY'
import json, os, sys
out = sys.argv[1]
path = os.path.join(out, "assets", "FontManifest.json")
fonts = json.load(open(path, encoding="utf-8"))
kept, dropped = [], []
for fam in fonts:
    (dropped if fam["family"].startswith("packages/fluent_ui/") else kept).append(fam)
json.dump(kept, open(path, "w", encoding="utf-8"), separators=(",", ":"))
for fam in dropped:
    for f in fam["fonts"]:
        p = os.path.join(out, "assets", f["asset"])
        if os.path.exists(p):
            os.remove(p)
print("Polices retirées :", ", ".join(f["family"] for f in dropped) or "aucune")
# LWS refuse toute URL contenant « .env » (406) : le .env est servi sous un
# autre nom, lu en priorité par bootstrap.dart (_webEnvAsset).
# Seules les valeurs publiques utiles au joueur sont servies (liste blanche) ;
# APP_ENV est forcé à « production ».
PUBLIC_KEYS = {"SUPABASE_URL", "SUPABASE_ANON_KEY", "GOOGLE_WEB_CLIENT_ID",
               "AGORA_APP_ID", "LIVEKIT_URL", "SENTRY_DSN_USER", "SENTRY_DSN"}
env = os.path.join(out, "assets", ".env")
lines = ["APP_ENV=production"]
for line in open(env, encoding="utf-8").read().splitlines():
    key = line.split("=", 1)[0].strip()
    if "=" in line and not line.lstrip().startswith("#") and key in PUBLIC_KEYS:
        lines.append(line)
open(os.path.join(out, "assets", "arena_env.txt"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
os.remove(env)
print("Variables servies :", ", ".join(l.split("=", 1)[0] for l in lines))
PY

echo
echo "Poids compressé (gzip) des fichiers chargés au démarrage :"
for f in main.dart.js canvaskit/canvaskit.wasm canvaskit/chromium/canvaskit.wasm; do
  [[ -f "$OUT/$f" ]] && printf '  %-36s %6s Ko\n' "$f" "$(( $(gzip -c "$OUT/$f" | wc -c) / 1024 ))"
done
# Archive à extraire dans le dossier app/ du site (arena237.com/app) : chemins à « / »
# (spec ZIP), sans canvaskit/ (le moteur est chargé depuis www.gstatic.com)
# ni les fichiers de symboles.
mkdir -p dist
ZIP="dist/arena-web-$(git rev-parse --short HEAD).zip"
python - "$OUT" "$ZIP" <<'PY'
import os, sys, zipfile
out, dest = sys.argv[1], sys.argv[2]
n = 0
with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as z:
    for base, dirs, files in os.walk(out):
        rel = os.path.relpath(base, out).replace(os.sep, "/")
        if rel == "canvaskit" or rel.startswith("canvaskit/"):
            continue
        for f in files:
            if f.endswith(".symbols"):
                continue
            arc = f if rel == "." else f"{rel}/{f}"
            z.write(os.path.join(base, f), arc)
            n += 1
print(f"Archive : {dest} ({n} fichiers, {os.path.getsize(dest)//1024} Ko)")
PY

echo
echo "✔ Version web prête dans $OUT (commit $(git rev-parse --short HEAD))"
