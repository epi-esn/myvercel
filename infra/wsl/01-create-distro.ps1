# ─────────────────────────────────────────────────────────────────────────────
# À lancer dans PowerShell (Windows), PAS dans WSL.
# Crée une distribution WSL dédiée "coolify" (Ubuntu 24.04), séparée de celle
# où tourne Docker Desktop, pour y installer Docker Engine + Coolify.
#
#   powershell -ExecutionPolicy Bypass -File .\infra\wsl\01-create-distro.ps1
# ─────────────────────────────────────────────────────────────────────────────
param(
  [string]$Name = "coolify",
  [string]$Distro = "Ubuntu-24.04"
)

$ErrorActionPreference = "Stop"

Write-Host "==> Mise à jour de WSL (nécessaire pour l'option --name)"
wsl --update

$existing = (wsl --list --quiet) -replace "`0", "" | Where-Object { $_.Trim() -eq $Name }
if ($existing) {
  Write-Host "La distribution '$Name' existe déjà : rien à faire."
} else {
  Write-Host "==> Installation de $Distro sous le nom '$Name'"
  wsl --install $Distro --name $Name --no-launch
  Write-Host "==> Premier lancement : créez l'utilisateur Linux demandé, puis tapez 'exit'"
  wsl -d $Name
}

Write-Host ""
Write-Host "IMPORTANT : dans Docker Desktop > Settings > Resources > WSL integration,"
Write-Host "            vérifiez que l'intégration est DÉSACTIVÉE pour '$Name'."
Write-Host "            (Coolify a besoin de son propre Docker Engine dans cette distribution.)"
Write-Host ""
Write-Host "Étapes suivantes :"
Write-Host "  1. dans votre WSL habituel, à la racine du projet : scripts/share-infra.sh"
Write-Host "  2. puis : wsl -d $Name"
Write-Host "            sudo bash /mnt/wsl/myvercel-poc/infra/wsl/02-install-coolify.sh"
