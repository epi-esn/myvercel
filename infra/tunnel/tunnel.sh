#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Tunnel Cloudflare "quick tunnel" (sans compte) vers l'UI Coolify, pour que
# GitHub puisse livrer ses webhooks au Coolify local (scénario 2).
#
# DANS la distribution "coolify" :
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/tunnel.sh start   # démarre et affiche l'URL
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/tunnel.sh url     # réaffiche l'URL
#   sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/tunnel.sh stop
#
# ⚠️  L'URL *.trycloudflare.com change à chaque démarrage : il faut alors mettre
#     à jour l'URL du webhook de la GitHub App (voir README, « Dépannage »).
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
NAME=coolify-tunnel

get_url() {
  docker logs "$NAME" 2>&1 | grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' | tail -1
}

case "${1:-start}" in
  start)
    docker rm -f "$NAME" >/dev/null 2>&1 || true
    docker run -d --name "$NAME" --network host \
      cloudflare/cloudflared:latest tunnel --no-autoupdate --protocol "${TUNNEL_PROTOCOL:-http2}" \
      --url http://127.0.0.1:8000 >/dev/null
    # http2 (TCP 443) passe les pare-feux d'entreprise, contrairement à QUIC (UDP 7844).
    # L'URL apparaît avant que le tunnel soit connecté : on attend "Registered tunnel connection".
    for _ in $(seq 1 45); do
      url=$(get_url || true)
      [[ -n "$url" ]] && docker logs "$NAME" 2>&1 | grep -q 'Registered tunnel connection' && break
      sleep 1
    done
    [[ -n "${url:-}" ]] || { echo "❌ Pas d'URL obtenue : docker logs $NAME"; exit 1; }
    docker logs "$NAME" 2>&1 | grep -q 'Registered tunnel connection' || {
      echo "❌ URL obtenue ($url) mais tunnel non connecté. Dernières lignes :"
      docker logs "$NAME" 2>&1 | tail -15; exit 1; }
    echo "✅ Tunnel actif"
    echo "   URL publique de Coolify : $url"
    echo "   Webhook GitHub App      : $url/webhooks/source/github/events"
    ;;
  url)
    get_url
    ;;
  stop)
    docker rm -f "$NAME" >/dev/null && echo "Tunnel arrêté"
    ;;
  *)
    echo "Usage : start | url | stop"; exit 1
    ;;
esac
