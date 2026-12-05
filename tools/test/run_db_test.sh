#!/usr/bin/env bash
# Menjalankan ulang migrasi + seed + uji alur di Postgres lokal (port 5499).
set -euo pipefail
cd "$(dirname "$0")/../.."
P="psql -h /tmp -p 5499 -U postgres -q -v ON_ERROR_STOP=1"
$P -c "drop database if exists goasn" -c "drop role if exists anon" -c "drop role if exists authenticated" -c "drop role if exists service_role" >/dev/null 2>&1 || true
$P -c "drop database if exists goasn" >/dev/null
for r in anon authenticated service_role authenticator; do $P -c "drop role if exists $r" >/dev/null 2>&1 || true; done
$P -c "create database goasn"
$P -d goasn -f tools/test/auth_stub.sql
for f in supabase/migrations/20261204000001_schema.sql supabase/migrations/20261204000002_functions.sql supabase/migrations/20261204000003_rls_and_config.sql; do
  $P -d goasn -f "$f"
done
$P -d goasn -f supabase/seed.sql
$P -d goasn -f tools/test/flow_test.sql
