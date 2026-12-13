#!/usr/bin/env bash
# Builds the admin app against the LOCAL Supabase stack and runs the browser smoke test.
# Requires: `supabase start` (serves Edge Functions with supabase/functions/.env), Playwright + Chromium.
set -euo pipefail
cd "$(dirname "$0")/.."
eval "$(supabase status -o env 2>/dev/null | grep -E '^(API_URL|ANON_KEY|MAILPIT_URL|INBUCKET_URL|DB_URL)=' | sed 's/^/export SB_/')"
export IT_API_URL="${SB_API_URL:?local stack not running}"
export IT_ANON_KEY="${SB_ANON_KEY:?}"
export IT_DB_URL="${SB_DB_URL:?}"
export IT_MAILPIT_URL="${SB_MAILPIT_URL:-${SB_INBUCKET_URL:-http://127.0.0.1:54324}}"
(cd apps/admin && VITE_APP_ENV=local VITE_SUPABASE_URL="$IT_API_URL" VITE_SUPABASE_ANON_KEY="$IT_ANON_KEY" npx vite build --logLevel error)
(cd apps/admin && npx vite preview --host 127.0.0.1 --port 4173 --strictPort >/dev/null 2>&1) &
PREVIEW=$!
trap 'kill $PREVIEW 2>/dev/null || true' EXIT
for _ in $(seq 1 40); do curl -sf http://127.0.0.1:4173 >/dev/null && break; sleep 0.25; done
node apps/admin/tests/e2e/admin-smoke.mjs
