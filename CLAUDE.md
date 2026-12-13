# CLAUDE.md — persistent instructions for someone.

someone. ("Someone to Listen") connects adults in India with verified, trained human
listeners for private, paid 1:1 **audio** conversations. Not dating, not therapy, not
medical, not an emergency service. Full specification: `docs/PRD.md`, as amended by
`docs/FOUNDER_DECISIONS_V2.md` (approved 2026-12-13, **takes precedence where they conflict**).

## Non-negotiable rules
1. Read `docs/PRD.md`, `docs/FOUNDER_DECISIONS_V2.md`, `docs/PROGRESS.md` and `docs/DECISIONS.md`
   before starting work. Release gates: `docs/RELEASE_GATES.md`.
2. Work phase by phase (`docs/IMPLEMENTATION_PLAN.md`). **Do not start a phase until the
   founder has approved the previous one.** Current status lives in `docs/PROGRESS.md`.
3. Never claim something works unless it was implemented **and** tested. Label every item
   implemented / tested / blocked / pending. Never conceal failed tests.
4. Never fabricate API responses, payment confirmations, call connections, recordings,
   ratings, testimonials, metrics or legal approval.
5. Never commit or log secrets, tokens, OTPs, recording URLs, conversation content or PII.
   The Supabase service-role key never appears in Flutter, browser JS or the repo.
6. No paid plans, billable resources, production deploys or app-store publishing without
   explicit founder approval. Do not assume a free tier permits commercial use. Never enter card
   details. Hosted dev resources only on founder-owned accounts, after explicit authorisation and
   receipt of dev credentials (D-013). ₹0 unapproved spend (D-015).
7. Fixed stack (PRD §4) — do not substitute: Flutter/Riverpod/GoRouter/Freezed/Dio;
   Supabase (Postgres, Auth, Edge Functions in Deno/TS, Realtime, RLS); LiveKit + Egress;
   Cloudflare R2 + Workers; React/Vite/Tailwind/shadcn admin on Cloudflare Pages;
   Razorpay (+Route); FCM. Firebase is for push only.
8. Server is authoritative for: prices (integer paise), timers, trial entitlement,
   matching, payments, earnings, ledger, quality scores, roles, recordings, evidence.
9. Fake providers only in local/test environments; production config must reject them;
   fake output must be labelled in dev UI.
10. Anything that materially affects architecture, spend, security, privacy or business
    logic and is not specified → record in `docs/DECISIONS.md` and ask the founder.

## Architectural invariants (enforced in the database, not just code)
- Money: integer paise, no negatives, append-only balanced double-entry ledger, reversals not deletes.
- No overlapping listener bookings (exclusion constraint); one active session per participant.
- No call without both consents for that session + policy version; no unrecorded calls (D-011).
- No conversation audio before EGRESS_ACTIVE; gate enforced by the SFU, not the UI (D-009, F7).
- Preservation beats deletion: claim → confirm(commit) → delete → verify → complete with expiring
  leases and fencing tokens; DB trigger forbids commit under an active hold; report + hold in one
  transaction (D-005, `docs/RECORDING_LIFECYCLE.md`).
- Delivered seconds only accrue while both participants are connected and recording is ready;
  delivered ≤ allowed; device clocks are never used for billing. Termination is a durable job;
  never hold a transaction open across a network call (D-002).
- Recording: composite, stereo Opus/Ogg, explicit 32 kbps (D-003/D-004).
- Listener share: `floor((eligible*65+50)/100)` paise, remainder to platform, refunds by reversal (D-012).
- Admission fails closed on unknown budget inputs; R2 7/8/9 GB, LiveKit 70/85/95 % (D-015).
- Object keys contain UUIDs only (`recordings/yyyy/mm/dd/{session}/{recording}.ogg`).
- RLS default-deny on every exposed table; roles from `role_assignments`, never user metadata.
- Idempotency keys on booking, trial start, payment, refund, safety report, settlement, recording start.

## Repository layout
See PRD §5. `poc/` holds Phase 0 feasibility code only — not production code; it is
ported into `supabase/`, `apps/` and `workers/` in later phases.

## Commands (local)
- Toolchain notes and every Phase 0 command: `poc/README.md`.
- pgTAP: `pg_prove poc/sql/tests/*.test.sql` (after applying `poc/sql/0*.sql` in order).
- Worker: `cd workers/recording-cleanup && npm test && npm run typecheck`.
- Phase 1 local stack: `supabase start` (needs `supabase/functions/.env` from `.env.example` and
  `deno install` in `supabase/functions`). Status/keys: `supabase status -o env` (never print keys).
- App pgTAP: `pg_prove supabase/tests/database/*.test.sql` (PG on 127.0.0.1:54322).
- Functions: `cd supabase/functions && deno fmt --check && deno lint && deno test --allow-env --no-prompt tests/*.test.ts`.
- E2E: `scripts/test-integration.sh`; admin browser smoke: `scripts/test-admin-smoke.sh`.
- Mobile: `cd apps/mobile && flutter analyze && flutter test` (regen: `dart run build_runner build -d`).
- Admin: `cd apps/admin && npm run lint && npm run typecheck && npm test && npm run build`.
- Secret scan: `gitleaks dir . -c .gitleaks.toml` (CI: `gitleaks git`).

## Style
- Feature-first folders; in Flutter separate presentation / domain / data. No DB queries,
  payment verification or business rules in widgets.
- Pin exact dependency versions; commit lockfiles.
- Standard API envelope `{success, data|error{code,message,retryable}, requestId}`; never
  return raw DB errors or stack traces.
- Design tokens and copy rules: PRD §6 (light theme, Inter, no dating aesthetics, no fake data).
