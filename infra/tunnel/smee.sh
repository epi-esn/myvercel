#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Relais de webhooks smee.io (sans compte) : GitHub → smee.io → Coolify local.
# Le client se connecte en HTTPS sortant (port 443), ce qui passe les pare-feux
# d'entreprise qui bloquent cloudflared (port 7844).
#
# DANS la distribution "coolify" :
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh start   # démarre et affiche l'URL
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh url     # réaffiche l'URL
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh logs    # suit les webhooks relayés
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh stop
#
# L'URL du canal est conservée dans /root/.myvercel-smee-url : elle reste la même
# d'un démarrage à l'autre (à mettre une seule fois dans la GitHub App).
# Le conteneur redémarre avec Docker (restart unless-stopped).
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
NAME=coolify-smee
URL_FILE=/root/.myvercel-smee-url
TARGET="${SMEE_TARGET:-http://127.0.0.1:8000/webhooks/source/github/events}"

[[ $EUID -eq 0 ]] || { echo "Lancez avec sudo"; exit 1; }

channel_url() {
  if [[ ! -s "$URL_FILE" ]]; then
    # https://smee.io/new redirige vers un nouveau canal https://smee.io/<id>
    local url
    url=$(curl -fsSL -o /dev/null -w '%{url_effective}' https://smee.io/new)
    [[ "$url" =~ ^https://smee\.io/[A-Za-z0-9]+$ ]] || { echo "❌ Canal smee non obtenu ($url)" >&2; exit 1; }
    echo "$url" > "$URL_FILE"
  fi
  cat "$URL_FILE"
}

case "${1:-start}" in
  start)
    docker rm -f coolify-tunnel >/dev/null 2>&1 || true   # ancien tunnel cloudflared
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    url=$(channel_url)
    docker run -d --name "$NAME" --network host --restart unless-stopped \
      node:24-alpine npx -y smee-client --url "$url" --target "$TARGET" >/dev/null
    for _ in $(seq 1 60); do
      docker logs "$NAME" 2>&1 | grep -qi 'connected' && break
      sleep 1
    done
    if ! docker logs "$NAME" 2>&1 | grep -qi 'connected'; then
      echo "❌ Client smee non connecté. Dernières lignes :"
      docker logs "$NAME" 2>&1 | tail -15; exit 1
    fi
    echo "✅ Relais smee actif"
    echo "   Webhook URL (GitHub App) : $url"
    echo "   Relayé vers              : $TARGET"
    ;;
  url)
    channel_url
    ;;
  logs)
    docker logs -f "$NAME"
    ;;
  stop)
    docker rm -f "$NAME" >/dev/null && echo "Relais arrêté"
    ;;
  *)
    echo "Usage : start | url | logs | stop"; exit 1
    ;;
esac
