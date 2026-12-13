# Recording lifecycle (D-003, D-005, D-006, D-016, D-017)

Approved 2026-12-13. Reference implementation: `poc/sql/002_recording_lifecycle.sql` (DB) and
`workers/recording-cleanup/src/index.ts` (cleanup Worker). Status: **implemented and tested
locally; not verified on hosted Cloudflare/LiveKit** (credentials pending).

## 1. Format and capture
- **Format:** LiveKit RoomComposite, audio only, Opus/Ogg, 48 kHz stereo, **explicit 32 kbps**,
  measured at 33.2 kbps (about 14.9 MB/h). Video and screen capture are off.
- **Object key:** `recordings/yyyy/mm/dd/{session_uuid}/{recording_uuid}.ogg`. A CHECK
  constraint enforces the shape, so no name or e-mail can ever appear in a key.
- **Media gate (D-009):** conversation audio is exchanged only after `EGRESS_ACTIVE`, through the
  subscription gate (DECISIONS F7). On a mid-call failure, listening is revoked, the timer pauses,
  one recovery is attempted, the coverage gap is recorded, and the session ends if recovery fails
  (D-016).

## 2. States
```
REQUESTED → STARTING → RECORDING → FINALISING → UPLOADED → VERIFIED
                                                         │
             ┌──── hold ───────────────────────────────┤ (expires_at ≤ now, no hold)
             ▼                                           ▼
   PRESERVATION_PENDING → PRESERVED            DELETION_CLAIMED ──hold──► PRESERVATION_PENDING
             ▲                                           │ confirm(fence)  (fence voided)
             │ object survived                           ▼
             └────────────────────────────────── DELETION_COMMITTED ──verified absent──► DELETED
                                                         (point of no return)
   FAILED: recording could not be produced.
```
A hold placed while REQUESTED…FINALISING is kept (`HOLD_PENDING_UPLOAD`). When the upload
completes, the recording goes straight to `PRESERVATION_PENDING` (`mark_uploaded`).

## 3. Deletion protocol
| Step | Who | What | Guarantees |
|---|---|---|---|
| 1 `claim-cleanup-jobs` | Worker → backend | Claims expired, unheld rows (`SKIP LOCKED`). Each claim gets a **new fencing token** (monotonic sequence) and a lease that expires on the DB clock. Returns `phase` = `DELETE`, `RESUME` or `VERIFY_ONLY` | No double claims. A crashed worker's row becomes reclaimable once its lease expires |
| 2 `confirm-cleanup-job` | Worker → backend | `DELETION_CLAIMED → DELETION_COMMITTED` under a row lock, only if the fence matches, the lease is live and **no hold is active** | A DB trigger independently refuses commit under a hold |
| 3 delete | Worker → R2 binding | Only after COMMITTED, and only for keys under `recordings/` | No S3 credentials; no access to the evidence bucket |
| 4 verify | Worker → R2 `head()` | Absence check | |
| 5 `complete-cleanup-job` | Worker → backend | `object_present=false` → `DELETED` (or `DELETED_EVIDENCE_UNAVAILABLE` if a hold arrived after commit). `true` + hold → `PRESERVATION_PENDING`. `true`, no hold → `RETRY` (stays COMMITTED) | Rejected with `STALE_FENCE` unless the fence matches. `DELETED` is reachable only from COMMITTED and is terminal |

**Worker rules:**
- **Report only definitive facts.** `object_present` is reported only from a `head()` issued after
  a delete call that returned. If delete or head throws (timeout, R2 error), the Worker reports
  **nothing**. The commit lease then expires, and the row is re-claimed as `RESUME` (delete again;
  deletes are idempotent) or as `VERIFY_ONLY` if a hold arrived (HEAD only, never delete).
- **Bound the window for stale deletes.** Fencing cannot stop a stale worker's R2 delete, because
  R2 does not check fences. So the **commit lease (default 960 s) must exceed the longest possible
  Worker invocation**, and the Worker never *starts* a delete more than 120 s into its run.
  **Verified from documentation:** Cloudflare's Workers limits page (`cloudflare/cloudflare-docs`
  `workers/platform/limits.mdx` @ `fdfea8bce2d2`, read 2026-12-13) gives a **15 min (900 s)**
  duration limit for Cron Triggers, which is below 960 s. Caveat from the same page: legacy
  "Bundled" plan Workers have **no** cron duration limit. The dev account must be on Free or
  Standard Paid, and this needs confirming when the account exists.
- **Stay within platform limits.** At most 12 jobs per run (Free-plan subrequests: 1 + 4 per job).
- **No retention decisions in the Worker.** Eligibility lives only in the database.
- **Logs carry recording UUIDs only.** Never object keys or URLs.

**Authentication:** HMAC v2 (D-007); see `workers/recording-cleanup/src/signing.ts` for the
canonical string. Nonces are stored atomically in `poc.request_nonces` for 900 s.

## 4. Safety reports and holds
`create_safety_report(session, reporter, category, idempotency_key)` inserts the report **and** a
hold on every recording of the session **in one transaction**, locking rows in ID order. The
outcome for each recording is one of:

| Outcome | Meaning shown to the reporter / investigator |
|---|---|
| `PRESERVATION_PENDING` | Deletion stopped; the evidence copy is being made |
| `HOLD_PENDING_UPLOAD` | The call is still recording or finalising; preserved when the upload completes |
| `ALREADY_HELD` | Already under a hold |
| `EVIDENCE_MAY_BE_UNAVAILABLE` | Deletion was already committed; the worker's verified result decides |
| `EVIDENCE_UNAVAILABLE` | The recording was already deleted (or never existed) |
| `PRESERVED` | The copy is verified: SHA-256 and size match |

**Irreversible boundary:** Postgres and R2 share no transaction. A report accepted *after* commit,
while the delete is in flight, may be too late. The system then reports the truth, and never
claims "preserved" unless the copy was verified.

A report **before expiry** always wins, because expired rows are the only ones claimable and
claims require no active hold. A report **at the expiry instant** also wins if it lands before
the claim (tested). A report is accepted even when no recording exists (D-016).

## 5. Preservation and access (D-017)
- **Server-side copy.** The evidence copy goes to `someone-safety-evidence-*`, and its SHA-256
  is computed server-side over the bytes (`poc/rtc/src/storage.ts`). The ETag is never used as a
  hash.
- **Verified before PRESERVED.** `mark_preserved` sets PRESERVED only if the copy's hash and size
  equal the source's. A CHECK constraint enforces this. Until then the source is never claimable.
- **Custody fields:** recording ID, session ID, Egress ID, source and evidence keys, both hashes,
  size, recording timestamps, consent record IDs, preservation time, and case (via the hold).
- **Playback gate.** `authorize_evidence_playback` requires the investigator or super_admin role,
  verified MFA, and a case reference whose active hold covers this recording. Every attempt,
  granted or not, goes to the append-only `evidence_access_log`. Support agents are always
  refused. URLs live 60 s or less.

## 6. Retention
- **Normal recordings:** eligible 24 h after session completion (`expires_at`, DB clock). Cleanup
  runs every 5 minutes.
- **Reported evidence:** a 30-day initial review. This is **not** an unconditional deletion
  deadline.
- **No bucket lifecycle rules.** No unconditional R2 lifecycle rule deletes recordings: deletion
  happens only through this protocol.

## 7. Test evidence (local)
| Suite | Result |
|---|---|
| pgTAP `recording_lifecycle.test.sql` | 65/65. Covers every D-005 scenario: report before, at and after expiry, during claim and during confirmation; crash after claim, commit or delete; duplicate workers; expired lease; R2 failure; copy failure; stale fence; DB failure after delete; idempotent and conflicting report keys; trigger invariants; custody and access control |
| `db-race.test.ts` | **10,000 randomised races, 0 violations** (4 passing runs, about 28 s each). Uses 6 workers with 1 s claim leases and 2 s commit leases. Exercised in each run: 3 % crash after claim, 3 % after commit, 2 % after delete, 2 % stalls past the lease, 3 % R2 delete errors, two concurrent reporters on 30 % of sessions, and 5 % duplicate report submissions. Invariants checked: DELETED ⇔ object absent; PRESERVATION_PENDING ⇒ present; every delete covered by a fenced commit with no earlier hold; every attempt audited; no row left mid-protocol |
| Negative control | `MUTANT=skip-confirm` (a worker deleting without commit) fails the invariants, as intended |
| Worker vitest | 22/22: protocol phases, stale fence, hold before or after commit, deferred unknown outcomes, run budget, namespace guard, subrequest cap, no keys in logs, HMAC v2 tamper, rotation, environment and replay cases |

## 8. Not yet verified (needs hosted dev resources)
- Egress → R2 upload with scoped credentials, and the Worker's R2 binding on Cloudflare.
- That the founder's Cloudflare account is not on the legacy Bundled usage model (no cron duration limit).
- Signed-URL expiry rejection on real R2 (moto does not enforce it).
