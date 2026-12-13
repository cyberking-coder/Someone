# Progress

| Phase | Status | Founder approval |
|---|---|---|
| 0 — Repository and feasibility | v2 safeguards complete locally. Hosted verification (V1–V7, H1–H5) **blocked: no dev credentials yet** | **Approved 2026-12-13** ("approved, start phase 1") |
| 1 — Application foundation | **Complete locally; awaiting founder review.** All exit criteria met locally and in CI | **Awaiting** |
| 2–8 | Not started. Phase 2 must not begin until Phase 1 is reviewed and approved | — |

---

# Phase 1 report (2026-12-13): Application foundation

## P1-1. Phase completed
Phase 1 (IMPLEMENTATION_PLAN.md), local scope only. Exit criteria:
| Criterion | Status |
|---|---|
| Auth flows work end to end locally | **Tested.** Deno E2E 7/7 (API level) and admin browser smoke test 12/12 checks, both against the local Supabase stack with Mailpit |
| RLS matrix green | **Tested.** pgTAP 129/129, including anon / customer / listener / every admin role, and allow-lists of callable functions |
| CI green | **Tested.** GitHub Actions on commit 75d4b44: phase1 (mobile, admin, functions-unit, stack, secret-scan, dependency-scan) and phase0 (all 6 jobs) all succeeded |

Nothing was deployed. No vendor account, hosted project or paid resource was created. ₹0 spent.

## P1-2. Files created
| Area | Files |
|---|---|
| Database | `supabase/config.jsonc`, `supabase/migrations/20261214000100_foundation.sql`, `supabase/seed.sql`, `supabase/tests/helpers/setup.psql`, `supabase/tests/database/{auth_registration,rls_matrix,account_lifecycle}.test.sql` |
| Edge Functions | `supabase/functions/_shared/*` (errors, log, config, http, auth, supabase, age, providers/registry), `auth-register`, `app-config`, `request-account-deletion`, `admin-action`, `tests/{shared,functions}.test.ts`, `tests/integration/auth_e2e.test.ts`, `deno.json`, `deno.lock`, `.env.example` |
| Mobile | `apps/mobile/**` (Flutter app: config, theme tokens, secure session storage, API client, auth domain/data/presentation, router, customer shell, profile/settings, listener home, shared widgets, tests, bundled Inter + OFL) |
| Admin | `apps/admin/**` (Vite/React/TS/Tailwind admin: config guard, envelope, services, AuthGate with MFA, layout, Overview, Customers, Settings (emergency switches), Audit Logs, unit tests, browser smoke test, `public/_headers`) |
| Scripts | `scripts/test-integration.sh`, `scripts/test-admin-smoke.sh`, `scripts/check-policy-hashes.sh`, `scripts/bootstrap-super-admin.sql` |
| Docs | `docs/legal/TERMS_DRAFT.md`, `docs/legal/PRIVACY_DRAFT.md` (placeholders, **not legal text, not approved**) |
| CI | `.github/workflows/phase1.yml` |

## P1-3. Files modified
`.github/workflows/phase0.yml` (actions pinned to commit SHAs, tool versions pinned), `.gitleaks.toml`
(exact synthetic fixtures allow-listed), `.env.example`, `README.md`, `CLAUDE.md` (commands),
`docs/PROGRESS.md`, `docs/DECISIONS.md`, `docs/SECURITY.md`, `docs/KNOWN_ISSUES.md`,
`docs/TEST_CASES.md`, `docs/DEPLOYMENT.md`, `supabase/README.md`.

## P1-4. Features implemented
| Feature | Status |
|---|---|
| Tables: profiles, role_assignments, policy_versions, policy_acceptances, feature_flags, audit_logs, analytics_events, account_deletion_requests (+ private idempotency, rate-limit, settings) | Implemented, tested |
| Registration via `auth-register`: Zod validation, IST-calendar DOB ≥ 18 (server and DB trigger), policy acceptance of current versions, IP and email rate limits, identical 202 answer for new and existing emails (no enumeration) | Implemented, tested |
| Email verification through local Mailpit; unverified sign-in refused | Implemented, tested |
| Roles only from `role_assignments`; metadata escalation ignored; no self-grant; last SUPER_ADMIN cannot be revoked | Implemented, tested |
| Admin access requires active account + admin role + AAL2 (TOTP) in the database (`private.is_admin`) and in the UI | Implemented, tested |
| Suspension revokes sessions and refresh tokens and blocks writes; reinstatement | Implemented, tested |
| Account deletion request / cancel (request only; execution is a later phase) | Implemented, tested |
| Emergency switches (9 flags) with mandatory reason and audit row incl. request ID | Implemented, tested |
| Allow-listed analytics events with pseudonymous HMAC IDs | Implemented, tested (pgTAP) |
| Edge shared module: envelope, request IDs, error catalogue (no raw DB errors), redacting logger, CORS allow-list, body limit, rate limiting, idempotency, provider registry refusing fakes outside local/test/development | Implemented, unit-tested |
| Flutter: Riverpod/GoRouter/Freezed/Dio, design tokens, Inter bundled with OFL, tokens in flutter_secure_storage, PKCE, config refuses service-role keys, auth screens, suspended guard, sign out everywhere, deletion request, fake-provider banner | Implemented, widget/unit-tested. **Not run on a device** (no Android SDK / Xcode here) |
| Admin: config refuses service-role keys, sessionStorage session, login → role → MFA enrol/challenge, role-filtered navigation of all 17 PRD §21 sections (unbuilt ones say so, no fake data), Customers, Settings, Audit Logs, CSP headers | Implemented, tested (unit + browser smoke) |
| Super-admin bootstrap (`scripts/bootstrap-super-admin.sql`) | Implemented, tested locally |

## P1-5. Commands executed (key)
```text
supabase start / supabase db reset
pg_prove supabase/tests/database/*.test.sql
(cd supabase/functions && deno fmt --check && deno lint && deno check */index.ts && deno test --allow-env --no-prompt tests/*.test.ts)
scripts/test-integration.sh
scripts/test-admin-smoke.sh
scripts/check-policy-hashes.sh
(cd apps/mobile && flutter analyze && flutter test && dart run build_runner build -d)
(cd apps/admin && npm run lint && npm run typecheck && npm test && npm run build)
gitleaks dir . -c .gitleaks.toml
```

## P1-6. Tests passed
| Suite | Result |
|---|---|
| pgTAP (registration 22, RLS matrix 64, account lifecycle 43) | **129/129** after a fresh `supabase db reset` |
| Deno unit (shared module + function handlers) | **35/35**; fmt, lint, type check clean |
| Deno E2E against local stack (`scripts/test-integration.sh`) | **7/7**, repeated runs |
| Admin browser smoke (`scripts/test-admin-smoke.sh`) | **12/12 checks**: register → verify → bootstrap → wrong password generic → TOTP enrol required → dashboard → flag on/off with reason → audit rows → sign out clears tokens → no unexpected HTTP/console errors |
| Admin unit (Vitest) | **26/26**; lint (0 warnings), typecheck, production build pass |
| Flutter | `flutter analyze` no issues; **35/35** tests incl. 2.0× text scale, tap-target, label and contrast guidelines |
| Policy draft hashes vs seed | match |
| gitleaks (working tree) | no findings in committed files (9 findings only in gitignored `supabase/.temp`, `apps/mobile/build`: local stack keys and SDK test-cache bytes) |
| CI on GitHub (commit 75d4b44) | phase1 run 49106086087: 6/6 jobs success (stack job ran migrations, pgTAP, E2E and admin browser smoke on a fresh runner; OSV scan clean). phase0 run 49106086175: 6/6 success |

## P1-7. Tests failed during this work (all disclosed, all fixed)
1. **Security bug found by tests:** Supabase default privileges left `get_my_account` and `rate_limit_hit` executable by `anon`, and `idempotency_begin` by `authenticated`. Fixed with explicit revokes; pgTAP now asserts exact allow-lists of callable functions per role.
2. Edge runtime returned 503: its container does not trust the sandbox proxy CA, so npm imports failed. Fixed with `nodeModulesDir: manual` + `deno install`.
3. E2E initially used the service role for table access, which (correctly) has no table grants. Switched to an owner DB connection; test now asserts service-role inserts are refused.
4. E2E resend-limit assertion was too strict (GoTrue's own 1 s limit returns 429). Relaxed to: first 202, fourth 429, every answer 202 or 429.
5. pgTAP: ambiguous column reference and a wrong plan count (40 → 43).
6. **Accessibility bug:** language dropdown overflowed 37 px at 2.0× text on a 320 px screen. Replaced with radio buttons.
7. Release Android manifest lacked INTERNET permission. Added.
8. Admin smoke: two 401s after sign-out (queries refetched while signed out). Fixed: session settles first and cached admin data is dropped on sign-out.
9. Tooling: Deno `no-control-regex` lint, TypeScript 7 incompatible with typescript-eslint (pinned 6.0.3), `baseUrl` deprecation, non-null assertions, generated `account.g.dart` not matching `dart format` (CI now format-checks hand-written files only and requires generated files to match build_runner byte-for-byte).

## P1-8. Not run / not possible here
- Android/iOS builds and on-device `integration_test` (no Android SDK, no Xcode). Founder machine or CI with SDKs needed.
- OSV scan locally (`api.osv.dev` blocked by the sandbox proxy). Runs in CI for `apps/admin` and `apps/mobile` lockfiles. `deno.lock` is not scanned (format support unconfirmed).
- CORS allow-list through a real gateway: the local Kong gateway answers CORS with `*` itself, so only the unit test covers it (KNOWN_ISSUES K14).
- Phase 0 suites were not re-run in this phase (their code is unchanged; only their CI actions were pinned).

## P1-9. Security concerns
See `docs/SECURITY.md` §2b and findings F10–F12. Most important: the client IP used for rate limiting is the first `X-Forwarded-For` entry, which a client can spoof (F11). Email and GoTrue limits still apply. Must be verified behind the hosted gateway.

## P1-10. Blockers / founder decisions needed
1. **Phase 1 approval** before Phase 2 starts.
2. **App identifier:** `app.someone.someone` is a placeholder (Android applicationId, iOS bundle ID). Choose the final ID before any store or Firebase setup.
3. **Legal text:** Terms and Privacy are placeholders; qualified legal review is required before any real user.
4. Phase 0 items still open: D-009/F7 acceptance, D-013 dev credentials, D-003 intelligibility test, D-019 trial budget.

## P1-11. External credentials required
None for Phase 1. Everything ran on the local stack. Dev credentials from the Phase 0 list are still needed for hosted verification.

## P1-12. Infrastructure expenditure
₹0. No accounts, projects or resources created.

## P1-13. Next phase
Phase 2 per IMPLEMENTATION_PLAN.md, **only after founder approval of Phase 1.**

---|---|---|
| 0 — Repository and feasibility | **v2 safeguards complete locally.** Hosted verification (V1–V7, H1–H5) **blocked: no dev credentials yet** | Decision PRD v2.0 **approved 2026-12-13**. Phase 0 completion review: **awaiting** |
| 1–8 | Not started. Phase 1 must not begin until Phase 0 completion is reviewed and approved | — |

---

# Phase 0 v2 addendum (2026-12-13): Founder Decision PRD v2.0

## v2-1. What was done
Founder Decision PRD v2.0 was approved on 2026-12-13 and recorded in `FOUNDER_DECISIONS_V2.md`
(verbatim), `DECISIONS.md` (register with dates) and the `PRD.md` amendment notes. Every local
safeguard v2.0 requires was implemented and tested on top of the working v1 POC. Nothing was
restarted or discarded: the v1 results below are kept, and the v1 SQL designs are in git history.
**No vendor account, hosted resource or spend was created** (D-013: needs authorisation and
credentials).

| Decision | Implemented | Tested locally | Hosted verification |
|---|---|---|---|
| D-002 durable termination jobs, retry/backoff, escalation, reconciliation, state_version, required fields | ✅ | ✅ pgTAP 51/51, e2e 6/6, 200-session lateness | 🟥 H1 (200 hosted tests) |
| D-005 fencing, leases, commit trigger, atomic report + hold, audit | ✅ | ✅ pgTAP 65/65, 10,000 races × 4 runs | 🟥 V6 |
| D-007 HMAC v2, key ID and rotation, durable nonces | ✅ | ✅ vitest 22/22, pgTAP 8/8, nonce concurrency | 🟥 V6 |
| D-008 token issuance checks, one live session per participant | ✅ | ✅ pgTAP 16/16; local no-rejoin after DeleteRoom | 🟥 H2 (mandatory Cloud proof) |
| D-009 media gate | ✅ subscription gate (**F7**) | ✅ 3/3 × 3 runs | 🟥 H3 |
| D-011 consent, decline, withdrawal | ✅ (SQL) | ✅ | UI in Phase 3; legal review |
| D-012 half-up split, reversal ledger | ✅ | ✅ table exact; exhaustive 0–₹2,000 | n/a |
| D-015/D-018/D-019 admission gate (storage reservation, LiveKit %, hours, concurrency, trials) | ✅ | ✅ pgTAP 46/46 | Needs verified LiveKit allowance |
| D-016 interruption: revoke, pause, one recovery, gaps, incident, PARTIAL | ✅ | ✅ (media + SQL) | 🟥 H3 |
| D-017 custody fields, verified copy, MFA + case playback gate, access log | ✅ (SQL) | ✅ | 🟥 V2 |
| D-003 30-conversation speech test | — | — | 🟥 H4 (**founder**: real speakers and devices) |

## v2-2. Measurements
- **D-009 subscription gate (3 runs):**
  - Before the grant, neither peer decoded any audio frames, even with a client-forced
    subscription.
  - Egress became ACTIVE in 858–1,049 ms; mutual audio followed 52–54 ms after the grant.
  - The recording already held audio from before the grant (about −12 dB).
  - On interruption, listening was revoked 70–79 ms after the stop, and the last peer audio
    arrived 115–133 ms after the failure.
  - Recovery took 1.016–1.032 s.
- **F7:** with zero published tracks, Egress stayed in `EGRESS_STARTING` for more than 15 s
  (15,574–15,646 ms observed), reproducibly.
- **D-002, local (no pg_net/Edge):**
  - 200 sessions: p50 1.01 s, p95 1.92 s, p99 2.00 s, max 2.02 s. None early, none > 10 s.
  - Two-party sessions with real media: 0.27–0.31 s late.
  - **2 injected DeleteRoom failures → 7.2–7.4 s** (F9).
- **D-005, regression run** (`poc/results/recording-race-report.json`): 10,000 races in 28.0 s
  ended as 5,044 DELETED and 4,956 PRESERVATION_PENDING, with 5,147 deletes issued.
  - **Failures injected:** 161 crashes after claim, 130 after commit and 109 after delete; 109
    stalls past the lease; 163 R2 delete errors.
  - **Recovery paths:** 390 RESUME and 8 VERIFY_ONLY reclaims, plus 159 RETRYs.
  - **Fence and lease rejections:** 32 STALE_FENCE and 79 LEASE_EXPIRED confirms were refused.
  - **Reports:** 8 initial holds came back `EVIDENCE_MAY_BE_UNAVAILABLE`, all later resolved
    truthfully: 6 preserved because the object survived, 2 reported as deleted. 297 replayed
    reports were harmless.
  - **Result:** 0 invariant violations.
- **Cloudflare cron duration limit:** 15 min, verified from Cloudflare's docs source. That is below
  the 960 s commit lease.

## v2-3. Tests failed during this work (all disclosed)
1. **gate.test.ts, first design: 2/2 failed.** The "microphone restricted until EGRESS_ACTIVE"
   gate deadlocks because Egress never becomes ACTIVE without a track. This is **finding F7**.
   It was redesigned as the subscription gate the decision allows, which passes 3/3 × 3 runs. The
   founder needs to accept it.
2. **recording_lifecycle pgTAP, first run.** Two test bugs: the expected claim count was 10 when
   the correct figure is 9, and a random reporter ID correctly tripped the idempotency-key guard.
   There was also **one real SQL bug**, a missing enum cast in `mark_uploaded`, now fixed.
3. **session_deadline pgTAP, first run: 2 failures, a real logic bug.** The first joiner left the
   state at READY instead of CONNECTING. Fixed.
4. **db-race v2:**
   - (a) Two reporters shared an idempotency key across different reporter IDs. The SQL correctly
     refused it, so this was a test bug.
   - (b) The invariant ignored RESUME deletes, which run under a newer fence. Test bug.
   - (c) **One 10,000-race run failed the audit-count check** (5,140 vs 6,490). Rows left behind
     by earlier aborted runs, with expired leases, were re-claimed by the new run. This was a
     test-isolation bug: `seed()` now retires leftovers and asserts it claims only its own rows.
     The next 4 full runs passed, including the regression run.
5. **pilot_controls pgTAP: 1 failure, a test arithmetic error** (9,430 < 9,500). While reviewing
   it I found a real gap: in-flight admissions were not counted in the LiveKit projection. Fixed,
   with a new test.
6. **Design gap found during review, before any failure:** a stale worker's late R2 delete cannot
   be fenced. Fixed with the commit-lease bound plus a run budget (`RECORDING_LIFECYCLE.md` §3).
7. **F9:** termination with 2 consecutive provider failures was 7.2–7.4 s late. That passes the
   "< 10 s, not an incident" check but is above the 5 s p99 target.

**Not run:** every hosted test (no credentials); the 30-conversation speech test (needs people);
OSV-Scanner locally (`api.osv.dev` is blocked here, but it runs in CI).

## v2-4. Files
**Created:** `docs/{FOUNDER_DECISIONS_V2,RECORDING_LIFECYCLE,INFRASTRUCTURE_BUDGET,RELEASE_GATES}.md`,
`poc/sql/{004_request_nonces,005_pilot_controls,006_rtc_token_policy}.sql`,
`poc/sql/tests/{request_nonces,pilot_controls,rtc_token_policy}.test.sql`, `poc/rtc/test/gate.test.ts`,
`poc/results/{gate-report,recording-race-report,deadline-200-local}.json`.
**Modified:** `CLAUDE.md`, `docs/{PRD,DECISIONS,IMPLEMENTATION_PLAN,PROGRESS,SECURITY,TEST_CASES,VENDOR_COSTS,KNOWN_ISSUES,DEPLOYMENT}.md`,
`poc/README.md`, `poc/sql/00{1,2,3}*.sql` and their tests, `poc/rtc/src/{livekit,participant}.ts`,
`poc/rtc/test/{db-race,deadline}.test.ts`, `workers/recording-cleanup/{src/index.ts,src/signing.ts,test/cleanup.test.ts,wrangler.toml}`,
`.github/workflows/phase0.yml`.

## v2-5. Infrastructure usage
**₹0.** No hosted usage. See `INFRASTRUCTURE_BUDGET.md` §2.

## v2-6. Development credentials required (founder-owned, dev scope only, via secure env config; never pasted in chat)
| For | Credential | Unblocks |
|---|---|---|
| Supabase dev project (Free) | Project URL, anon key; service-role key **only** as a function secret; DB connection for migrations | H1, V5 |
| LiveKit Cloud dev project | `LIVEKIT_URL`, API key and secret; room auto-create disabled if offered; webhook to a dev Edge Function | V1, V3, V4, H1, H2, H3 |
| Cloudflare | Account ID; R2 enabled; buckets `someone-call-recordings-dev` and `someone-safety-evidence-dev`; three scoped R2 tokens (Egress write to recordings only, evidence copier, evidence read for signing); Workers dev access (wrangler) | V1, V2, V6, H5 |
| Worker ⇄ backend | `WORKER_BACKEND_SECRET` (≥ 32 bytes, generated, dev-only) and `WORKER_KEY_ID=dev-<label>` | V6 |
| Plan facts | The LiveKit plan's monthly allowance, read from the founder's dashboard (entered via `set_pilot_setting`) | Any hosted admission (D-015 fails closed) |

## v2-7. Blockers
1. **No dev credentials or authorisation to configure hosted resources (D-013).** This blocks
   V1–V7 and H1–H3, H5.
2. **LiveKit Cloud pricing and allowance unverified** (`livekit.io` unreachable from here). The
   admission gate refuses sessions until the allowance is entered.
3. **H4:** the 30 speech conversations need real people and devices.
4. **F7:** founder acceptance of the subscription media gate.
5. Legal, business and remaining technical gates in `RELEASE_GATES.md`; none is passed.

---

---

# Phase 0 report (2026-12-12)

## 1. Phase completed
Phase 0: repository, documentation, toolchain inventory, vendor research, and local
proofs-of-concept for LiveKit audio, Egress recording to S3-compatible storage, the
server-authoritative expiry mechanism, private storage operations, and automatic,
race-safe deletion. Nothing was deployed and no account or billable resource was created.

**Implemented vs. verified:**
| Capability | Implemented | Tested locally | Verified on real vendor |
|---|---|---|---|
| Audio-only scoped RTC tokens | ✅ | ✅ | ❌ (V4) |
| 1:1 audio room, refusals, webhooks | ✅ | ✅ (self-hosted LiveKit 1.14.0) | ❌ (V4) |
| Server-authoritative expiry | ✅ | ✅ (pg_cron 2 s + NOTIFY) | ❌ (V5: pg_net/Edge) |
| Reconnection pause/resume | ✅ | ✅ | ❌ |
| Egress audio recording → S3 | ✅ | ✅ (Egress 1.15.0 → moto) | ❌ (V1, V3) |
| Format / bitrate / size | measured | ✅ (synthetic) | ❌ (V7 real speech) |
| Trusted SHA-256, evidence copy, delete + verify | ✅ | ✅ (moto) | ❌ (V2) |
| Signed playback URL ≤ 60 s | ✅ | ⚠️ TTL signed + capped; expiry rejection unprovable on emulator | ❌ (V2) |
| Deletion vs. preservation race safety | ✅ | ✅ (pgTAP + 1,500 concurrent races) | n/a (DB logic) |
| Cleanup Worker (cron, R2 binding, HMAC) | ✅ | ✅ (unit, typecheck, dry-run bundle) | ❌ (V6) |

## 2. Files created
`CLAUDE.md`, `README.md`, `.gitignore`, `.env.example`, `.gitleaks.toml`,
`.github/workflows/phase0.yml`,
`docs/{PRD,IMPLEMENTATION_PLAN,PROGRESS,DECISIONS,TEST_CASES,SECURITY,DEPLOYMENT,KNOWN_ISSUES,VENDOR_COSTS}.md`,
`poc/README.md`, `poc/livekit/{livekit-dev,egress-dev}.yaml`,
`poc/sql/{001_session_deadline,002_recording_lifecycle,003_deadline_sweeper}.sql`,
`poc/sql/tests/{session_deadline,recording_lifecycle}.test.sql`,
`poc/rtc/{package.json,package-lock.json,tsconfig.json}`, `poc/rtc/src/{livekit,participant,storage,webhook}.ts`,
`poc/rtc/test/{rtc,deadline,db-race,egress,storage}.test.ts`, `poc/results/{egress-report.json,deadline-lateness.txt}`,
`workers/recording-cleanup/{package.json,package-lock.json,tsconfig.json,wrangler.toml}`,
`workers/recording-cleanup/src/{index,signing}.ts`, `workers/recording-cleanup/test/cleanup.test.ts`.

## 3. Files modified
None. The repository was empty (no commits) at start.

## 4. Features implemented (feasibility level)
- **RTC policy:** room `session_{uuid}`, max 2 participants, auto-create off, explicit backend room
  creation, 120 s audio-only tokens, opaque identities, DeleteRoom termination.
- **Timer/deadline state machine** in SQL: server clock, segments, pause on drop, 60 s window /
  120 s total grace, idempotent provider events, SKIP LOCKED sweeper claim, delivered ≤ allowed.
- **Recording lifecycle** in SQL: PRD states, PII-free key CHECK, lease → confirm → delete → complete,
  hold-wins semantics, honest `EVIDENCE_MAY_BE_UNAVAILABLE`, DB trigger forbidding deletion under
  hold, hash-verified preservation, audit events.
- **Storage ops:** key builders, streaming SHA-256, evidence copy + verify, delete + HEAD verify,
  signed URL with a 60 s policy cap.
- **Cleanup Worker:** 5-minute cron, R2 binding scoped to the recordings bucket, HMAC-SHA256 +
  timestamp + nonce, namespace guard, ≤ 12 jobs per run (Free-plan subrequests), no keys in logs.

## 4a. Toolchain inventory (cloud dev container, Ubuntu 24.04)
| Tool | State at start | Action | Notes |
|---|---|---|---|
| Node 22.23 / npm 10.9 / pnpm 10.28 | Installed | — | |
| Docker 29.9 | Installed, daemon stopped | Started `dockerd` | Docker Hub rate-limits (429) intermittently |
| PostgreSQL 16 + psql | Installed (16.15), stopped | Started; upgraded to 16.16 for pg_cron | |
| Python 3.13, Go 1.24 (auto-toolchain 1.26) | Installed | — | |
| ffmpeg/ffprobe | Installed | — | used to inspect recordings |
| Java | Installed | — | needed later for Android tooling |
| pgTAP + pg_prove, pg_cron 1.6 | Missing | apt installed | |
| Deno 2.9.9 | Missing | Installed (GitHub release) | for Edge Functions (P1) |
| Supabase CLI | Missing | Installed (GitHub release) | local stack not started yet (P1) |
| LiveKit server 1.14.0 | Missing | Built from source | `lk` CLI not needed |
| LiveKit Egress 1.15.0 | Missing | Docker image | |
| gitleaks | Missing | `go install` | |
| OSV-Scanner 2.7.1 | Missing | Installed | **API host blocked here**; runs in CI |
| k6 2.4.0 | Missing | Docker image | not used until P7 |
| wrangler 4.173 | Missing | npm (pinned devDep) | telemetry host blocked (harmless) |
| Flutter 3.50.3 stable | Missing | SDK downloaded | `flutter doctor`: no Android SDK, no Linux desktop libs |
| Android SDK / Xcode | Missing | **Not installable here** | founder machine or CI runners |
| Maestro, OWASP ZAP | Missing | Deferred | P3/P7 |

## 5. Commands executed (key)
```text
dockerd; pg_ctlcluster 16 main start
apt-get install postgresql-16-pgtap postgresql-16-cron (+ postgresql-16 minor upgrade to 16.16)
git clone livekit/livekit && go build ./cmd/server              -> livekit-server 1.14.0
docker pull livekit/egress:latest (after Docker Hub 429 retries) -> egress 1.15.0
go install gitleaks; Flutter 3.50.3 SDK download; Deno 2.9.9; Supabase CLI; k6 image; osv-scanner 2.7.1
pg_prove poc/sql/tests/*.test.sql
node --test --import tsx poc/rtc/test/{storage,rtc,deadline,db-race,egress}.test.ts
(cd workers/recording-cleanup && npm test && npm run typecheck && npx wrangler deploy --dry-run)
gitleaks dir . -c .gitleaks.toml ; npm audit (both packages) ; osv-scanner (blocked, see §7)
```

## 6. Tests passed (with measurements)
| Suite | Result | Key measurements |
|---|---|---|
| pgTAP session_deadline | 15/15 | deadline = server now + allowed; pause/resume; cap |
| pgTAP recording_lifecycle | 22/22 | both race orders; PII key rejection; hash mismatch refused |
| pg_cron cadence | pass | `'2 seconds'`: intervals 2.000, 2.001, 2.000, 2.004, 1.997 s |
| storage.test.ts | 4/4 | trusted SHA-256 ≠ ETag; evidence copy verified; HEAD 404 after delete |
| rtc.test.ts | 5/5 | join 194–259 ms; mutual audio 313–362 ms; DeleteRoom → disconnect 14–15 ms; video refused; 0 data packets delivered (positive control delivers) |
| deadline.test.ts | 3/3 | **lateness after deadline: 10 runs 1,699–2,017 ms** (plus one 279 ms sample); 4 s outage not billed (wall 13.3 s for an 8 s session; delivered 8 s) |
| db-race.test.ts | 2/2 × 5 runs | 1,500 races, 0 violations; 2–3/300 honest "may be unavailable" outcomes under adversarial instant expiry |
| egress.test.ts | 4/4 | see table below |
| Worker vitest | 9/9 + typecheck | hold-skip, retry, namespace guard, subrequest cap, replay rejection |
| gitleaks | no leaks | ~148 KB scanned |
| npm audit | 0 vulnerabilities | poc/rtc and worker lockfiles |

**Recording measurements** (Egress 1.15.0, 30 s, synthetic 440/660 Hz tones):
| Mode | Codec/container | Ch | Avg kbps | MB/hour | Egress startup | Finalise |
|---|---|---|---|---|---|---|
| Composite audio-only, default | Opus/Ogg 48 kHz | 2 | 130.2 | 58.6 | 1.20 s | 0.22 s |
| Composite audio-only, `audioBitrate: 32` | Opus/Ogg 48 kHz | 2 | **33.2** | **14.9** | 0.97 s | 0.23 s |
| Track egress (per participant) | Opus/Ogg | 2 | 130.2 | 58.6 | — | — |
DeleteRoom during recording → `EGRESS_COMPLETE` and the file uploaded (the deadline path finalises recordings).

## 7. Tests failed / not run (disclosed)
- **db-race, first version: failed 3/3** with "held recording must never be DELETED". Diagnosis via
  the audit trail showed the deletion completed 39 ms **before** the hold was placed, and the SQL
  correctly returned `EVIDENCE_UNAVAILABLE`. The **test invariant** was wrong. It was corrected to
  "no deletion while a hold is active" plus truthfulness checks, then passed 5/5. The SQL was unchanged.
- **rtc.test.ts, first version: expired-token assertion failed.** Root cause: LiveKit's fixed 60 s JWT
  leeway (finding F1). The test now asserts rejection after TTL + leeway and checks the mitigation.
- **deadline.test.ts, final regression run: test 3 failed (expected 1 segment, got 0).** Cause: the
  test hardcoded provider event ID `EV_replay`, which already existed from an earlier run. Because
  `provider_event_id` is globally unique, the "first" call was correctly deduped. This was a
  test-isolation bug (now a per-run UUID); the dedupe logic was unchanged. Passed on 2 consecutive reruns.
- **storage.test.ts, expired signed URL:** moto returned 200 after expiry (it does not validate).
  The assertion is strict only against real R2. **Not proven.**
- **OSV-Scanner: did not run.** `api.osv.dev` is blocked in this environment, so its "0 vulnerabilities"
  output is meaningless. Configured in CI instead.
- **Not run:** LiveKit/Egress suites in CI (need a LiveKit build); Flutter/Android/iOS (no app yet,
  and no Android SDK or macOS here); k6/ZAP/Maestro (no app or staging yet).
- **CI first run (GitHub Actions run 48979931329):** secret-scan, dependency-scan (OSV), pgtap and
  storage-and-db-race **passed**. `worker` **failed** at `npm ci`: the lockfile had an optional peer
  `@types/node` resolved to 18.x, which violates vitest/vite peer ranges. Fixed by pinning
  `@types/node` 26.6.12 as a devDependency; `npm ci`, the tests and the typecheck pass locally. CI rerun (run 48980200419): **all 5 jobs passed**, and OSV-Scanner ran successfully in CI.

## 8. Security concerns
F1 token leeway (mitigated) · F2 post-expiry in-flight delete window (disclosed) · F3 signed-URL
expiry unverified · F4 R2 has no billing cap · F5 data residency/cross-border (legal) · see `SECURITY.md`.

## 9. Remaining blockers
1. **Real-vendor verification V1–V7** (`IMPLEMENTATION_PLAN.md`), which needs founder-owned free accounts.
2. **LiveKit Cloud pricing and terms unverified.** Egress per-minute price is the largest budget unknown.
3. Founder decisions Q1–Q8 (`DECISIONS.md`), notably the stereo recording deviation (D-003) and the deadline design (D-002).
4. Supabase Free is unsuitable for production (pausing). A paid plan decision is needed before the pilot.

## 10. External credentials required (dev scope, founder-owned; none needed yet for Phase 1 local work)
LiveKit Cloud dev project (URL, API key/secret) · Cloudflare account ID + R2 dev buckets + three
scoped R2 tokens + Workers dev access · Supabase dev project (URL, anon key; service-role key stored
only as a function secret) · `WORKER_BACKEND_SECRET` (generated) · later: Razorpay test keys, Firebase project.

## 11. Estimated infrastructure expenditure
Phase 0 actual: **₹0**. Phase 1 (local only): **₹0**. Dev-environment verification on free tiers:
expected ₹0 if usage stays within allowances (R2 has no hard cap; LiveKit free-tier terms unverified).
Pilot-scale R2 storage at 200 recorded hours/day ≈ 3 GB peak, within the 10 GB free tier. LiveKit egress cost: **unknown**.

## 12. Next phase
With founder approval: (a) run V1–V7 on founder-owned free accounts, ideally before Phase 3/4
design is frozen; (b) start **Phase 1 — Application foundation** locally (Flutter + admin
scaffolds, Supabase local stack, auth, roles, RLS with pgTAP, CI), which needs no vendor spend.
