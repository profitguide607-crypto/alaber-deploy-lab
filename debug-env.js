// Temporary diagnostics: returns ONLY environment variable NAMES (no values)
// matching database-related patterns, to discover the platform's injected
// connection variable name. Remove after wiring PostgreSQL.
module.exports = function registerDebug(app) {
  app.get('/debug-env-keys', (req, res) => {
    const keys = Object.keys(process.env)
      .filter(k => /postgres|database|pg|db|conn|url/i.test(k))
      .sort();
    res.json({ keys, count: keys.length });
  });
};
