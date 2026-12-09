#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# Installe un runner GitHub Actions auto-hébergé dans la distribution "coolify",
# sous un utilisateur dédié "runner", lancé comme service systemd.
# Label : coolify-local (utilisé par le job "deploy" du workflow).
#
# La commande exacte (avec le jeton d'enregistrement) est affichée par
#   scripts/github-setup.sh runner      (dans votre WSL habituel, avec gh)
# puis se lance DANS la distribution "coolify" :
#   sudo bash /mnt/wsl/myvercel-poc/infra/runner/install-runner.sh <owner/repo> <jeton>
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail
REPO=${1:?owner/repo manquant}
TOKEN=${2:?jeton d enregistrement manquant}
DIR=/opt/actions-runner

[[ $EUID -eq 0 ]] || { echo "À lancer en root"; exit 1; }

case "$(uname -m)" in
  x86_64) ARCH=x64 ;;
  aarch64) ARCH=arm64 ;;
  *) echo "Architecture non gérée : $(uname -m)"; exit 1 ;;
esac

id runner >/dev/null 2>&1 || useradd -m -s /bin/bash runner
mkdir -p "$DIR"

if [[ -f "$DIR/.runner" ]]; then
  echo "==> Un runner est déjà configuré : on le remplace"
  (cd "$DIR" && ./svc.sh stop >/dev/null 2>&1 || true; ./svc.sh uninstall >/dev/null 2>&1 || true)
  rm -f "$DIR/.runner" "$DIR/.credentials" "$DIR/.credentials_rsaparams"
fi

if [[ ! -x "$DIR/config.sh" ]]; then
  VERSION=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest \
            | grep -oE '"tag_name": *"v[^"]+"' | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')
  echo "==> Téléchargement du runner v$VERSION ($ARCH)"
  curl -fsSL -o /tmp/runner.tgz \
    "https://github.com/actions/runner/releases/download/v${VERSION}/actions-runner-linux-${ARCH}-${VERSION}.tar.gz"
  tar xzf /tmp/runner.tgz -C "$DIR"
  rm /tmp/runner.tgz
  "$DIR/bin/installdependencies.sh" >/dev/null
fi
chown -R runner:runner "$DIR"

echo "==> Enregistrement auprès de https://github.com/$REPO"
su runner -c "cd $DIR && ./config.sh --unattended --replace \
  --url https://github.com/$REPO --token $TOKEN \
  --name coolify-local-wsl --labels coolify-local"

cd "$DIR"
./svc.sh install runner
./svc.sh start
echo "✅ Runner 'coolify-local-wsl' actif (label : coolify-local)"
