#!/usr/bin/env bash
# Verifies that every policy hash in supabase/seed.sql matches the draft file it names.
set -euo pipefail
cd "$(dirname "$0")/.."
fail=0
check() {
  local type="$1" file="$2"
  local want; want=$(sha256sum "$file" | cut -d' ' -f1)
  if ! grep -E "\('$type', *'[^']+', *'$want'" supabase/seed.sql >/dev/null; then
    echo "MISMATCH: $type seed hash does not match $file ($want)"; fail=1
  else
    echo "ok: $type matches $file"
  fi
}
check TERMS docs/legal/TERMS_DRAFT.md
check PRIVACY docs/legal/PRIVACY_DRAFT.md
exit $fail
