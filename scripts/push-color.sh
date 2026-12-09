#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Démo « un push = une nouvelle couleur en prod » sur les deux scénarios.
#
#   scripts/push-color.sh                       # couleur suivante de la palette
#   scripts/push-color.sh "#dc2626"             # couleur imposée
#   scripts/push-color.sh "#dc2626" "Mon texte" # couleur + message
#
# Pousse sur main, puis chronomètre l'arrivée du commit sur chaque site.
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")/.."

PALETTE=("#2563eb" "#dc2626" "#16a34a" "#9333ea" "#ea580c" "#0891b2" "#db2777" "#ca8a04")
SITES=("gha|http://gha.127.0.0.1.sslip.io|scénario 1 · GitHub Actions"
       "coolify|http://coolify.127.0.0.1.sslip.io|scénario 2 · Coolify")
TIMEOUT=${TIMEOUT:-600}

git switch -q main && git pull -q --ff-only

current=$(grep -oE 'color: *"#[0-9a-fA-F]{6}"' src/config.js | grep -oE '#[0-9a-fA-F]{6}' || true)
if [[ -n "${1:-}" ]]; then
  color="$1"
else   # couleur suivante dans la palette
  color=${PALETTE[0]}
  for i in "${!PALETTE[@]}"; do
    [[ "${PALETTE[$i],,}" == "${current,,}" ]] && color=${PALETTE[$(( (i + 1) % ${#PALETTE[@]} ))]}
  done
fi
[[ "$color" =~ ^#[0-9a-fA-F]{6}$ ]] || { echo "❌ Couleur invalide : $color (format #RRGGBB)"; exit 1; }
message="${2:-Déployé à $(date +%H:%M:%S)}"

swatch() { local h=${1#\#}; printf '\e[48;2;%d;%d;%dm      \e[0m' 0x${h:0:2} 0x${h:2:2} 0x${h:4:2}; }

echo "🎨 $(swatch "${current:-#000000}") ${current:-?}  →  $(swatch "$color") $color   « $message »"
scripts/demo.sh push "$message" "$color" >/dev/null
sha=$(git rev-parse --short HEAD)
echo "🚀 Commit $sha poussé sur main — ouvrez :"
for s in "${SITES[@]}"; do IFS='|' read -r _ url label <<<"$s"; echo "     $url   ($label)"; done
echo

start=$(date +%s)
declare -A done_at=()
while (( ${#done_at[@]} < ${#SITES[@]} )); do
  now=$(( $(date +%s) - start ))
  (( now > TIMEOUT )) && { echo; echo "⏱️  Délai dépassé (${TIMEOUT}s) — voir Actions / Deployment Logs"; exit 1; }
  line=""
  for s in "${SITES[@]}"; do
    IFS='|' read -r key url _ <<<"$s"
    live=""
    if [[ -z "${done_at[$key]:-}" ]]; then
      live=$(curl -s -m 3 "$url/api/info" | grep -oE '"shortCommit":"[0-9a-f]+"' | cut -d'"' -f4 || true)
      [[ "$live" == "$sha" ]] && done_at[$key]=$now
    fi
    if [[ -n "${done_at[$key]:-}" ]]; then
      line+="  $key ✅ $(swatch "$color") en ligne en ${done_at[$key]}s   "
    else
      line+="  $key ⏳ ${live:-…}                     "
    fi
  done
  printf '\r⏱️  %3ss %s' "$now" "$line"
  sleep 3
done
echo; echo
echo "✅ Les deux scénarios servent $sha en $color"
