#!/usr/bin/env bash
# ════════════════════════════════════════════════════════════════════
# ARENA — release Android de l'app joueur (APK publiés sur le site)
# ════════════════════════════════════════════════════════════════════
# Produit en une fois, depuis un arbre propre :
#   dist/release-<BUILD>/arena-android-universel.apk  (versionCode BUILD)
#   dist/release-<BUILD>/arena-android-ancien.apk     (32 bits, BUILD + 1000)
#   dist/release-<BUILD>/arena-android-moderne.apk    (64 bits, BUILD + 2000)
#   dist/release-<BUILD>/SHA256SUMS.txt
# puis affiche ce qu'il faut saisir dans l'écran super-admin « Mise à jour ».
#
# Numéros de build : BUILD entre 4001 et 4999. Flutter ajoute 1000 × l'ABI
# aux APK par architecture ; l'app compare « versionCode % 1000 » et
# télécharge la variante de même millier que la sienne. Sortir de cette
# plage casserait les deux.
#
# Usage : scripts/release_android.sh <BUILD>      (ex. 4071)
# Prérequis : android/key.properties (vraie clé), .env de production.
# ════════════════════════════════════════════════════════════════════
set -euo pipefail

BUILD="${1:-}"
if ! [[ "$BUILD" =~ ^[0-9]+$ ]] || (( BUILD < 4001 || BUILD > 4999 )); then
  echo "Usage : $0 <BUILD>  (entier entre 4001 et 4999)" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FLUTTER="${FLUTTER:-flutter}"
if ! command -v "$FLUTTER" >/dev/null 2>&1; then
  # Git Bash ne marque pas les .bat comme exécutables : tester l'existence.
  [[ -f /c/src/flutter/bin/flutter.bat ]] && FLUTTER=/c/src/flutter/bin/flutter.bat
fi
if ! command -v "$FLUTTER" >/dev/null 2>&1 && [[ ! -f "$FLUTTER" ]]; then
  echo "Flutter introuvable : ajoute-le au PATH ou lance avec FLUTTER=/chemin/vers/flutter." >&2
  exit 1
fi

[[ -f android/key.properties ]] || { echo "android/key.properties manquant : la release serait signée avec la clé de debug." >&2; exit 1; }
[[ -f .env ]] || { echo ".env manquant (il est embarqué dans l'APK)." >&2; exit 1; }
if grep -qiE 'localhost|127\.0\.0\.1' .env; then
  echo ".env pointe vers une base locale : refus." >&2
  exit 1
fi
# Le .env est embarqué dans l'APK (donc extractible) : aucun secret serveur.
if grep -vE '^[[:space:]]*#' .env | grep -qiE 'SERVICE_ROLE|sbp_|SECRET|PRIVATE|PASSWORD|_API_KEY|ACCESS_TOKEN'; then
  echo ".env contient une clé secrète : refus (elle serait extractible de l'APK)." >&2
  exit 1
fi
git restore windows/flutter 2>/dev/null || true
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
  echo "Arbre git modifié : committe ou range tes changements avant une release." >&2
  exit 1
fi

VERSION="$(grep -E '^version:' pubspec.yaml | sed -E 's/version:[[:space:]]*([^+]+).*/\1/')"
COMMIT="$(git rev-parse --short HEAD)"
OUT="dist/release-$BUILD"
APKS=build/app/outputs/flutter-apk
mkdir -p "$OUT"

restore_generated() { git restore windows/flutter 2>/dev/null || true; }
trap restore_generated EXIT

echo "▶ Version $VERSION, build $BUILD, commit $COMMIT"

echo "▶ APK universel"
"$FLUTTER" build apk --release --flavor user -t lib/main_user.dart --build-number "$BUILD"
cp "$APKS/app-user-release.apk" "$OUT/arena-android-universel.apk"

echo "▶ APK par architecture"
"$FLUTTER" build apk --release --split-per-abi --flavor user -t lib/main_user.dart --build-number "$BUILD"
cp "$APKS/app-armeabi-v7a-user-release.apk" "$OUT/arena-android-ancien.apk"
cp "$APKS/app-arm64-v8a-user-release.apk" "$OUT/arena-android-moderne.apk"

# Contrôle des versionCode quand aapt est disponible.
AAPT="$(ls -d "${ANDROID_HOME:-${LOCALAPPDATA:-}/Android/Sdk}"/build-tools/*/aapt* 2>/dev/null | grep -E 'aapt(\.exe)?$' | tail -1 || true)"
if [[ -n "$AAPT" ]]; then
  check_code() {
    local f="$1" want="$2" got
    got="$("$AAPT" dump badging "$f" | sed -nE "s/.*versionCode='([0-9]+)'.*/\1/p" | head -1)"
    [[ "$got" == "$want" ]] || { echo "versionCode inattendu pour $f : $got (attendu $want)" >&2; exit 1; }
  }
  check_code "$OUT/arena-android-universel.apk" "$BUILD"
  check_code "$OUT/arena-android-ancien.apk" "$((BUILD + 1000))"
  check_code "$OUT/arena-android-moderne.apk" "$((BUILD + 2000))"
  echo "▶ versionCode vérifiés"
else
  echo "⚠ aapt introuvable : versionCode non vérifiés."
fi

(cd "$OUT" && sha256sum arena-android-*.apk > SHA256SUMS.txt)
# sha256sum sous Windows écrit « <hash> *<fichier> » (mode binaire).
sha() { grep -E " \*?$1\$" "$OUT/SHA256SUMS.txt" | cut -d' ' -f1; }

cat <<EOF

✔ APK prêts dans $OUT (commit $COMMIT)

1. Mettre en ligne les 3 fichiers dans downloads/ du site (mêmes noms).
2. Écran super-admin « Mise à jour » :
   Version publiée          : $VERSION
   Build (versionCode)      : $BUILD
   URL de l'APK             : https://arena237.com/downloads/arena-android-universel.apk
   Empreinte universel      : $(sha arena-android-universel.apk)
   Empreinte moderne 64 bits: $(sha arena-android-moderne.apk)
   Empreinte ancien 32 bits : $(sha arena-android-ancien.apk)
3. Vérifier un téléchargement depuis le site avant d'enregistrer.
EOF
