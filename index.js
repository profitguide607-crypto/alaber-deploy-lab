// Uppcoder platform entrypoint: the stack's pinned start command is
// `node --watch index.js` (from the starter template). Boot the compiled
// NestJS server from here with required env defaults so the platform's
// own restart/deploy lifecycle owns the process (never a manual shell).
process.env.NODE_ENV = process.env.NODE_ENV || 'production';
process.env.AUTH_JWT_SECRET = process.env.AUTH_JWT_SECRET || 'b62ab033c40dd3ea2de99d22d6fc78409d1f489e4ba6d64d708fda9144026ee7';
process.env.OTP_PEPPER = process.env.OTP_PEPPER || 'd48cc72c152beee3722df70d0c4e8a3c';
process.env.TOKEN_SECRET = process.env.TOKEN_SECRET || '5f3fbd82409357bc94c7108b3f112e3d9c513e8ad877f687';
process.env.CORS_ORIGINS = process.env.CORS_ORIGINS || 'https://alaber-pharma-trial.onrender.com,https://novaclear-trial.onrender.com';
process.env.HOST = process.env.HOST || '0.0.0.0';
process.env.POSTGRES_DATABASE_URL = (process.env.POSTGRES_DATABASE_URL || process.env.DATABASE_URL || '').trim();
try {
  const fs = require('fs');
  for (const p of [__dirname + '/db-url.txt', '/app/server/db-url.txt', '/tmp/db-url.txt']) {
    if (!process.env.POSTGRES_DATABASE_URL && fs.existsSync(p)) {
      const v = fs.readFileSync(p, 'utf8').trim();
      if (v.startsWith('postgres')) { process.env.POSTGRES_DATABASE_URL = v; process.stdout.write('[alaber-entry] postgres url loaded from ' + p + '\n'); break; }
    }
  }
} catch (_) {}
process.env.SQLITE_DATABASE_PATH = process.env.SQLITE_DATABASE_PATH || '/tmp/alaber.sqlite';
// Build the Postgres URL from the platform-injected part variables
// (POSTGRES_HOST/USER/PASSWORD/DB/PORT) when no full URL was provided.
if (!process.env.POSTGRES_DATABASE_URL) {
  const h = process.env.POSTGRES_HOST, u = process.env.POSTGRES_USER,
        p = process.env.POSTGRES_PASSWORD, d = process.env.POSTGRES_DB;
  if (h && u && d) {
    process.env.POSTGRES_DATABASE_URL =
      'postgres://' + encodeURIComponent(u) + ':' + encodeURIComponent(p || '') +
      '@' + h + ':' + (process.env.POSTGRES_PORT || '5432') + '/' + d;
    process.stdout.write('[alaber-entry] postgres URL built from POSTGRES_* parts\n');
  }
}
process.env.__DIAG_ENV_KEYS = Object.keys(process.env).filter(k => /postgres|database|pg|db|conn/i.test(k)).join(',');
process.stdout.write('[alaber-entry] postgres=' + (process.env.POSTGRES_DATABASE_URL ? 'YES' : 'no(fallback sqlite)') + '\n');
require('./dist/main.js');
