// Unified bootstrap for Uppcoder: prepare env, then boot the compiled
// NestJS server. Covers both possible platform start commands
// (`npm start` and `node --watch index.js`) and both Node versions
// (with or without the node:sqlite flag).
const fs = require('fs');
const path = require('path');

process.env.NODE_ENV = process.env.NODE_ENV || 'production';
process.env.AUTH_JWT_SECRET = process.env.AUTH_JWT_SECRET || 'b62ab033c40dd3ea2de99d22d6fc78409d1f489e4ba6d64d708fda9144026ee7';
process.env.OTP_PEPPER = process.env.OTP_PEPPER || 'd48cc72c152beee3722df70d0c4e8a3c';
process.env.TOKEN_SECRET = process.env.TOKEN_SECRET || '5f3fbd82409357bc94c7108b3f112e3d9c513e8ad877f687';
process.env.CORS_ORIGINS = process.env.CORS_ORIGINS || 'https://alaber-pharma-trial.onrender.com,https://novaclear-trial.onrender.com,https://profitguide607-crypto.github.io';
process.env.HOST = process.env.HOST || '0.0.0.0';
process.env.SQLITE_DATABASE_PATH = process.env.SQLITE_DATABASE_PATH || (function(){ try { const d = require('path').join(__dirname, 'data'); require('fs').mkdirSync(d, { recursive: true }); return require('path').join(d, 'alaber.sqlite'); } catch (_) { return '/tmp/alaber.sqlite'; } })();

if (!process.env.POSTGRES_DATABASE_URL && process.env.DATABASE_URL) {
  process.env.POSTGRES_DATABASE_URL = process.env.DATABASE_URL.trim();
}
if (!process.env.POSTGRES_DATABASE_URL) {
  const h = process.env.POSTGRES_HOST, u = process.env.POSTGRES_USER,
        p = process.env.POSTGRES_PASSWORD, d = process.env.POSTGRES_DB;
  if (h && u && d) {
    process.env.POSTGRES_DATABASE_URL =
      'postgres://' + encodeURIComponent(u) + ':' + encodeURIComponent(p || '') +
      '@' + h + ':' + (process.env.POSTGRES_PORT || '5432') + '/' + d;
  }
}
if (!process.env.POSTGRES_DATABASE_URL) {
  try {
    for (const p of [path.join(__dirname, 'db-url.txt'), '/tmp/db-url.txt']) {
      if (fs.existsSync(p)) {
        const v = fs.readFileSync(p, 'utf8').trim();
        if (v.startsWith('postgres')) { process.env.POSTGRES_DATABASE_URL = v; break; }
      }
    }
  } catch (_) {}
}
// One-time first-admin bootstrap: grants the owner full roles on all
// seeded companies. Idempotent by design (script fails softly if an admin
// already exists), so running it at every boot is safe.
process.env.BOOTSTRAP_ADMIN_EMAIL = process.env.BOOTSTRAP_ADMIN_EMAIL || 'owner@alaber.test';
try {
  console.log('[alaber-bootstrap] running one-time admin bootstrap...');
  require('./dist/bootstrap-admin.js');
} catch (_) { /* one-time only: ignored after first success */ }
// Seed functional currency for the pre-seeded companies (no API exists
// for this; catalog product creation hard-requires it). Idempotent.
try {
  const { DatabaseSync } = require('node:sqlite');
  // reuse the running server's DB path resolution
  const dbPath = process.env.SQLITE_DATABASE_PATH;
  if (dbPath && require('fs').existsSync(dbPath)) {
    const raw = new DatabaseSync(dbPath);
    const r = raw.prepare("UPDATE companies SET functional_currency='YER' WHERE is_active=1 AND functional_currency IS NULL").run();
    raw.close();
    if (r.changes > 0) console.log('[alaber-bootstrap] functional currency YER set on ' + r.changes + ' company(ies)');
  }
} catch (e) { console.log('[alaber-bootstrap] currency seed skipped: ' + String(e && e.message).slice(0, 120)); }
console.log('[alaber-bootstrap] database=' + (process.env.POSTGRES_DATABASE_URL ? 'postgres' : 'sqlite-fallback'));

function bootWithFlag() {
  const { spawn } = require('child_process');
  const child = spawn('node', ['--experimental-sqlite', 'dist/main.js'], { stdio: 'inherit', env: process.env });
  child.on('exit', (code) => process.exit(code || 1));
}
try {
  require('./dist/main.js');
} catch (e) {
  const msg = String((e && e.message) || e);
  if (msg.indexOf('node:sqlite') !== -1) { bootWithFlag(); } else { throw e; }
}
