# Decision log

Status values: **Proposed** (awaiting founder), **Approved** (founder approved, with date),
**Adopted (reversible)** (engineering default within PRD latitude), **Rejected**.

No decision below has founder approval yet. Phase 0 ends at a founder review.

---

## D-001 — Phase 0 code lives in `poc/`, separate from production code
**Status:** Adopted (reversible)
Phase 0 probes are throwaway-quality feasibility code. Keeping them in `poc/` stops them being
mistaken for production modules. Exception: the cleanup Worker is written to production standard
in `workers/recording-cleanup/`, because it is small and its design is final pending approval.

## D-002 — Server-authoritative call expiry mechanism (PRD §13.4)
**Status:** Proposed. Needs founder approval before paid calls are enabled.
**Design:**
1. `sessions.deadline_at` is computed from the **database clock** when both participants are
   connected and recording is ready. It is cleared while disconnected, and a `grace_deadline_at`
   (60 s window, 120 s total per session) is set instead.
2. `pg_cron` runs every **2 seconds** and claims due sessions (`FOR UPDATE SKIP LOCKED`). Through
   `pg_net` it calls the `end-session` Edge Function, which calls LiveKit `DeleteRoom`. That
   disconnects every participant and finalises the recording.
3. Reconciliation caps `delivered_seconds ≤ allowed_seconds`. Late termination can therefore never
   over-bill a customer or over-pay a listener.
4. The mobile countdown is visual only. The client also ends the call voluntarily at 0, as a courtesy.

**Evidence (local):** pg_cron `'2 seconds'` ran at intervals of 2.000 ± 0.004 s. In 10 end-to-end
runs, participants were disconnected **1.70–2.02 s** after the deadline. The first sample was
0.28 s, a lucky phase alignment. A recording was never cut off before its deadline.
**Pending:** validate on a hosted Supabase project that `pg_cron` sub-minute schedules and `pg_net`
are available and stay reliable on the plan chosen (pg_net/Edge cold start adds latency).
**Alternatives considered:** a Cloudflare Durable Object alarm per session gives more precise
timing but adds a second stateful system. Keep it as a fallback if the hosted test fails.
A minute-level cron was rejected (too coarse for a 180 s trial, PRD §13.4).

## D-003 — Recording format: composite audio-only, Opus/Ogg, 32 kbps, **stereo**
**Status:** Proposed. **Deviation from PRD §14.2 (mono). Requires founder approval.**
Measured on Egress 1.15.0: audio-only RoomComposite output is Opus/Ogg at 48 kHz with
**2 channels**. No option to force mono was found. With `audioBitrate: 32`, the measured average
was **33.2 kbps ≈ 14.9 MB per recorded hour**. The default (no encoding options) was 130 kbps ≈
58.6 MB/h, so the 32 kbps option must always be set explicitly.
**Recommendation:** combined composite recording at 32 kbps stereo for V1.

## D-004 — Per-participant track recording deferred
**Status:** Proposed.
Track egress works: one Ogg/Opus file per participant, written to the PII-free key. It gives
stronger attribution, but it doubles egress jobs, and LiveKit Cloud bills per egress minute (price
unverified, see VENDOR_COSTS). It also follows the publisher's bitrate (130 kbps for the synthetic
source here), so storage is uncontrolled. Recommendation: composite only for V1, then re-evaluate
with real-device speech and verified pricing.

## D-005 — Deletion protocol adds a CONFIRM step
**Status:** Proposed. Adds one Edge Function not listed in PRD §20.
The protocol is `claim-cleanup-jobs` (lease) → **`confirm-cleanup-job`** (immediately before the
R2 delete; refused if a hold arrived) → R2 delete + HEAD verify → `complete-cleanup-job`.
Without the confirm step, a Safety Shield hold placed after the claim could still lose the
recording. With it, the only exposure is a report made **after 24 h expiry** and during a single
in-flight delete request. That case is recorded honestly as `FAILED` /
`EVIDENCE_MAY_BE_UNAVAILABLE`, never as a silent success.
Stress-tested: 1,500 randomised concurrent races with no violation (`poc/rtc/test/db-race.test.ts`).
No unconditional bucket lifecycle rule (PRD §14.9).

## D-006 — Cleanup Worker uses an R2 binding, not S3 keys
**Status:** Adopted (reversible).
The binding is scoped to the recordings bucket only, so no S3 secret exists in the Worker and it
cannot touch the evidence bucket. The Worker makes no retention decisions; eligibility is decided
only by the backend's transactional state machine.

## D-007 — Worker ⇄ backend authentication: HMAC-SHA256 + timestamp + nonce
**Status:** Adopted (reversible).
`x-someone-{timestamp,nonce,signature}`, 300 s skew window, nonce replay rejection, constant-time
compare. This is stronger than a static bearer secret because it protects against replay (PRD §23).

## D-008 — RTC token policy
**Status:** Adopted (reversible).
TTL is 120 s. Grants: `roomJoin` for exactly `session_{uuid}`, `canPublishSources: [microphone]`,
`canPublishData: false`, and no admin/create/list/record rights. Identities are opaque, with no
names or metadata.
**Finding:** the LiveKit server validates JWTs with a fixed **60 s leeway**
(`livekit/protocol/auth/verifier.go`), so a token is usable for TTL + 60 s. **Mitigation:**
`DeleteRoom` at session end plus room auto-create disabled, so a still-valid token cannot re-open a
finished session (tested). `maxParticipants: 2` blocks a third joiner (tested).
**Pending:** confirm that LiveKit **Cloud** allows disabling room auto-create per project.

## D-009 — Recording readiness gate
**Status:** Proposed.
Delivered time starts when both `participant_joined` events have arrived **and** the egress reports
`EGRESS_ACTIVE` (the `egress_started` webhook). Measured local startup was 0.97–1.20 s. If egress
fails to become active within 15 s, the call does not start (retry, cancel or refund, per PRD §14.3).

## D-010 — Data channel
**Status:** Adopted.
With `canPublishData: false`, the SDK call returns normally, but the peer receives **zero** packets
(verified against a positive control where `canPublishData: true` packets did arrive). The client
must not rely on data messages for any control signal.

---

## Open questions for the founder (blocking or materially affecting later phases)
| # | Question | Blocks |
|---|---|---|
| Q1 | Approve D-002 (pg_cron 2 s + pg_net) and permission to create a **free** hosted Supabase dev project to validate it? | Phase 3 paid calls |
| Q2 | Approve D-003 stereo 32 kbps instead of mono? | Phase 4 |
| Q3 | Approve D-005 extra `confirm-cleanup-job` function? | Phase 4 |
| Q4 | Create LiveKit Cloud (Build/free) and Cloudflare (free) accounts **under founder ownership** and issue dev-scoped credentials, so Cloud Egress → R2 can be verified? | Phase 0 completion items V1–V7 |
| Q5 | Recording-decline policy (PRD §10 C10): cancel without charge only, or is an unrecorded option ever offered (requires legal approval)? | Phase 3/4 UX |
| Q6 | Round-half-up vs banker's rounding for the 65 % listener share (PRD §15.2 requires a documented deterministic rule). Proposal: round half up, remainder to platform. | Phase 5 |
| Q7 | Monthly ceiling (INR) for LiveKit + R2 overage during pilot, used for the hard operational threshold (PRD §14.12)? | Phase 4 |
| Q8 | Data residency: LiveKit Cloud region and R2 jurisdiction (India hint / APAC). Needs legal input on cross-border processing (PRD §24). | Commercial launch |
