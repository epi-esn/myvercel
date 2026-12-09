#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Raccourcis pour la démo (dans votre WSL habituel, avec gh authentifié).
#
#   scripts/demo.sh push  "Nouveau message" "#16a34a"   # commit direct sur main
#   scripts/demo.sh pr    "Message en PR"   "#9333ea"   # branche + pull request
#   scripts/demo.sh break                               # PR qui casse les tests
#   scripts/demo.sh reset                               # revient sur main à jour
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")/.."

set_config() { # $1 = message, $2 = couleur
  MESSAGE="$1" COLOR="$2" node -e '
    const fs = require("fs");
    const f = "src/config.js";
    let s = fs.readFileSync(f, "utf8");
    s = s.replace(/message: .*,/, "message: " + JSON.stringify(process.env.MESSAGE) + ",");
    s = s.replace(/color: .*,/,   "color: "   + JSON.stringify(process.env.COLOR)   + ",");
    fs.writeFileSync(f, s);'
  git diff --stat
}

new_branch() {
  git switch main -q && git pull -q --ff-only
  git switch -c "demo/$1-$(date +%H%M%S)"
}

case "${1:-}" in
  push)
    git switch main -q && git pull -q --ff-only
    set_config "${2:?message}" "${3:?couleur #RRGGBB}"
    git commit -qam "démo : ${2}"
    git push -q
    echo "✅ Poussé sur main. À observer :"
    echo "   - GitHub : onglet Actions (scénario 1)"
    echo "   - Coolify : menu « Deployment Logs » de l'application « scénario 2 »"
    ;;
  pr)
    new_branch pr
    set_config "${2:?message}" "${3:?couleur #RRGGBB}"
    git commit -qam "démo : ${2}"
    git push -qu origin HEAD
    gh pr create --fill --title "Démo : ${2}"
    git switch -q main
    ;;
  break)
    new_branch casse
    set_config "Cette PR casse les tests" "rouge"
    git commit -qam "démo : couleur invalide (doit échouer)"
    git push -qu origin HEAD
    gh pr create --fill --title "Démo : PR qui casse les tests"
    git switch -q main
    ;;
  reset)
    git switch -q main && git pull -q --ff-only && echo "✅ main à jour"
    ;;
  *)
    sed -n '3,9p' "$0"; exit 1 ;;
esac
