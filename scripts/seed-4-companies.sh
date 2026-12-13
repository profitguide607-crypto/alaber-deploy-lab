#!/usr/bin/env bash
# R95 · seeds 4 isolated SQLite company databases + 4 independent copies.
# Usage: scripts/seed-4-companies.sh [outdir]   (default: .seed/companies)
# Purpose: isolation tests must run against 4 separate company DBs, never one shared file.
set -euo pipefail
OUT="${1:-.seed/companies}"
mkdir -p "$OUT"
SCHEMA="$OUT/_schema.sql"
cat > "$SCHEMA" <<'SQL'
PRAGMA journal_mode=WAL;
CREATE TABLE IF NOT EXISTS companies (id TEXT PRIMARY KEY, name TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS company_scope (company_id TEXT NOT NULL, entity TEXT NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(company_id, entity));
SQL
for n in 1 2 3 4; do
  db="$OUT/company-$n.sqlite"
  rm -f "$db"
  sqlite3 "$db" < "$SCHEMA"
  sqlite3 "$db" "INSERT INTO companies(id,name) VALUES('company-$n','Company $n');"
done
# 4 independent backup copies (one per company) — proves per-company restore, no shared file
mkdir -p "$OUT/backups"
for n in 1 2 3 4; do
  sqlite3 "$OUT/company-$n.sqlite" ".backup '$OUT/backups/company-$n.backup.sqlite'"
done
echo "seed-4-companies: created 4 company DBs + 4 independent copies in $OUT"
for n in 1 2 3 4; do
  printf 'company-%s rows=%s copy_rows=%s\n' "$n" \
    "$(sqlite3 "$OUT/company-$n.sqlite" 'SELECT count(*) FROM companies;')" \
    "$(sqlite3 "$OUT/backups/company-$n.backup.sqlite" 'SELECT count(*) FROM companies;')"
done
