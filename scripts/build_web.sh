#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════════
# ARENA — version web de l'app joueur (iPhone / navigateur)
# ════════════════════════════════════════════════════════════════════
# Compile en release dans build/web puis retire ce que l'app joueur ne
# charge jamais mais que Flutter web téléchargerait au démarrage :
#   - polices d'icônes fluent_ui (console Windows uniquement, ~950 Ko).
#
# Usage : scripts/build_web.sh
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
if grep -vE '^[[:space:]]*#' .env | grep -qiE 'SERVICE_ROLE|sbp_|SECRET'; then
  echo ".env contient une clé secrète : refus (il serait public sur le web)." >&2
  exit 1
fi

restore_generated() { git restore windows/flutter 2>/dev/null || true; }
trap restore_generated EXIT

"$FLUTTER" build web --release -t lib/main_user.dart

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
PY

echo
echo "Poids compressé (gzip) des fichiers chargés au démarrage :"
for f in main.dart.js canvaskit/canvaskit.wasm canvaskit/chromium/canvaskit.wasm; do
  [[ -f "$OUT/$f" ]] && printf '  %-36s %6s Ko\n' "$f" "$(( $(gzip -c "$OUT/$f" | wc -c) / 1024 ))"
done
echo
echo "✔ Version web prête dans $OUT (commit $(git rev-parse --short HEAD))"
