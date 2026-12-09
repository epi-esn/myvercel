import { readFileSync } from 'node:fs';
import os from 'node:os';

const pkg = JSON.parse(readFileSync(new URL('../package.json', import.meta.url), 'utf8'));
const startedAt = new Date().toISOString();

export function isValidColor(value) {
  return typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value);
}

function readBuildDate(env) {
  if (env.BUILD_DATE) return env.BUILD_DATE;
  try {
    // Écrit par le Dockerfile au moment du build
    return readFileSync(new URL('../build-date.txt', import.meta.url), 'utf8').trim();
  } catch {
    return null;
  }
}

// Construit les métadonnées affichées par l'application.
// Scénario 1 (GitHub Actions) : GIT_SHA, GIT_BRANCH, DEPLOYED_BY sont passés en build-args.
// Scénario 2 (Coolify)        : Coolify fournit SOURCE_COMMIT, COOLIFY_BRANCH,
//                               COOLIFY_CONTAINER_NAME (suffixé -pr-<n> pour les previews).
export function buildInfo(env = process.env) {
  const commit = env.GIT_SHA || env.SOURCE_COMMIT || 'dev';
  const containerName = env.COOLIFY_CONTAINER_NAME || '';
  const prFromContainer = containerName.match(/-pr-(\d+)/)?.[1];
  const runsOnCoolify = Boolean(containerName || env.COOLIFY_FQDN || env.COOLIFY_URL || env.SOURCE_COMMIT);

  return {
    version: pkg.version,
    commit,
    shortCommit: commit.slice(0, 7),
    branch: env.GIT_BRANCH || env.COOLIFY_BRANCH || 'local',
    pullRequest: env.PR_NUMBER || prFromContainer || null,
    deployedBy: env.DEPLOYED_BY || (runsOnCoolify ? 'coolify' : 'local'),
    buildDate: readBuildDate(env),
    hostname: os.hostname(),
    startedAt,
  };
}
