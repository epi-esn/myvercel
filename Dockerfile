# syntax=docker/dockerfile:1

# Utilisé tel quel par les DEUX scénarios :
#  - scénario 1 : construit par GitHub Actions, poussé sur GHCR, puis tiré par Coolify
#  - scénario 2 : construit directement par Coolify à partir du dépôt Git

FROM node:24-alpine AS base
WORKDIR /app
COPY package.json ./

# --- Étape de tests : si un test échoue, le build échoue (donc aussi côté Coolify) ---
FROM base AS test
COPY src ./src
COPY test ./test
RUN npm test && touch /tmp/tests-passed

# --- Image finale ---
FROM base AS runtime
# Force BuildKit à exécuter l'étape "test" avant de produire l'image
COPY --from=test /tmp/tests-passed /tmp/tests-passed
COPY src ./src

# Métadonnées de build
#  - scénario 1 : passées en --build-arg par le workflow GitHub
#  - scénario 2 : SOURCE_COMMIT / COOLIFY_BRANCH fournis par Coolify
ARG GIT_SHA=""
ARG GIT_BRANCH=""
ARG PR_NUMBER=""
ARG DEPLOYED_BY=""
ARG SOURCE_COMMIT=""
ARG COOLIFY_BRANCH=""
ENV GIT_SHA=$GIT_SHA \
    GIT_BRANCH=$GIT_BRANCH \
    PR_NUMBER=$PR_NUMBER \
    DEPLOYED_BY=$DEPLOYED_BY \
    SOURCE_COMMIT=$SOURCE_COMMIT \
    COOLIFY_BRANCH=$COOLIFY_BRANCH \
    NODE_ENV=production \
    PORT=3000
RUN date -u +%Y-%m-%dT%H:%M:%SZ > build-date.txt

USER node
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=3s --retries=3 \
  CMD wget -qO- "http://127.0.0.1:${PORT:-3000}/healthz" || exit 1
CMD ["node", "src/server.js"]
