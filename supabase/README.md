# supabase/

Local Supabase project for someone. (PRD §4, §5). Commit everything here except local CLI state
(`.temp/`, `.branches/`), `functions/.env` and `functions/node_modules/`.

| Path | Purpose |
|---|---|
| `config.jsonc` | Local stack config: email confirmations on, TOTP MFA on, tables not auto-exposed |
| `migrations/` | Schema, RLS, grants, RPCs. Applied by `supabase start` / `supabase db reset` |
| `seed.sql` | Local-only seed: DRAFT policy versions (hash-checked by `scripts/check-policy-hashes.sh`) |
| `tests/database/` | pgTAP suites; `tests/helpers/setup.psql` provides synthetic users and role switching |
| `functions/` | Edge Functions (Deno/TS) and the `_shared` module; `tests/` holds unit and local E2E tests |

Local only. Hosted projects need founder approval and founder-owned accounts (D-013). The service-role
key is never copied into apps, browser code or this repository.
