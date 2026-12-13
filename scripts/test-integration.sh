#!/usr/bin/env bash
# Runs the Edge Function end-to-end tests against the LOCAL Supabase stack.
# Keys come from `supabase status` and are passed via the environment only (never printed).
set -euo pipefail
cd "$(dirname "$0")/.."
eval "$(supabase status -o env 2>/dev/null | grep -E '^(API_URL|ANON_KEY|SERVICE_ROLE_KEY|MAILPIT_URL|INBUCKET_URL|DB_URL)=' | sed 's/^/export SB_/')"
export IT_API_URL="${SB_API_URL:?local stack not running}"
export IT_ANON_KEY="${SB_ANON_KEY:?}"
export IT_SERVICE_ROLE_KEY="${SB_SERVICE_ROLE_KEY:?}"
export IT_DB_URL="${SB_DB_URL:?}"
export IT_MAILPIT_URL="${SB_MAILPIT_URL:-${SB_INBUCKET_URL:-http://127.0.0.1:54324}}"
cd supabase/functions
exec deno test --allow-env --allow-net=127.0.0.1,localhost --allow-read --allow-sys --no-prompt tests/integration/ "$@"
