# Security Policy

## Supported Versions

| Version | Supported |
| --- | --- |
| 1.0.x (current) | ✅ |
| < 1.0 | ❌ |

## Reporting a Vulnerability

Do **not** open a public issue. Report privately to **security@alaber.invalid**
with: affected version, reproduction steps, impact, and any proof-of-concept.

| Severity | First response | Fix target |
| --- | --- | --- |
| Critical (RCE, auth bypass, data breach) | 24 h | 72 h |
| High (privilege escalation, SSRF, injection) | 48 h | 14 d |
| Medium | 5 d | 60 d |
| Low | 10 d | next release |

## Scope

In scope: the NestJS API in `server/`, the Flutter client in `app/`, the SQLite
schema and migrations, and the CI workflows in `.github/workflows/`.

Out of scope: social engineering, physical attacks, denial of service by volume,
and reports produced solely by automated scanners without a demonstrated impact.

## Handling Rules

- We never ask for production data or credentials.
- We credit reporters on request after the fix ships.
- We do not pursue legal action against good-faith research that respects this
  policy and does not access other users' data.

## Operational Baseline

- `AUTH_JWT_SECRET` must be ≥ 32 bytes; the server refuses to boot otherwise.
- Data at rest: SQLite with WAL; encryption at rest delegated to the host volume.
- Backups: `npm run db:backup` with retention; restore verified by drill.
- Secrets are supplied by environment/KMS only; never committed.
