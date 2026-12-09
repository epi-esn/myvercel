import { test } from 'node:test';
import assert from 'node:assert/strict';
import { config } from '../src/config.js';
import { buildInfo, isValidColor } from '../src/info.js';
import { createApp } from '../src/server.js';

test('config : la couleur est un hexadécimal #RRGGBB', () => {
  assert.ok(isValidColor(config.color), `couleur invalide : ${config.color}`);
});

test('config : le message est renseigné et court', () => {
  assert.ok(config.message.trim().length > 0, 'message vide');
  assert.ok(config.message.length <= 80, 'message trop long (80 caractères max)');
});

test('buildInfo : scénario GitHub Actions (build-args)', () => {
  const info = buildInfo({ GIT_SHA: 'abcdef1234567', GIT_BRANCH: 'main', DEPLOYED_BY: 'github-actions' });
  assert.equal(info.shortCommit, 'abcdef1');
  assert.equal(info.branch, 'main');
  assert.equal(info.deployedBy, 'github-actions');
});

test('buildInfo : scénario Coolify (variables injectées), preview de PR', () => {
  const info = buildInfo({
    SOURCE_COMMIT: '1234567890',
    COOLIFY_BRANCH: 'feature/x',
    COOLIFY_CONTAINER_NAME: 'k8s9x2-pr-12',
  });
  assert.equal(info.commit, '1234567890');
  assert.equal(info.branch, 'feature/x');
  assert.equal(info.pullRequest, '12');
  assert.equal(info.deployedBy, 'coolify');
});

test('buildInfo : exécution locale', () => {
  const info = buildInfo({});
  assert.equal(info.deployedBy, 'local');
  assert.equal(info.commit, 'dev');
});

test('serveur : /healthz, /api/info, / et 404', async (t) => {
  const server = createApp({ GIT_SHA: 'cafebabe00', DEPLOYED_BY: 'github-actions' }).listen(0, '127.0.0.1');
  t.after(() => server.close());
  await new Promise((r) => server.once('listening', r));
  const base = `http://127.0.0.1:${server.address().port}`;

  assert.equal((await fetch(`${base}/healthz`)).status, 200);

  const info = await (await fetch(`${base}/api/info`)).json();
  assert.equal(info.commit, 'cafebabe00');
  assert.equal(info.color, config.color);

  const html = await (await fetch(`${base}/`)).text();
  assert.match(html, /Scénario 1/);

  assert.equal((await fetch(`${base}/nope`)).status, 404);
});
