// Production bootstrap: SQLite is the only active database engine.
// No credentials, users, roles, company data, or business records are seeded here.
const path = require('node:path');

process.env.NODE_ENV = process.env.NODE_ENV || 'production';
process.env.CORS_ORIGINS = process.env.CORS_ORIGINS || 'https://alaber-pharma-trial.onrender.com,https://novaclear-trial.onrender.com,https://profitguide607-crypto.github.io';
process.env.HOST = process.env.HOST || '0.0.0.0';

// Resolve to the service data directory by default. In production this must
// be backed by the platform's persistent disk; never fall back to /tmp.
const configuredDatabasePath = process.env.SQLITE_DATABASE_PATH || path.join(__dirname, 'data', 'alaber.sqlite');
process.env.SQLITE_DATABASE_PATH = path.resolve(configuredDatabasePath);

function bootWithFlag() {
  const { spawn } = require('node:child_process');
  const child = spawn(process.execPath, ['--experimental-sqlite', 'dist/main.js'], { stdio: 'inherit', env: process.env });
  child.on('exit', (code) => process.exit(code === null ? 1 : code));
}

try {
  require('./dist/main.js');
} catch (error) {
  const message = String((error && error.message) || error);
  if (message.includes('node:sqlite')) bootWithFlag();
  else throw error;
}
