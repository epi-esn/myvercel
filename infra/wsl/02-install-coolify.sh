#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Installe Coolify (et Docker Engine) dans la distribution WSL "coolify".
# À lancer en root DANS la distribution "coolify" (après scripts/share-infra.sh) :
#
#   sudo bash /mnt/wsl/myvercel-poc/infra/wsl/02-install-coolify.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "À lancer avec sudo"; exit 1; }
export DEBIAN_FRONTEND=noninteractive

# 1. systemd est requis (service ssh, Docker, runner GitHub)
if [[ "$(ps -p 1 -o comm=)" != "systemd" ]]; then
  echo "==> Activation de systemd dans /etc/wsl.conf"
  cat >/etc/wsl.conf <<'EOF'
[boot]
systemd=true
EOF
  echo "⚠️  Redémarrez la distribution puis relancez ce script :"
  echo "     (PowerShell) wsl --terminate coolify"
  exit 1
fi

# 2. On refuse le Docker de Docker Desktop : Coolify doit gérer son propre moteur
if command -v docker >/dev/null && docker info 2>/dev/null | grep -q "Docker Desktop"; then
  echo "❌ Cette distribution utilise le Docker de Docker Desktop."
  echo "   Désactivez 'WSL integration' pour 'coolify' dans Docker Desktop, puis :"
  echo "     (PowerShell) wsl --terminate coolify"
  exit 1
fi

# 3. Ports nécessaires : 80/443 (proxy Traefik de Coolify), 8000 (UI), 6001/6002 (temps réel)
apt-get update -qq
apt-get install -y -qq curl openssh-server iproute2 >/dev/null
busy=$(ss -ltnH | awk '{print $4}' | grep -E ':(80|443|8000|6001|6002)$' || true)
if [[ -n "$busy" ]] && ! docker ps 2>/dev/null | grep -q coolify; then
  echo "❌ Ports déjà utilisés : $busy"
  echo "   (un conteneur Docker Desktop sur le port 80 ? arrêtez-le)"
  exit 1
fi

# 4. SSH : Coolify pilote le serveur "localhost" en SSH
systemctl enable --now ssh

# 5. Installation officielle de Coolify (installe aussi Docker Engine)
echo "==> Installation de Coolify (quelques minutes)"
curl -fsSL https://cdn.coollabs.io/coolify/install.sh | bash

# 6. L'utilisateur par défaut de la distribution peut utiliser docker sans sudo
default_user=$(getent passwd 1000 | cut -d: -f1 || true)
[[ -n "$default_user" ]] && usermod -aG docker "$default_user"

echo ""
echo "✅ Coolify est installé : ouvrez http://127.0.0.1:8000 (depuis Windows)"
echo "   et créez le compte administrateur."
