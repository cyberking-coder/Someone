# Progress

| Phase | Status | Founder approval |
|---|---|---|
| 0 — Repository and feasibility | **Complete locally; 7 real-vendor checks pending (V1–V7)** | **Awaiting** |
| 1–8 | Not started (blocked on Phase 0 approval) | — |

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
