#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Configuration côté GitHub (dans votre WSL habituel, avec gh authentifié).
#
#   scripts/github-setup.sh vars      # secrets/variables utilisés par le job deploy
#   scripts/github-setup.sh runner    # affiche la commande d'installation du runner local
#   scripts/github-setup.sh protect   # (option) rend le check "Tests" obligatoire sur main
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)

case "${1:-}" in
  vars)
    read -rp "URL de l'API Coolify vue du runner  [http://127.0.0.1:8000] : " url
    read -rp "UUID de l'application Coolify « scénario 1 » (Docker Image) : " uuid
    read -rp "URL publique de cette application [http://gha.127.0.0.1.sslip.io] : " app
    read -rsp "Jeton d'API Coolify (non affiché) : " token; echo
    gh variable set COOLIFY_URL      -R "$REPO" -b "${url:-http://127.0.0.1:8000}"
    gh variable set COOLIFY_APP_UUID -R "$REPO" -b "$uuid"
    gh variable set APP_URL          -R "$REPO" -b "${app:-http://gha.127.0.0.1.sslip.io}"
    gh secret   set COOLIFY_TOKEN    -R "$REPO" -b "$token"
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
