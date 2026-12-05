#!/usr/bin/env bash
# Uji lengkap: migrasi + seed + uji SQL, lalu uji API melalui PostgREST.
# Membutuhkan Postgres lokal di port 5499 dan biner PostgREST (lihat README bagian Pengujian).
set -euo pipefail
cd "$(dirname "$0")/../.."
PGRST_BIN=${PGRST_BIN:-/home/claude/pgrest/postgrest}
PGRST_CONF=${PGRST_CONF:-/home/claude/pgrest/pgrst.conf}
pkill -f "postgrest .*pgrst.conf" 2>/dev/null || true
sleep 1
echo "== Uji SQL =="
bash tools/test/run_db_test.sh 2>&1 | grep -E "NOTICE|ERROR|GAGAL" || true
echo "== Uji API =="
nohup "$PGRST_BIN" "$PGRST_CONF" > /tmp/pgrst.log 2>&1 &
sleep 2
node tools/test/api_test.mjs
