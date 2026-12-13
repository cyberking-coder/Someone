# Implementation plan

Follows PRD §30. Each phase ends with: tests passing, `PROGRESS.md` updated in the PRD §33 format,
and **founder approval before the next phase starts**. Definition of Done: PRD §31.

```mermaid
flowchart LR
  P0[0 Feasibility] --> P1[1 Foundation] --> P2[2 Marketplace] --> P3[3 Audio sessions]
  P3 --> P4[4 Recording & safety] --> P5[5 Payments] --> P6[6 Quality & UX]
  P6 --> P7[7 Hardening] --> P8[8 Pilot prep]
```

## Phase 0 — Repository and feasibility ✦ *current*
| Item | Status |
|---|---|
| Environment inspection, toolchain inventory | Done |
| Persistent docs (CLAUDE.md, docs/*) | Done |
| Vendor pricing and terms | Partial: LiveKit unverifiable from this environment |
| LiveKit audio POC (local self-hosted) | Done, tested |
| Egress → S3 POC (local Egress → moto) | Done, tested |
| Recording format and file size | Measured (stereo; see D-003) |
| Server-authoritative expiry | Done, tested locally (D-002) |
| Private access and signed URLs | Partial: expiry enforcement needs real R2 |
| Automatic deletion (Worker + race-safe state machine) | Done, tested (unit + DB stress) |

**Founder Decision PRD v2.0 (approved 2026-12-13), local safeguards. All implemented and tested locally:**
D-002 durable termination jobs, retries, reconciliation and state_version · D-005 fencing, leases,
commit trigger and atomic report + hold (10,000 races) · D-007 HMAC v2 and the durable nonce store ·
D-008 token issuance checks · D-009 subscription media gate (finding F7) · D-011 consent / decline /
withdrawal · D-012 rounding and reversal ledger · D-015/D-018/D-019 admission gate · D-016
interruption handling · D-017 custody and playback authorisation. Details: `PROGRESS.md` (v2 addendum).

**Remaining Phase 0 verification. It needs founder-owned free dev accounts and credentials (D-013).
V1–V7 are from v1; H1–H5 were added by v2:**
| ID | Verify on real vendors | Why the local POC cannot prove it |
|---|---|---|
| V1 | LiveKit **Cloud** Egress → **R2** upload (S3 endpoint, `region=auto`, checksum headers) | Local used moto; R2 rejects some S3 features |
| V2 | R2 signed URL 60 s expiry is enforced; unsigned access refused | moto does not enforce expiry |
| V3 | Cloud Egress output format, channels and bitrate match self-hosted 1.15.0 | Cloud may differ |
| V4 | LiveKit Cloud: auto-create disable, max participants, webhook delivery and signing | Self-hosted only |
| V5 | Hosted Supabase: pg_cron `'2 seconds'` + pg_net → Edge Function latency | pg_net not available locally |
| V6 | Worker deployed to a dev account with the R2 binding, cron fires, deletes | Not deployed (approval) |
| V7 | Speech bitrate and size from real phones (Opus voice) | Synthetic tones used |
| H1 | **D-002: ≥ 200 hosted expiry tests** (normal, concurrent, cold start, network delay, duplicate jobs, worker/Edge failure, DB contention, reconnection near expiry); p95 ≤ 3 s, p99 ≤ 5 s | Hosted pg_net/Edge/LiveKit Cloud latency |
| H2 | **D-008: LiveKit Cloud** proves expired/deleted sessions cannot be recreated with old credentials | Cloud room auto-create behaviour |
| H3 | **D-009:** Cloud Egress behaviour with zero tracks, and the subscription gate on Cloud | Self-hosted only (F7) |
| H4 | **D-003:** 30 synthetic *speech* conversations (Hindi/English/Hinglish, noise, Bluetooth, low-cost Android) | Needs people and devices (**founder**) |
| H5 | Cloudflare account is not on the legacy Bundled plan (cron duration bound for the commit lease) | Account property |
A ready-to-run checklist for V1–V7 and H1–H5 is in `DEPLOYMENT.md` §3.

## Phase 1 — Application foundation
- Monorepo layout per PRD §5. Flutter app (`apps/mobile`) with Riverpod, GoRouter, Freezed, Dio,
  flutter_secure_storage, design tokens (PRD §6), Inter bundled with licence file.
- Admin (`apps/admin`): Vite + React + TS + Tailwind + shadcn/ui + TanStack Query + RHF/Zod + React Router.
- Supabase local stack (`supabase init/start`). Migrations for profiles, role_assignments,
  policy_versions, feature_flags, audit_logs, analytics_events, account_deletion_requests.
- Auth: email + verification (local Inbucket/Mailpit), server-side DOB ≥ 18 check, policy acceptance,
  secure token storage, logout/revocation, suspended-account guard, no enumeration, admin MFA (AAL2).
- RLS default-deny + pgTAP tests for anon / customer / listener / each admin role.
- Edge Function shared module: Zod validation, response envelope, request IDs, error mapping,
  rate limiting, idempotency table, provider-interface registry with production fake-provider refusal.
- CI: flutter analyze/test, admin lint/typecheck/test/build, migrations, pgTAP, Deno tests, gitleaks, OSV.
- **Exit:** auth flows end to end locally; RLS matrix green; CI green.

## Phase 2 — Listener marketplace
Listener application states (PRD §10.2), manual verification, training modules/results (≥ 80 %
theory + human practical), probation (first 10 paid sessions), availability heartbeat (20 s / 60 s
expiry), customer preferences, matching SQL functions (filters §11.1, ranking §11.2 with
probationary treatment), reservations with 15 s accept / 60 s match / 90 s checkout windows,
partial unique indexes for one active reservation, `btree_gist` exclusion constraint for scheduled
slots (Asia/Kolkata display). **Exit:** concurrency tests (double accept, overlap) pass.

## Phase 3 — Audio sessions
RTC provider interface + LiveKit implementation (port of `poc/rtc/src/livekit.ts` to Deno),
`issue-rtc-token`, `record-consent`, `rtc-webhook` (signature, dedupe, out-of-order), session state
machine (§13.3) as DB-enforced transitions, timer/deadline (port of `poc/sql/001`, D-002),
`end-session`, trials (2 × 180 s, different listener, ₹8 payout rule, restoration on technical failure),
Flutter call screen (mute, speaker, timer, recording indicator, Safety Shield placeholder wired in P4).
**Exit:** device tests on Android + iOS (founder devices), reconnection matrix (PRD §27 Calling).

## Phase 4 — Recording and safety
Egress start/stop with readiness gate (D-009), R2 integration with scoped tokens, recording
metadata + states (port of `poc/sql/002`), server-side SHA-256, evidence holds, Safety Shield flow
(§17.1, including offline pending-report retry), preservation copy + chain of custody, cleanup Worker
deployment (dev, with approval), restricted playback (SAFETY role + MFA + case reference, ≤ 60 s URL,
access log), storage usage tracking and hard thresholds, safety admin queue.

## Phase 5 — Payments
Pricing packages (integer paise, versioned), Razorpay **test mode** orders, checkout, signature
verification, webhooks (idempotent, out-of-order), payment states, captured-after-expiry refund
path, double-entry ledger with balance constraint, refunds (formula §15.5 only for technical
interruptions), listener earnings recognition after delivery, settlement tracking (Route only if eligible).

## Phase 6 — Quality and experience
Feedback (one per session + correction workflow), LQS calculation with "insufficient data" handling,
mystery assessments, saved listeners, booking history, FCM notifications (no sensitive lock-screen
content, reminders at 15 and 2 minutes), support tickets, settings, account deletion workflow,
first-party analytics.

## Phase 7 — Hardening
Full regression, RLS re-verification, ZAP against staging admin, k6 against local/staging only,
real-device matrix, recording failure drills, reconciliation, backup/restore drill, accessibility audit.

## Phase 8 — Controlled pilot preparation
Production configuration checklist, founder approvals, vendor accounts under founder control,
legal/privacy sign-off (§24), safety staffing, listener recruitment, store submission materials,
deployment + rollback runbooks. **Stop before launch.**
