#!/usr/bin/env bash
# Copie les scripts d'infra dans /mnt/wsl (dossier partagé entre toutes les
# distributions WSL) pour pouvoir les lancer depuis la distribution "coolify".
# /mnt/wsl est effacé à l'arrêt de WSL : relancez ce script si besoin.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=/mnt/wsl/myvercel-poc
rm -rf "$DEST" && mkdir -p "$DEST"
cp -r infra "$DEST/"
echo "✅ Scripts copiés dans $DEST/infra"
echo "   Ouvrez la distribution :  wsl -d coolify   (PowerShell ou Terminal Windows)"
