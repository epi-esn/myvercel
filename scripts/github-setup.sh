#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Configuration côté GitHub (dans votre WSL habituel, avec gh authentifié).
#
#   scripts/github-setup.sh vars [UUID] # secrets/variables du job deploy (terminal interactif)
#   scripts/github-setup.sh runner    # affiche la commande d'installation du runner local
#   scripts/github-setup.sh protect   # (option) rend le check "Tests" obligatoire sur main
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)

case "${1:-}" in
  vars)
    # Usage : scripts/github-setup.sh vars [UUID]
    # À lancer dans un vrai terminal (pas via « ! » dans Claude Code) : le jeton est demandé au clavier.
    [[ -t 0 ]] || { echo "❌ Lancez ce script dans un terminal interactif (le jeton est saisi au clavier)"; exit 1; }
    uuid="${2:-}"
    [[ -n "$uuid" ]] || read -rp "UUID de l'application Coolify « scénario 1 » (Docker Image) : " uuid
    read -rp "URL de l'API Coolify vue du runner  [http://127.0.0.1:8000] : " url
    read -rp "URL publique de cette application [http://gha.127.0.0.1.sslip.io] : " app
    read -rsp "Jeton d'API Coolify (non affiché) : " token; echo
    [[ -n "$uuid" && -n "$token" ]] || { echo "❌ UUID et jeton obligatoires"; exit 1; }
    set_var() {   # via l'API : compatible avec les anciennes versions de gh (sans « gh variable »)
      gh api -X PATCH "repos/$REPO/actions/variables/$1" -f name="$1" -f value="$2" >/dev/null 2>&1 \
        || gh api -X POST "repos/$REPO/actions/variables" -f name="$1" -f value="$2" >/dev/null
      echo "   variable $1 = $2"
    }
    set_var COOLIFY_URL      "${url:-http://127.0.0.1:8000}"
    set_var COOLIFY_APP_UUID "$uuid"
    set_var APP_URL          "${app:-http://gha.127.0.0.1.sslip.io}"
    printf '%s' "$token" | gh secret set COOLIFY_TOKEN -R "$REPO"
    echo "   secret   COOLIFY_TOKEN"
    echo "✅ Variables et secret enregistrés sur $REPO"
    ;;

  runner)
    token=$(gh api -X POST "repos/$REPO/actions/runners/registration-token" -q .token)
    echo "Jeton valable 1 heure. Dans la distribution « coolify » :"
    echo ""
    echo "  sudo bash /mnt/wsl/myvercel-poc/infra/runner/install-runner.sh $REPO $token"
    echo ""
    echo "(si /mnt/wsl/myvercel-poc n'existe pas : scripts/share-infra.sh)"
    ;;

  protect)
    # Gratuit sur un dépôt public ; nécessite GitHub Pro sur un dépôt privé personnel.
    gh api -X PUT "repos/$REPO/branches/main/protection" --input - <<'JSON'
{
  "required_status_checks": { "strict": false, "contexts": ["Tests"] },
  "enforce_admins": false,
  "required_pull_request_reviews": null,
  "restrictions": null
}
JSON
    echo "✅ Le check « Tests » est désormais requis pour merger sur main"
    ;;

  *)
    echo "Usage : $0 vars | runner | protect"; exit 1 ;;
esac
