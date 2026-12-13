# someone.

**Everyone deserves to be heard.** No swiping. No dating. No judgment. Just someone who listens.

A marketplace connecting adults in India with verified, trained human listeners for private,
paid one-to-one audio conversations. Not a dating, therapy, medical or emergency service.

## Status
**Phase 1 (application foundation) complete locally, awaiting founder review.** Phase 0 approved
2026-12-13. Nothing deployed; ₹0 spent. See [`docs/PROGRESS.md`](docs/PROGRESS.md).

## Documents
| Document | Purpose |
|---|---|
| [`CLAUDE.md`](CLAUDE.md) | Persistent engineering instructions |
| [`docs/PRD.md`](docs/PRD.md) | Master product requirements (authoritative) |
| [`docs/IMPLEMENTATION_PLAN.md`](docs/IMPLEMENTATION_PLAN.md) | Phases 0–8 and exit criteria |
| [`docs/PROGRESS.md`](docs/PROGRESS.md) | Phase reports |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Decisions and open founder questions |
| [`docs/TEST_CASES.md`](docs/TEST_CASES.md) | Test catalogue and results |
| [`docs/SECURITY.md`](docs/SECURITY.md) | Threats, controls, findings |
| [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md) | Environments, runbooks (nothing deployed) |
| [`docs/VENDOR_COSTS.md`](docs/VENDOR_COSTS.md) | Verified pricing and free-tier limits |
| [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md) | Limitations |

## Layout
```text
apps/mobile/               Flutter app (customer + listener), Riverpod/GoRouter/Freezed/Dio
apps/admin/                Admin dashboard, Vite/React/TS/Tailwind
supabase/                  config, migrations, seed, pgTAP tests, Edge Functions (Deno)
scripts/                   local test runners, policy-hash check, super-admin bootstrap
workers/recording-cleanup/ Cloudflare Worker (cron) for recording deletion
poc/                       Phase 0 feasibility probes (not production code)
docs/                      PRD, decisions, progress, security, tests; docs/legal holds UNAPPROVED drafts
.github/workflows/         CI (phase0: probes; phase1: apps, database, functions, scans)
```

## Local development
Prerequisites: Docker, Supabase CLI 3.6.0, Deno 2.9.9, Node 22, Flutter 3.50.3.
```bash
cp supabase/functions/.env.example supabase/functions/.env   # local, fake providers
(cd supabase/functions && deno install --frozen)
supabase start                                              # migrations + seed + functions
pg_prove supabase/tests/database/*.test.sql                 # after: psql -c 'create extension pgtap with schema extensions'
scripts/test-integration.sh                                 # end-to-end auth
scripts/test-admin-smoke.sh                                 # admin in a browser
```
Make a local admin: register, verify through Mailpit (http://127.0.0.1:54324), then
`psql "$DB_URL" -v email=you@example.test -f scripts/bootstrap-super-admin.sql`.
Never run the bootstrap or test scripts against a hosted project.
