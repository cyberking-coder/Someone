# Decision register

Status values: **Approved** (founder approval, with date), **Proposed** (awaiting the founder),
**Adopted (reversible)** (engineering default within PRD latitude), **Rejected**, **Superseded**.

**Founder Decision PRD v2.0 was APPROVED on 2026-12-13.** The verbatim text is in
`docs/FOUNDER_DECISIONS_V2.md` and takes precedence over `docs/PRD.md` where they conflict. The
v1 proposals (2026-12-12) are in git history (commit `4e3d4e3`).

"Local evidence" means self-hosted LiveKit 1.14.0, Egress 1.15.0, Postgres 16.16 with pg_cron
1.6, and moto standing in for R2. **Nothing below is verified on a hosted vendor yet**; see
`RELEASE_GATES.md` and `PROGRESS.md` for what is blocked on credentials.

| ID | Decision | Status | Implementation (Phase 0, local) |
|---|---|---|---|
| D-001 | POC isolation in `poc/` | Approved 2026-12-13 | In place |
| D-002 | pg_cron 2 s + pg_net + Edge Function + DeleteRoom, durable termination jobs | Approved 2026-12-13, subject to hosted test | Implemented and tested locally; hosted 200-test acceptance **blocked (credentials)** |
| D-003 | Stereo Opus/Ogg 32 kbps, explicit bitrate | Approved 2026-12-13, subject to speech test | Configured; the 30-conversation intelligibility test needs real people and devices (**founder**) |
| D-004 | Composite only; participant metadata is not attribution | Approved 2026-12-13 | Composite only |
| D-005 | claim → confirm → delete → verify → complete, fencing, leases | Approved 2026-12-13 | Implemented; 10,000 randomised races pass |
| D-006 | R2 binding; cleanup Worker sees only the recordings bucket | Approved 2026-12-13 | In `wrangler.toml`; hosted check **blocked** |
| D-007 | HMAC v2 canonical signing, key ID, durable nonces | Approved 2026-12-13 | Implemented and tested |
| D-008 | Token policy + issuance checks; Cloud replay proof | Approved 2026-12-13, hosted proof mandatory | Local proof done; Cloud proof **blocked** |
| D-009 | Media gate before conversation audio | Approved 2026-12-13 | **Finding F7:** implemented as a subscription gate (tested) |
| D-010 | No RTC data channel use | Approved 2026-12-13 | Enforced and tested |
| D-011 | Mandatory consent, exact disclosure, decline → cancel | Approved 2026-12-13 | SQL implemented and tested; UI is Phase 3; **legal review required** |
| D-012 | Round half up, integer paise, reversal entries | Approved 2026-12-13 | Implemented; table reproduced exactly |
| D-013 | Free-tier dev infrastructure under founder ownership | Approved 2026-12-13 | **Nothing created**: no credentials or authorisation received yet |
| D-014 | India-first residency, no unproven claims | Approved 2026-12-13 | Research only; legal review required |
| D-015 | ₹0 unapproved spend; R2 7/8/9 GB; LiveKit 70/85/95 % | Approved 2026-12-13 | Admission gate implemented; LiveKit allowance unverified, so the gate **fails closed** |
| D-016 | Fail safely on mid-call recording failure | Approved 2026-12-13 | Implemented and tested (media + SQL) |
| D-017 | Chain of custody, MFA, case reference, audit | Approved 2026-12-13 | SQL implemented and tested; MFA itself is Phase 1 auth |
| D-018 | Staffed hours 10:00–22:00 IST | Approved 2026-12-13 | Admission gate enforces it |
| D-019 | Pilot limits, changeable only by authorised roles | Approved 2026-12-13 | Implemented and tested |
| D-020 | Technical, business and legal release gates | Approved 2026-12-13 | Tracked in `RELEASE_GATES.md` |

---

## D-001 — POC isolation
**Approved 2026-12-13.** Phase 0 code lives in `poc/`. Production code must not import from
`poc/`; it is ported into `supabase/`, `apps/` and `workers/`. The cleanup Worker in
`workers/recording-cleanup/` is written to production standard but is **not deployed**.

## D-002 — Server-authoritative call expiry
**Approved 2026-12-13**, subject to hosted validation. Files: `poc/sql/001_session_deadline.sql`
and `poc/sql/003_deadline_sweeper.sql`.

**What is implemented:**
- **Session fields:** all the fields the decision requires, plus `participants_present`,
  `recording_ready` and `recording_coverage`.
- **Countdown start:** the countdown starts only when the session is past consent
  (`CONSENT_PENDING` never accrues), both participants are present, and recording readiness is
  confirmed.
- **Sweeper:** `claim_due_sessions` uses `FOR UPDATE SKIP LOCKED` and calls
  `request_termination`. That function stops accrual at request time, sets `ENDING` and inserts a
  durable `termination_jobs` row, all in **one** transaction.
- **Enforcer:** in production this is a pg_net call to an Edge Function; locally it is a
  `pg_notify` listener. It claims jobs with a lease and calls DeleteRoom **outside any
  transaction**. It then confirms the job, or fails it, which schedules a retry with backoff
  (1/2/4/8 s cap).
- **Escalation:** after 5 failed attempts an incident is raised. The job keeps retrying and is
  never abandoned.
- **Reconciliation:** `reconcile_terminations(live_rooms)` re-enqueues any session whose room the
  provider still lists.
- **Accounting:** `state_version` increments on every change. `delivered_seconds ≤
  allowed_seconds` is a CHECK constraint.

**Local evidence:**
- **Lateness over 200 sessions:** p50 0.998 s, p95 1.92 s, p99 2.00 s, max 2.00 s. None was
  early and none exceeded 10 s (`poc/results/deadline-200-local.json`). These sessions had no
  media. Real two-party sessions terminated 0.31–2.02 s late.
- **Provider outage:** with DeleteRoom failing twice, termination came **7.2–7.4 s** late. That is
  above the 5 s p99 target and below the 10 s incident threshold, so a provider outage can breach
  the target and must be measured on hosted infrastructure.

**Blocked:** the 200 hosted tests (cold starts, Edge failures, contention), because no Supabase
or LiveKit dev credentials have been provided. The Durable Objects fallback is not activated and
needs founder approval if it is paid.

## D-003 — Recording format
**Approved 2026-12-13**: stereo Opus/Ogg, 48 kHz, 32 kbps, set explicitly. Measured 33.2 kbps,
about 14.9 MB/h; the default without the setting is about 130 kbps.
**Outstanding (founder):** the 30 synthetic conversations, covering Hindi, English, Hinglish, low
volume, overlap, noise, weak networks, Bluetooth and low-cost Android. This needs real speakers
and devices; synthetic tones cannot judge intelligibility. If 32 kbps proves inadequate, 48 kbps
gets tested next.

## D-004 — Composite only
**Approved 2026-12-13.** One RoomComposite Egress per conversation. Opaque identities and
join/leave timestamps are stored. Investigators must not treat these as speaker attribution.

## D-005 — Safe recording deletion
**Approved 2026-12-13.** Full design: `docs/RECORDING_LIFECYCLE.md`. Files:
`poc/sql/002_recording_lifecycle.sql` and `workers/recording-cleanup/`.

**Implemented:**
- **States:** the ten required states plus REQUESTED and STARTING.
- **Fencing:** every claim takes a unique, monotonic fencing token, and leases expire on the DB
  clock.
- **Commit guard:** a DB trigger refuses `DELETION_COMMITTED` while any hold is active.
  `DELETED` can be reached only from `DELETION_COMMITTED`, and it is terminal.
- **Safety reports:** `create_safety_report` creates the report and all holds in one transaction,
  and is idempotent.
- **Audit:** every attempt is audited, including rejected ones.

**Engineering addition (within the decision):** the commit lease (default 960 s) must exceed the
worker's maximum invocation time. Without that, a stale worker's late R2 delete could land after
a re-claim, and fencing cannot stop it because R2 does not check fences. The Worker also caps
its own run at 120 s before issuing any delete. Cloudflare's docs give a 15-minute (900 s)
Cron Trigger duration limit, which is below 960 s (verified from the docs source, 2026-12-13). The
legacy Bundled plan has no limit, so the account type must be confirmed.

**Evidence:** pgTAP passes 65/65. Four runs of 10,000 randomised races, with crashes, stalls, R2
failures and concurrent reports, found 0 violations. A negative-control mutant was caught.

## D-006 — R2 access
**Approved 2026-12-13.** The Worker binding goes to `someone-call-recordings-{dev,prod}` only,
with no S3 keys in the Worker. Hosted bucket creation and scoped tokens are **blocked**: they
need founder credentials.

## D-007 — Worker authentication
**Approved 2026-12-13.** Files: `workers/recording-cleanup/src/signing.ts` and
`poc/sql/004_request_nonces.sql`.

**Implemented:**
- **Canonical signing:** the documented `SOMEONE-HMAC-SHA256-V2` string covers method, canonical
  path, canonical query, timestamp, nonce, key ID and the body's SHA-256. RFC 3986 encoding is
  used, and ambiguous paths are rejected.
- **Constant-time check:** `crypto.subtle.verify` does the comparison.
- **Freshness:** clock skew is limited to ±300 s.
- **Key handling:** keys are named `<env>-<label>`. Key rotation works through a keyring, and a
  prod verifier rejects dev keys.
- **Replay:** the nonce table is atomic and durable (`INSERT … ON CONFLICT DO NOTHING`), with
  900 s retention. A nonce is consumed only after the signature verifies.

**Evidence:** vitest covers every tamper case, and 50 rounds of 64 concurrent consumers each
produced exactly one winner. Secrets are never logged.

## D-008 — RTC token policy
**Approved 2026-12-13.** TTL is 120 s with microphone-only grants (`poc/rtc/src/livekit.ts`).
Before issuing or refreshing a token, `authorize_rtc_token` (`poc/sql/006_rtc_token_policy.sql`)
checks authentication, membership, suspension, termination, both consents at the current policy
version, and conflicting live sessions. A DB trigger enforces one live session per participant.

**Local evidence:** after DeleteRoom, a still-valid token (TTL + 60 s leeway) cannot re-open the
room, because auto-create is off. **Blocked (mandatory):** proving the same on hosted LiveKit
Cloud. Paid sessions must not be enabled until that is shown.

## D-009 — Recording readiness gate
**Approved 2026-12-13. Finding F7 (measured, reported to the founder):** the approved sequence
keeps microphone publishing restricted until `EGRESS_ACTIVE`. Local RoomComposite audio-only
Egress 1.15.0 **never becomes ACTIVE while the room has zero published tracks**: it stayed at
`EGRESS_STARTING` for more than 15 s, reproducibly (`gate.test.ts` probe 0). So step 6 as
written would always hit the 15 s timeout.

The decision allows for this ("If Egress requires an audio track before becoming active,
implement a tested media-gating alternative"). The alternative is a **subscription gate**,
enforced by the SFU rather than the UI:
- **Waiting:** participants join with a token that may publish the microphone but has
  `canSubscribe = false`. Egress, which is its own subscriber, can record, but neither human can
  hear the other.
- **Grant:** after `EGRESS_ACTIVE` the backend calls `UpdateParticipant` to grant
  `canSubscribe = true`. Only then does the timer start (D-002).
- **Interruption (D-016):** the backend revokes `canSubscribe`. Publishing stays allowed, so a
  recovery Egress can become active.

**Evidence (3 of 3 runs):**
- **Waiting state:** 0 audio frames were decoded by either peer, even when the client forced a
  subscription.
- **Startup:** Egress became ACTIVE in 0.86–1.05 s, and both peers heard audio 52–54 ms after
  the grant.
- **Recording coverage:** the recording holds audio from before the grant, so everything a human
  could hear was recorded.
- **Interruption:** the backend revoked access 70–79 ms after the recording stopped, and the last
  peer audio was 115–133 ms after the failure.
- **Recovery:** one controlled recovery took about 1.0 s. After revocation, 0 frames got through,
  including under forced subscription.

**Consequences to note:**
- Participants' microphones are captured into the recording while waiting, after both consents.
  Consent copy should say recording starts on connection.
- The 15 s timeout and the exact failure message are backend and UI work (Phase 3); the SQL side
  (`release_admission`, no charge, trial restored) is implemented.
- Hosted LiveKit Cloud must be checked for the same Egress behaviour.

This changes how the gate is enforced, not the architecture. The founder may prefer a different
alternative.

## D-010 — RTC data channels
**Approved 2026-12-13.** `canPublishData: false`. Packets are not delivered, which was tested
against a positive control. Application state goes through the backend and Supabase Realtime.

## D-011 — Recording consent
**Approved 2026-12-13.** Session-specific, versioned consent is never preselected
(`give_consent`); both consents move the session to READY. A decline cancels without charge and
releases the admission, restoring the trial. Withdrawal ends the call (`withdraw_consent` →
`request_termination`). The exact disclosure text is recorded in `FOUNDER_DECISIONS_V2.md` §13.
**Qualified Indian legal and privacy review is required before real customers.**

## D-012 — Financial rounding
**Approved 2026-12-13.** `listener_payout_paise(e) = (e*65+50)/100` in integer arithmetic. The
founder's table is reproduced exactly, and an exhaustive check over 0–₹2,000 matched exact half-up
rounding. The trial payout is 800 paise. Refunds work by full reversal plus re-recognition, in an
append-only, balanced double-entry ledger (`poc/sql/005_pilot_controls.sql`). The tax base and
payout basis need accounting and legal approval.

## D-013 — Hosted infrastructure
**Approved 2026-12-13** in principle. **Nothing has been created.** Configuration starts only after
the founder authorises it and supplies dev credentials; the list is in `PROGRESS.md` §v2-6. No
paid plans, no card details and no production resources will be used.

## D-014 — Data residency
**Approved 2026-12-13.** India-first, with an approved APAC fallback. No India-only claim will be
made. Provider region support is still to be confirmed once the dev accounts exist.

## D-015 — Infrastructure budget
**Approved 2026-12-13.** `admit_session` reserves storage for the whole session before
accepting it. It projects R2 usage from stored bytes, reservations, pending uploads, evidence
copies, failed cleanups and other account usage, against 7/8/9 GB thresholds. It projects LiveKit
minutes from used minutes, in-flight reservations and this session, against 70/85/95 %
thresholds. It **fails closed** while the LiveKit allowance or other R2 usage is unknown.
LiveKit pricing is **still unverified**. The ₹1,000/month pilot contingency is **not activated**.

## D-016 — Recording failure during a call
**Approved 2026-12-13.** On interruption the media gate revokes listening, the timer pauses
(`RECORDING_PAUSED`), and a coverage gap and an incident are recorded. One recovery is allowed
within 15 s. A second interruption, or a failed recovery, ends the session with
`RECORDING_FAILED`. A session with a gap is marked `PARTIAL`, never FULL. A safety report is
accepted even when no recording exists. Refunds are Phase 5.

## D-017 — Evidence integrity
**Approved 2026-12-13.** Custody fields are stored: IDs, keys, server-side SHA-256 of both source
and copy, size, timestamps, consent record IDs, preservation time and case. A copy counts as
PRESERVED only if its hash and size match. `authorize_evidence_playback` requires the
investigator role, MFA, and a case that holds this recording. Every attempt is logged to an
append-only access log, and support agents are always refused.

## D-018 — Operating hours
**Approved 2026-12-13.** Admission refuses sessions before 10:00 IST, or any session that could
run past 22:00 IST: allowed time + 120 s grace + 15 s recovery + 60 s setup. Safety reports are
not gated.

## D-019 — Pilot limits
**Approved 2026-12-13.** The limits are 100 customers, 10 listeners, 5 simultaneous calls, 20
trials per IST day and 2 trials per customer, stored in `pilot_settings`. They can be changed
only by `founder` / `super_admin`, and every attempt is audited. The trial compensation budget
(up to ₹160/day) needs separate founder approval.

## D-020 — Release gates
**Approved 2026-12-13.** See `docs/RELEASE_GATES.md`. No gate is passed yet.

## D-021 — Phase 1 engineering choices (2026-12-13, within the fixed stack; no spend)
| # | Choice | Reason |
|---|---|---|
| a | `service_role` has **no table privileges**, only named server-state RPCs | A leaked service key can't read or rewrite tables directly; owner operations are migrations only |
| b | All functions revoked from `public`/`anon`/`authenticated`/`service_role`, then granted one by one; pgTAP asserts the exact allow-list | Supabase default privileges otherwise grant execute broadly (found by tests) |
| c | Sensitive helpers live in schema `private`, not exposed by the API; `auto_expose_new_tables = false` | Default-deny |
| d | DOB and suspension reason are not client-readable (column grants) | Data minimisation |
| e | Age is computed on the **IST calendar day** in the DB trigger and in `auth-register` | Same answer on both paths; device clocks not used |
| f | Admin session in `sessionStorage` (closes with the tab), PKCE; mobile tokens in `flutter_secure_storage` | Shorter exposure on shared admin machines |
| g | Admin requires AAL2 TOTP checked **in the database** (`private.is_admin`), not only in the UI | UI checks are bypassable |
| h | TypeScript pinned to 6.0.3 | typescript-eslint 8.75 supports < 6.1 |
| i | Deno `nodeModulesDir: "manual"` with a committed `deno.lock` | Local edge runtime can't reach npm through the sandbox proxy; also gives reproducible installs |
| j | Generated Freezed/JSON files are committed; CI regenerates and requires an identical result | Reviewable diffs, no stale code |
| k | Every third-party GitHub Action pinned to a full commit SHA; Go tools pinned to versions | Supply-chain hygiene |
| l | Policy texts in `docs/legal/*_DRAFT.md` are labelled "NOT LEGAL TEXT. NOT APPROVED"; seed stores their SHA-256 and CI checks it | No fabricated legal approval; tamper evidence |

## D-022 — App identifier (OPEN, founder)
`app.someone.someone` is a placeholder for the Android applicationId and iOS bundle ID. It is hard
to change after store or Firebase registration. Founder to choose the final identifier.

---

## Founder questions (resolved 2026-12-13)
| # | Answer |
|---|---|
| Q1 | Accept PostgreSQL expiry, subject to hosted reliability testing; a free founder-owned dev project is permitted after explicit approval |
| Q2 | Accept stereo Opus/Ogg 32 kbps, subject to the intelligibility test |
| Q3 | Accept `confirm-cleanup-job` with transactional fencing, durable leases, explicit commit |
| Q4 | Founder-owned dev accounts; scoped credentials through secure environment configuration; no paid activation |
| Q5 | Cancel without charge; no unrecorded calls in V1 |
| Q6 | Round half up in integer paise; remainder to platform |
| Q7 | ₹0 unapproved development spend; ₹1,000/month pilot contingency proposed, needs separate approval |
| Q8 | India-first, APAC fallback only where necessary; no India-only claim without evidence; legal review mandatory |

## Open items for the founder
1. **F7 / D-009:** accept the subscription-gate alternative, or ask for another.
2. **D-013:** authorise dev account setup and supply the dev credentials listed in `PROGRESS.md`.
3. **D-003:** run or arrange the 30-conversation intelligibility test.
4. **D-019:** approve a trial compensation budget before any pilot.
5. **D-022:** choose the final app identifier.
6. **Phase 1:** review and approve before Phase 2 starts.
7. **D-002 finding:** consecutive provider failures can push termination past 5 s (measured 7.2–7.4 s
   locally). Decide whether a faster retry cadence is wanted. It costs more Edge invocations.
