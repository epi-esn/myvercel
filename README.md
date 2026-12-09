# POC CI/CD : GitHub Actions vs Coolify

Démonstrateur **100 % local** (Windows + WSL2 + Docker) de deux façons de gérer la CI/CD
d'une même application conteneurisée :

| | Scénario 1 : **piloté par GitHub** | Scénario 2 : **piloté par Coolify** |
|---|---|---|
| Qui orchestre ? | GitHub Actions (`.github/workflows/ci-cd.yml`) | Coolify, notifié par webhook (GitHub App) |
| Où sont lancés les tests ? | Runner GitHub (job `Tests`) | Pendant le build Docker (étape `test` du `Dockerfile`) |
| Qui construit l'image ? | GitHub Actions, publiée sur GHCR | Coolify, à partir du dépôt Git |
| Qui déploie ? | Le runner local appelle l'**API Coolify** | Coolify, automatiquement |
| URL de l'application | http://gha.127.0.0.1.sslip.io | http://coolify.127.0.0.1.sslip.io |
| Pull request | Check bloquant (✅/❌) dans la PR | **Environnement de preview** `http://<n° PR>.coolify.127.0.0.1.sslip.io` |

L'application (Node, sans dépendance) affiche un **message** et une **couleur** (`src/config.js`),
ainsi que le commit, la branche, la PR, la date de build et **le scénario qui l'a déployée**.
La page se recharge d'elle-même quand une nouvelle version est en ligne.

```
                      ┌──────────────── GitHub ────────────────┐
   git push / PR ───▶ │  dépôt  ──▶ Actions (tests, build) ──▶ GHCR
                      │    │                 │ job deploy      │
                      └────┼─────────────────┼─────────────────┘
          webhook (relais  │                 │ runner auto-hébergé
          smee.io)         ▼                 ▼ (API Coolify)
   ┌─────────────── WSL « coolify » : Docker Engine + Coolify ─────────────┐
   │  App « scénario 2 » : clone + build + deploy (+ previews de PR)       │
   │  App « scénario 1 » : pull ghcr.io/…:sha-xxxxxxx + deploy             │
   │  Traefik (80) ──▶ *.127.0.0.1.sslip.io                                │
   └───────────────────────────────────────────────────────────────────────┘
```

## Contenu

```
src/            application (server.js, info.js, config.js ← à modifier en démo)
test/           tests (node:test) : une couleur invalide fait échouer la CI
Dockerfile      build multi-étapes ; l'étape "test" bloque l'image si un test échoue
.github/workflows/ci-cd.yml   scénario 1
infra/wsl/      création de la distribution WSL et installation de Coolify
infra/tunnel/   relais smee.io (webhooks GitHub → Coolify local) ; tunnel.sh = variante Cloudflare
infra/runner/   runner GitHub Actions auto-hébergé
scripts/        share-infra.sh, github-setup.sh, demo.sh
```

Tester l'application seule : `npm test && npm start` → http://127.0.0.1:3000

---

## Installation (une seule fois, ~45 min)

> **Deux environnements WSL** sont en jeu :
> - **votre WSL habituel** (ce dépôt, `gh`, Docker Desktop) ;
> - **la distribution `coolify`** (Docker Engine + Coolify + runner), qu'on ouvre avec `wsl -d coolify`.
>
> On passe les scripts de l'un à l'autre via `/mnt/wsl`, un dossier partagé entre les distributions.

### 0. Dépôt GitHub

Un dépôt **public** est conseillé : l'image GHCR peut alors être publique et la protection de branche
est gratuite. Le runner local reste protégé, car il n'exécute que le job `deploy` sur `main`, jamais le code d'une PR.

```bash
gh repo create <nom-du-depot> --public --source . --push
```

Le premier workflow construit et publie l'image. Son job `deploy` restera en attente tant qu'aucun runner
n'est installé : on peut l'annuler.

### 1. Distribution WSL dédiée (PowerShell Windows)

```powershell
powershell -ExecutionPolicy Bypass -File .\infra\wsl\01-create-distro.ps1
```

Puis, dans **Docker Desktop › Settings › Resources › WSL integration**, **désactivez** l'intégration pour `coolify`.
Le proxy de Coolify a besoin des ports **80, 443 et 8080**, et l'UI du port 8000. Toutes les distributions WSL
partagent le même réseau : arrêtez tout conteneur Docker Desktop qui les publie
(`docker ps --format '{{.Names}} {{.Ports}}' | grep -E ':(80|443|8000|8080)->'`).

### 2. Coolify

```bash
scripts/share-infra.sh                                          # WSL habituel
```
```bash
wsl -d coolify                                                  # Terminal Windows
sudo bash /mnt/wsl/myvercel-poc/infra/wsl/02-install-coolify.sh
```

Au premier passage, le script peut activer systemd et vous demander `wsl --terminate coolify`, puis une nouvelle exécution.

Ensuite, sur **http://127.0.0.1:8000** (pas `localhost` : sous Windows il se résout en IPv6 `::1`, que WSL ne relaie pas) :
1. Créez le compte administrateur. Dans l'assistant de démarrage, choisissez **This machine** ; vous pouvez
   créer le premier projet (renommez-le `poc-cicd`) ou passer l'étape.
2. **Servers › localhost**, onglet **General** : **Wildcard domain** = `http://127.0.0.1.sslip.io`, puis **Save**.
   Onglet **Proxy** : **Start Proxy**. Le statut du serveur doit passer de *Attention required* au vert ;
   http://test.127.0.0.1.sslip.io affiche alors la page « Site not available » de Coolify.
3. **Settings** : activez l'**API**. Puis **Keys & Tokens** (menu de gauche) **› API tokens** : créez un jeton
   avec les droits `read`, `write` et `deploy`, et notez-le (il n'est affiché qu'une fois).

### 3. Relais de webhooks et GitHub App (pour le scénario 2)

GitHub doit pouvoir notifier le Coolify local. Le relais **smee.io** (gratuit, sans compte) s'en charge :
GitHub poste sur `https://smee.io/<canal>`, et un client lancé dans « coolify » récupère les événements
en HTTPS sortant (port 443) puis les transmet à Coolify. Rien n'est exposé, et ça passe les pare-feux
d'entreprise (contrairement à `cloudflared`, qui a besoin du port 7844).

```bash
sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh start   # dans « coolify »
# → Webhook URL (GitHub App) : https://smee.io/xxxxxxxx   (fixe, conservée entre deux démarrages)
```

1. Dans Coolify, **Integrations** (ou **Sources** selon la version) **› + Add › GitHub App** :
   - *Webhook Endpoint* : laissez la valeur proposée (`http://127.0.0.1:8000` ou l'IP du serveur) ;
   - cochez *Preview deployments* ;
   - **Register now**, puis **Create GitHub App** sur GitHub.
   - ⚠️ GitHub vous renvoie vers Coolify sur votre **IP publique** (`http://<ip>:8000/webhooks/source/github/redirect?code=…`),
     injoignable : dans la barre d'adresse, remplacez seulement l'IP par `127.0.0.1` et validez (le `code`
     expire au bout d'une heure environ). Installez ensuite l'App sur votre dépôt uniquement.
2. Sur GitHub, https://github.com/settings/apps › **Edit** (votre app), onglet **General**, section **Webhook** :
   **Active** coché, *Webhook URL* = l'URL smee, puis **Save changes**. Ce n'est pas la page
   *Installed GitHub Apps › Configure*, qui ne gère que l'accès aux dépôts.
3. Vérification : `sudo bash /mnt/wsl/myvercel-poc/infra/tunnel/smee.sh logs` affiche chaque webhook
   relayé, avec le code de réponse de Coolify. La page `https://smee.io/<canal>` les montre aussi.

### 4. Application « scénario 2 » (Coolify pilote)

**Projects › + Add** (`poc-cicd`) › **production** › **+ New › Private Repository (with GitHub App)** :

| Champ | Valeur |
|---|---|
| Écran | Champ | Valeur |
|---|---|---|
| Création | Repository / Branch | votre dépôt / `main` |
| Création | Build Pack / Port | **Dockerfile** / `3000` |
| General | Domains | `http://coolify.127.0.0.1.sslip.io` (puis **Save**) |
| Environment Variables | `DEPLOYED_BY` | `coolify` |
| Advanced › Build & deploy | Source commit availability | *Runtime only* (valeur par défaut, suffit) |
| Advanced › Build & deploy | Auto deploy | *Deploy on push (webhooks)* (valeur par défaut) |
| Preview Deployments | activer | ✅ (modèle d'URL par défaut : `{{pr_id}}.{{domain}}`) |

Puis **Deploy**. Vérification : http://coolify.127.0.0.1.sslip.io/api/info renvoie `"deployedBy":"coolify"`.

### 5. Application « scénario 1 » (GitHub pilote, Coolify exécute)

Dans le même projet : **+ New › Docker Image**.

| Champ | Valeur |
|---|---|
| Image | `ghcr.io/<utilisateur>/<depot>:latest` (en minuscules) |
| Ports Exposes | `3000` (⚠️ Coolify propose **80** pour une Docker Image) |
| Domains | `http://gha.127.0.0.1.sslip.io`, avec le port **3000** dans la colonne de port du domaine |

Puis **Save** et **Deploy** (un domaine ou un port modifié après coup exige un **Redeploy**).
Si le port reste à 80, Coolify injecte `PORT=80` : l'application écoute sur 80 et Traefik ne la trouve pas (503).

Notez l'**UUID** de l'application : fin de l'URL de sa page (`…/application/<uuid>`), ou suffixe du nom de
la ressource dans la liste du projet (`docker-image-<uuid>`).

Accès à l'image :
- **dépôt public** : sur GitHub, **Packages › votre image › Package settings**, passez la visibilité en **Public** ;
- **dépôt privé** : dans « coolify », lancez `sudo docker login ghcr.io -u <utilisateur>` avec un PAT `read:packages`.

### 6. Runner local et secrets (WSL habituel)

```bash
scripts/github-setup.sh vars <uuid>   # COOLIFY_URL, COOLIFY_APP_UUID, APP_URL, COOLIFY_TOKEN (terminal interactif)
scripts/github-setup.sh runner        # affiche la commande sudo à lancer dans « coolify »
scripts/github-setup.sh protect       # optionnel : le check « Tests » devient obligatoire
```

Vérification : **Settings › Actions › Runners** doit afficher `coolify-local-wsl` en *Idle*.
Relancez ensuite le workflow : `gh workflow run ci-cd.yml`. Un job `deploy` mis en file **avant**
l'enregistrement des variables échoue (variables vides) : il suffit de relancer le workflow.

Le job appelle l'API de Coolify 4.7 : `PATCH /api/v1/applications/<uuid>` (champ `docker_registry_image_tag`)
puis `POST /api/v1/deploy?uuid=<uuid>` (l'ancien `GET` renvoie 405).

---

## Déroulé de la démo (~15 min)

Ouvrez côte à côte : http://gha.127.0.0.1.sslip.io, http://coolify.127.0.0.1.sslip.io,
l'onglet **Actions** du dépôt et le menu **Deployment Logs** (à gauche) de l'application « scénario 2 » dans Coolify.

| # | Action | Ce qu'on montre |
|---|---|---|
| 1 | — | Les deux applications affichent le même commit et un badge de scénario différent. |
| 2 | `scripts/demo.sh push "Mise en prod directe" "#16a34a"` | Un même push déclenche deux chaînes différentes. Côté **GitHub** : 3 jobs visibles (`Tests` › `Build image` › `Déploiement`), avec un smoke test final. Côté **Coolify** : clone, build et deploy, tout dans ses logs. Les deux pages passent au vert d'elles-mêmes. |
| 3 | `scripts/demo.sh pr "Nouvelle bannière" "#9333ea"` | Dans la PR : les checks GitHub, puis le **commentaire de Coolify** avec l'URL de preview `http://<n°>.coolify.127.0.0.1.sslip.io`. La prod ne bouge pas. |
| 4 | Merger la PR | La preview est supprimée et les deux prods sont mises à jour. |
| 5 | `scripts/demo.sh break` | **GitHub** : le check `Tests` est rouge (bloquant si `protect`). **Coolify** : le build de la preview échoue (étape `test` du Dockerfile). Dans les deux cas, rien n'est déployé. |
| 6 | Retour arrière | **Coolify** : bouton **Rollback** sur un déploiement précédent. **GitHub** : relancer un ancien run du workflow (*Re-run jobs*), ce qui redéploie l'image `sha-xxxxxxx` correspondante. |

`scripts/demo.sh reset` remet le dépôt local sur `main`.

**Variante visuelle de l'étape 2** : `scripts/push-color.sh` pousse sur `main` avec la couleur suivante d'une palette
(ou `scripts/push-color.sh "#dc2626" "Mon texte"`), puis chronomètre en direct l'arrivée du commit sur chaque site.

## Ce que la comparaison fait ressortir

| Critère | Piloté par GitHub | Piloté par Coolify |
|---|---|---|
| Définition du pipeline | Versionnée dans le dépôt (YAML), revue en PR | Paramétrée dans l'UI Coolify |
| Étapes et contrôles | Libres : tests, lint, scan, approbations (*environments*) | Limitées au build Docker |
| Retour dans la PR | Checks natifs, bloquants | Commentaire et statut de déploiement |
| Environnements de preview | À construire soi-même | Natifs, en un clic |
| Artefact | Image versionnée et réutilisable (GHCR) | Image construite et stockée localement par Coolify |
| Secrets | Secrets GitHub et jeton Coolify | Restent dans Coolify |
| Connectivité | Sortante seulement (runner → GitHub) | Entrante : webhook (relais smee.io ici) |
| Dépendance | GitHub (minutes Actions, runners) | Instance Coolify |
| Simplicité | Plus de pièces à assembler | Très rapide à mettre en place |

## Dépannage

- **Coolify ne réagit pas à un push** : vérifiez que le relais tourne (`smee.sh logs` dans « coolify ») et
  que la *Webhook URL* de la GitHub App est bien l'URL smee. Dans **GitHub App › Advanced › Recent Deliveries**,
  on peut rejouer un webhook (*Redeliver*).
- **Variante Cloudflare** (réseau sans filtrage du port 7844) : `tunnel.sh start` expose toute l'UI Coolify
  via `https://xxxx.trycloudflare.com` ; webhook = `<url>/webhooks/source/github/events`. Cette URL change à
  chaque démarrage.
- **`*.127.0.0.1.sslip.io` ne résout pas** : certains DNS d'entreprise bloquent les réponses en 127.0.0.1.
  Ajoutez alors les noms dans `C:\Windows\System32\drivers\etc\hosts`, et dans `/etc/hosts` de « coolify » pour le runner.
- **Le job deploy reste « Waiting for a runner »** : vérifiez avec `systemctl status 'actions.runner.*'` dans « coolify ».
- **`unauthorized` au pull de l'image** : voir l'étape 5, sur la visibilité du package ou le `docker login`.
- **Coolify injoignable après un redémarrage de Windows** : ouvrez une fois `wsl -d coolify` pour démarrer la distribution.
- **`/mnt/wsl/myvercel-poc` absent** : ce dossier est effacé à l'arrêt de WSL. Relancez `scripts/share-infra.sh`.

## Nettoyage

```powershell
wsl --unregister coolify
```
Supprimez aussi sur GitHub : le runner (*Settings › Actions › Runners*), la GitHub App
(*Developer settings*) et le package GHCR.
