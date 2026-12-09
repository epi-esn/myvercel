import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { config } from './config.js';
import { buildInfo } from './info.js';

const MODE_LABELS = {
  'github-actions': 'Scénario 1 · piloté par GitHub Actions',
  coolify: 'Scénario 2 · piloté par Coolify',
  local: 'Exécution locale (hors CI/CD)',
};

function escapeHtml(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => (
    { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]
  ));
}

function renderPage(info) {
  const rows = [
    ['Version', info.version],
    ['Commit', info.shortCommit],
    ['Branche', info.branch],
    ['Pull request', info.pullRequest ? `#${info.pullRequest}` : '—'],
    ['Image construite le', info.buildDate ?? '—'],
    ['Conteneur', info.hostname],
    ['Démarré le', info.startedAt],
  ];

  return `<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>POC CI/CD · ${escapeHtml(info.shortCommit)}</title>
<style>
  :root { --accent: ${escapeHtml(config.color)}; }
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, sans-serif; background: #f4f5f7; color: #1f2933; }
  header { background: var(--accent); color: #fff; padding: 3rem 1.5rem; text-align: center; }
  header h1 { margin: 0; font-size: clamp(1.8rem, 5vw, 3rem); }
  .mode { display: inline-block; margin-top: 1rem; padding: .35rem .9rem; border-radius: 999px;
          background: rgba(0,0,0,.25); font-weight: 600; }
  main { max-width: 640px; margin: -1.5rem auto 2rem; background: #fff; border-radius: 12px;
         box-shadow: 0 4px 20px rgba(0,0,0,.08); padding: 1.5rem; }
  table { width: 100%; border-collapse: collapse; }
  th, td { text-align: left; padding: .55rem .4rem; border-bottom: 1px solid #e5e7eb; }
  th { color: #616e7c; font-weight: 500; width: 45%; }
  td { font-family: ui-monospace, monospace; }
  footer { text-align: center; color: #7b8794; font-size: .85rem; }
</style>
</head>
<body>
<header>
  <h1>${escapeHtml(config.message)}</h1>
  <div class="mode">${escapeHtml(MODE_LABELS[info.deployedBy] ?? info.deployedBy)}</div>
</header>
<main>
  <table>
    ${rows.map(([k, v]) => `<tr><th>${escapeHtml(k)}</th><td>${escapeHtml(v)}</td></tr>`).join('\n    ')}
  </table>
</main>
<footer>La page se recharge seule quand une nouvelle version est déployée · <a href="/api/info">/api/info</a></footer>
<script>
  const current = ${JSON.stringify(`${info.commit}|${info.startedAt}`)};
  setInterval(async () => {
    try {
      const r = await fetch('/api/info', { cache: 'no-store' });
      const i = await r.json();
      if (i.commit + '|' + i.startedAt !== current) location.reload();
    } catch { /* déploiement en cours : on réessaie */ }
  }, 3000);
</script>
</body>
</html>`;
}

export function createApp(env = process.env) {
  return createServer((req, res) => {
    const { pathname } = new URL(req.url, 'http://localhost');
    const info = buildInfo(env);

    if (pathname === '/healthz') {
      res.writeHead(200, { 'content-type': 'text/plain' });
      return res.end('ok');
    }
    if (pathname === '/api/info') {
      res.writeHead(200, { 'content-type': 'application/json', 'cache-control': 'no-store' });
      return res.end(JSON.stringify({ ...info, message: config.message, color: config.color }));
    }
    if (pathname === '/') {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      return res.end(renderPage(info));
    }
    res.writeHead(404, { 'content-type': 'text/plain' });
    res.end('Not found');
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = Number(process.env.PORT) || 3000;
  const host = process.env.HOST || '0.0.0.0';
  const server = createApp().listen(port, host, () => {
    console.log(`POC CI/CD à l'écoute sur http://${host}:${port}`);
  });
  const shutdown = () => server.close(() => process.exit(0));
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}
