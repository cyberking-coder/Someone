<!--
Verbatim copy of the Founder Decision PRD v2.0 as supplied by the founder in the build session.
Founder approval: explicit, given in the build session on 2026-12-13 (reply "yesss" to the request
"Do you approve Founder Decision PRD v2.0 as of 13 December 2026"). Recorded by Claude Code.
This document takes precedence over docs/PRD.md where they conflict (§24). Do not edit the text below;
record later changes as new decisions in docs/DECISIONS.md.
-->

> **Status: APPROVED by the founder on 13 December 2026.** Implementation status per decision:
> `docs/DECISIONS.md`. Release gates: `docs/RELEASE_GATES.md`.

# SOMEONE. — FOUNDER DECISION PRD

**Version:** 2.0  
**Decision date:** 13 December 2026  
**Product:** someone. — Someone to Listen  
**Applies to:** Phase 0 review and subsequent implementation phases  
**Authority:** Supersedes conflicting technical decisions in the original Master PRD  
**Approval status:** Recommended for founder approval

Upon explicit founder acceptance, update `docs/DECISIONS.md` with the approved decisions and approval date.

Do not interpret this document as permission to purchase paid infrastructure or commercially launch the application.

---

# 1. PRIMARY ENGINEERING OBJECTIVES

The application must prioritise:

1. Customer and listener safety.
2. Reliable audio communication.
3. Secure conversation evidence.
4. Near-zero initial investment.
5. Transparent pricing.
6. Financial correctness.
7. Customer privacy.
8. Maintainable architecture.
9. Scalability without unnecessary complexity.
10. Excellent customer experience.

Where these objectives conflict, safety, privacy and financial correctness take precedence over cost savings.

---

# 2. FINAL DECISION REGISTER

| Decision | Selected approach | Founder recommendation |
|---|---|---|
| D-001 | Separate proof-of-concept directory | Accept |
| D-002 | PostgreSQL-based call expiry | Accept with safeguards |
| D-003 | Opus/Ogg, stereo, 32 kbps | Accept |
| D-004 | Composite recording only | Accept |
| D-005 | Claim-confirm-delete protocol | Accept with safeguards |
| D-006 | Native R2 Worker binding | Accept |
| D-007 | HMAC authentication | Accept with safeguards |
| D-008 | Restricted RTC tokens | Accept with safeguards |
| D-009 | Recording readiness gate | Accept with safeguards |
| D-010 | Disable RTC data channels | Accept |
| D-011 | Mandatory recording consent | Accept |
| D-012 | Round-half-up financial calculations | Accept |
| D-013 | Free-tier-first infrastructure | Accept |
| D-014 | India-first data residency | Conditional |
| D-015 | Automated expenditure controls | Mandatory |
| D-016 | Recording failure handling | Mandatory |
| D-017 | Evidence integrity and custody | Mandatory |
| D-018 | Service operating hours | Accept |
| D-019 | Controlled pilot limits | Accept |
| D-020 | Production release gates | Mandatory |

---

# 3. D-001 — PROOF-OF-CONCEPT ISOLATION

Decision: Accept.

All experimental Phase 0 code must remain in:

`poc/`

Production code must remain in:

- `apps/mobile/`
- `apps/admin/`
- `supabase/`
- `workers/`
- `contracts/`

Proof-of-concept code must not be imported directly into production modules.

Successful experimental implementations must be rewritten or reviewed against production standards before integration.

The existing recording cleanup Worker may remain in `workers/recording-cleanup/`, but it must pass the complete production security and integration test suite.

---

# 4. D-002 — SERVER-AUTHORITATIVE CALL EXPIRY

Decision: Accept the PostgreSQL-based mechanism as the primary implementation, subject to hosted validation.

## Selected stack

- PostgreSQL database clock
- pg_cron
- pg_net
- Supabase Edge Functions
- LiveKit RoomService DeleteRoom API

Do not introduce Redis, Kubernetes or a separate scheduling service initially.

## Implementation

The sessions table must contain:

- `allowed_seconds`
- `delivered_seconds`
- `deadline_at`
- `grace_deadline_at`
- `total_reconnect_seconds`
- `termination_requested_at`
- `termination_confirmed_at`
- `termination_attempt_count`
- `termination_reason`
- `state_version`

The database clock is authoritative.

The countdown begins only after:

1. Both participants have joined.
2. Both participants have valid recording consent.
3. Recording readiness is confirmed.
4. The server authorises the active session.

Use pg_cron at two-second intervals if supported reliably on the hosted Supabase plan.

Use `FOR UPDATE SKIP LOCKED` to claim due sessions.

Do not hold database transactions open while waiting for external network requests.

Use durable termination jobs with retry and reconciliation.

## Mandatory safeguards

- Mobile countdown is visual only.
- Client voluntarily disconnects at zero.
- Backend independently terminates the room.
- Delivered duration cannot exceed purchased duration.
- Listener earnings cannot exceed authorised delivered service.
- Duplicate termination requests must be harmless.
- Expired sessions cannot be reopened.
- Failed termination attempts must trigger retries and operational alerts.
- Reconciliation must confirm the room was actually terminated.
- No early termination before the authorised deadline.

## Acceptance criteria

Run at least 200 hosted expiry tests covering:

- Normal calls.
- Concurrent calls.
- Cold starts.
- Network delays.
- Duplicate jobs.
- Worker failures.
- Edge Function failures.
- Database contention.
- Reconnection near expiry.

Targets:

- p95 termination delay: maximum 3 seconds.
- p99 termination delay: maximum 5 seconds.
- Zero unauthorised billing.
- Zero duplicate payouts.
- Zero early expiry caused by the scheduler.

Any termination exceeding 10 seconds must be treated as a reliability incident and reconciled.

These are acceptance targets, not guaranteed vendor capabilities.

## Fallback architecture

If hosted pg_cron and pg_net fail the reliability or cost tests, use Cloudflare Durable Objects with one durable alarm coordinator per active session.

PostgreSQL remains the authoritative source of session and financial state.

Durable Objects must not become a second authoritative financial database.

Do not activate a paid fallback without founder approval.

---

# 5. D-003 — RECORDING FORMAT

Decision: Accept stereo instead of mono.

The original mono requirement is superseded.

## Final recording configuration

- Recording type: LiveKit RoomComposite audio-only.
- Codec: Opus.
- Container: Ogg.
- Sample rate: 48 kHz, as supported by the tested configuration.
- Channels: stereo.
- Target total audio bitrate: 32 kbps.
- Video: disabled.
- Screen recording: disabled.
- Encoding bitrate must be explicitly configured.

Reported Phase 0 measurements:

- Average bitrate: 33.2 kbps.
- Average storage: approximately 14.9 MB per hour.
- Default unconfigured bitrate: approximately 130 kbps.

Never omit the explicit bitrate configuration.

## Recording quality validation

Before accepting the configuration, test at least 30 synthetic conversations covering:

- Hindi.
- English.
- Hinglish.
- Low-volume speech.
- Simultaneous speech.
- Background noise.
- Weak mobile connections.
- Bluetooth microphones.
- Low-cost Android devices.

Speech must remain sufficiently intelligible for a human safety investigation.

If 32 kbps produces unacceptable evidence quality, test 48 kbps before requesting approval for a bitrate change.

Do not sacrifice evidence intelligibility merely to reduce storage costs.

---

# 6. D-004 — PER-PARTICIPANT RECORDING

Decision: Defer.

V1 will use one composite recording per conversation.

Do not start separate Egress jobs for each participant in V1.

Reasons:

- Lower recording compute expenditure.
- Reduced storage requirements.
- Simpler recording lifecycle.
- Fewer upload and finalisation failures.

## Limitation

Composite recordings may make speaker attribution difficult, particularly when both participants speak simultaneously.

Investigators must not assume that every voice can be attributed conclusively.

Store:

- Opaque participant identities.
- Join and leave timestamps.
- Session ID.
- Recording timestamps.
- Relevant verified RTC events.

Do not treat this metadata as definitive speaker identification.

Re-evaluate separate-track recording when safety case volume, evidence quality or verified pricing justifies the additional complexity.

---

# 7. D-005 — SAFE RECORDING DELETION

Decision: Accept the additional confirmation endpoint with stronger transactional guarantees.

## Required protocol

1. `claim-cleanup-jobs`
2. `confirm-cleanup-job`
3. Delete authorised R2 object.
4. Verify object absence.
5. `complete-cleanup-job`

## Required recording states

- RECORDING
- FINALISING
- UPLOADED
- VERIFIED
- PRESERVATION_PENDING
- PRESERVED
- DELETION_CLAIMED
- DELETION_COMMITTED
- DELETED
- FAILED

## Mandatory requirements

- A cleanup lease must have an expiry.
- Every lease must have a unique fencing token.
- Stale Workers must not complete another Worker's job.
- Confirmation must be transactional.
- Active evidence holds must prevent deletion commitment.
- Recording expiry must use the database clock.
- Every deletion attempt must be audited.
- Evidence preservation must remain possible while a recording is finalising.
- Duplicate cleanup requests must be harmless.

A valid safety report accepted before the recording expiry must prevent deletion.

The report and evidence hold must be created within the same database transaction.

The Worker must never make independent decisions about evidence retention.

## Irreversible deletion boundary

PostgreSQL and R2 do not share a distributed transaction.

Therefore, once deletion has been committed and an R2 delete request is in flight, a late report may not be able to recover the recording.

This limitation must be represented honestly in the application.

Never report that evidence was preserved unless preservation was verified.

## Retention

Normal recording: 24 hours after session completion.

Cleanup execution: every five minutes.

The recording becomes eligible for deletion after 24 hours. Actual deletion may occur shortly afterwards.

Reported evidence: initial 30-day review period.

Thirty days is not an unconditional deletion deadline for unresolved investigations or lawful evidence holds.

No unconditional R2 lifecycle rule may delete recordings that are awaiting evidence preservation.

## Testing

Run at least 10,000 local randomised concurrency tests and targeted hosted integration tests.

Test:

- Report before expiry.
- Report at expiry.
- Report after expiry.
- Report during cleanup claim.
- Report during confirmation.
- Worker crash before deletion.
- Worker crash after deletion.
- Duplicate Worker execution.
- Expired lease.
- R2 timeout.
- Evidence copy failure.
- Stale fencing token.
- Database failure after object deletion.

---

# 8. D-006 — CLOUDFLARE R2 ACCESS

Decision: Accept native R2 Worker bindings.

Use separate private buckets:

- `someone-call-recordings-dev`
- `someone-safety-evidence-dev`
- `someone-call-recordings-prod`
- `someone-safety-evidence-prod`

The cleanup Worker receives access only to the temporary recordings bucket.

It must not have access to the safety evidence bucket.

The recording provider receives narrowly scoped recording-write credentials.

The evidence preservation service receives only the permissions necessary to copy and verify evidence.

Evidence playback uses a separate restricted access mechanism.

No bucket is publicly accessible.

Never place R2 credentials inside the Flutter application or admin browser.

---

# 9. D-007 — WORKER AUTHENTICATION

Decision: Accept HMAC-SHA256.

Required headers:

- `x-someone-timestamp`
- `x-someone-nonce`
- `x-someone-signature`
- `x-someone-key-id`

The signature must cover:

- HTTP method.
- Canonical request path.
- Canonical query string.
- Timestamp.
- Nonce.
- SHA-256 request body hash.

Use a documented canonicalisation format.

Use constant-time signature comparison.

Maximum clock skew: 300 seconds.

Nonce uniqueness must be enforced atomically using durable backend storage.

Retain nonce records for at least 10 minutes.

Reject:

- Expired signatures.
- Invalid signatures.
- Replayed nonces.
- Modified request bodies.
- Unknown key IDs.

Support key rotation.

Use different secrets for development and production.

Never log authentication secrets.

---

# 10. D-008 — LIVEKIT RTC TOKEN POLICY

Decision: Accept with mandatory hosted verification.

## Token configuration

- TTL: 120 seconds.
- Room name: `session_{uuid}`.
- Participant identity: opaque server-generated identifier.
- Room join: enabled for the assigned room only.
- Audio publishing: microphone only.
- Audio subscription: enabled.
- Video publishing: disabled.
- Screen sharing: disabled.
- Data publishing: disabled.
- Room administration: disabled.
- Recording administration: disabled.
- Room discovery: disabled.

Maximum service participants: two.

## Token issuance

Before issuing or refreshing a token, verify:

- Authenticated account.
- Participant membership.
- Session eligibility.
- Account not suspended.
- Session not terminated.
- Required consent valid.
- No conflicting active session.

Token refresh is allowed only while the session remains authorised.

## Replay protection

Phase 0 reported a 60-second JWT verification leeway.

Do not assume token expiry alone prevents unauthorised rejoining.

Require:

- Explicit server-created rooms.
- Room auto-creation disabled where supported.
- DeleteRoom at session termination.
- No reuse of room identifiers.
- Backend rejection of token requests for completed sessions.

Hosted LiveKit Cloud must demonstrate that expired or deleted sessions cannot be recreated using previously issued credentials.

If Cloud cannot enforce this requirement, do not enable paid production sessions until an approved alternative is implemented.

---

# 11. D-009 — RECORDING READINESS GATE

Decision: Accept with a stronger media gate.

Recording must be active before participants can exchange conversation audio.

Receiving a participant-joined event alone is insufficient.

## Required sequence

1. Customer provides session-specific recording consent.
2. Listener provides session-specific recording consent.
3. Backend validates both consent records.
4. Backend creates the room.
5. Participants connect to the waiting state.
6. Microphone publishing remains restricted.
7. Backend starts Egress.
8. Backend verifies EGRESS_ACTIVE.
9. Backend authorises microphone publishing.
10. Both participants enter the conversation.
11. Server starts the connected-time timer.

The waiting-state implementation must be validated against the actual LiveKit Egress behaviour.

If Egress requires an audio track before becoming active, implement a tested media-gating alternative that prevents private conversation exchange before recording readiness.

Do not simply rely on the UI mute button.

## Startup timeout

Maximum recording readiness wait: 15 seconds.

On failure:

- Do not start the paid timer.
- Do not consume a successful free trial.
- Do not recognise listener earnings as delivered service.
- Offer retry or cancellation.
- Initiate refund when payment was captured and service cannot be delivered.

Display:

"We couldn't establish a secure recorded connection. You have not been charged for undelivered service."

---

# 12. D-010 — RTC DATA CHANNELS

Decision: Accept.

Disable participant data-channel publishing.

Do not use RTC data messages for:

- Payment confirmation.
- Session expiry.
- Consent.
- Safety reports.
- Booking state.
- Financial transactions.
- Recording status.

Use authenticated backend requests and Supabase Realtime for application state.

Server state remains authoritative.

---

# 13. D-011 — RECORDING CONSENT POLICY

Decision: Mandatory consent for all V1 service calls.

This applies to:

- Three-minute free trials.
- Paid instant calls.
- Scheduled calls.
- Rebooked calls.

Both participants must provide informed consent before the conversation begins.

Do not offer an unrecorded service option in V1.

If either participant declines:

- Cancel without charge.
- Restore unused trial eligibility.
- Release the reservation.
- Refund captured payments where applicable.

Consent must not be preselected.

Display a recording indicator throughout the conversation.

## Consent withdrawal

Either participant can withdraw consent during a call.

Withdrawal must:

- End the conversation.
- Stop further recording.
- Reconcile delivered time.
- Apply the approved refund policy.
- Handle existing recording data according to applicable law and evidence requirements.

Withdrawal must not automatically destroy evidence under a lawful hold.

## Customer-facing disclosure

"For your safety and the safety of your listener, this conversation is recorded. Normal recordings are scheduled for deletion after 24 hours. If a safety concern is reported, relevant evidence may be securely retained for investigation."

Do not claim calls are completely unrecorded or end-to-end encrypted.

This policy requires qualified Indian legal and privacy review before real customer deployment.

---

# 14. D-012 — FINANCIAL ROUNDING

Decision: Round half up.

All currency calculations use integer paise.

Never use floating-point arithmetic for authoritative financial calculations.

## Listener payout

For non-negative eligible amounts:

`listener_payout_paise = floor((eligible_amount_paise × 65 + 50) / 100)`

`platform_share_paise = eligible_amount_paise - listener_payout_paise`

| Session | Customer price | Listener share | Platform gross share |
|---|---:|---:|---:|
| 10 minutes | ₹49 | ₹31.85 | ₹17.15 |
| 15 minutes | ₹79 | ₹51.35 | ₹27.65 |
| 30 minutes | ₹149 | ₹96.85 | ₹52.15 |
| 60 minutes | ₹299 | ₹194.35 | ₹104.65 |

Free trial compensation: ₹8 per eligible successfully delivered trial.

## Refund adjustments

Calculate the final eligible service amount after approved service-related refunds.

Recalculate the corresponding listener share.

Use reversal entries for previously recognised earnings.

Do not mutate historical ledger entries.

Taxes, gateway fees and applicable withholding must be represented separately.

The final taxable base and contractual payout basis require accounting and legal approval.

---

# 15. D-013 — HOSTED INFRASTRUCTURE APPROVAL

Decision: Permit free-tier development infrastructure under founder ownership.

Approved services:

| Component | Provider |
|---|---|
| Mobile application | Flutter |
| Admin application | React + Vite |
| Backend | Supabase |
| Database | PostgreSQL |
| Authentication | Supabase Auth |
| Audio calls | LiveKit Cloud |
| Recording | LiveKit Egress |
| Audio storage | Cloudflare R2 |
| Scheduled cleanup | Cloudflare Workers |
| Admin hosting | Cloudflare Pages |
| Payments | Razorpay Sandbox |
| Notifications | Firebase FCM |
| Source control | GitHub |

Claude Code may configure development resources after explicit founder authorisation and receipt of development credentials.

All external accounts must belong to the founder.

Do not create production resources automatically.

Do not activate paid plans.

Do not enter payment card details.

Do not create billable resources without explicit approval.

Use synthetic conversations during Phase 0.

If a required feasibility test cannot be completed within free allowances, stop and report the exact expected expenditure.

---

# 16. D-014 — DATA RESIDENCY

Decision: India-first architecture.

Preferred deployment order:

1. India-based processing where supported and approved.
2. Approved nearby APAC processing if India is unavailable.
3. Other jurisdictions only after explicit approval.

Evaluate actual provider support for:

- Supabase database region.
- LiveKit media processing region.
- LiveKit Egress processing region.
- Cloudflare R2 storage jurisdiction.
- Backup locations.
- Operational logs.
- Subprocessor access.

An R2 location hint must not be treated as a guaranteed legal data-residency restriction.

Do not claim all data stays in India unless contractual and technical evidence establishes that claim.

Commercial launch remains blocked until qualified legal review approves the complete processing arrangement.

---

# 17. D-015 — INFRASTRUCTURE BUDGET

Decision: ₹0 unapproved infrastructure expenditure.

## Development budget

LiveKit overage: ₹0.

R2 overage: ₹0.

Supabase overage: ₹0.

Workers overage: ₹0.

No paid upgrades without approval.

## Controlled pilot budget

Recommended future infrastructure contingency:

₹1,000 per month combined for LiveKit, R2 and associated recording infrastructure.

This is a proposed ceiling, not permission to spend.

Founder must explicitly activate it before any paid usage.

Listener compensation, payment fees, legal review, business registration and safety staffing are separate expenses.

## R2 operational thresholds

- Warning: 7 GB.
- Critical: 8 GB.
- Stop accepting new recorded sessions: projected usage reaching 9 GB.

Calculate projected usage using:

- Current stored bytes.
- Active recording reservations.
- Pending uploads.
- Preserved evidence.
- Failed cleanup jobs.
- Other account-level R2 usage.

Reserve sufficient storage for an entire session before accepting it.

Do not wait until the actual bucket reaches 9 GB.

## LiveKit usage controls

Track:

- Participant connection minutes.
- Egress recording minutes.
- Concurrent rooms.
- Recording failures.
- Estimated remaining free allowance.
- Estimated monthly charges.

Use verified vendor pricing.

Warn at 70% of approved allowance.

Escalate at 85%.

Stop new sessions before projected usage reaches 95%.

Never interrupt an existing conversation solely to save infrastructure costs.

Never delete protected evidence to reduce expenditure.

Application-level controls are not guaranteed vendor billing caps.

---

# 18. D-016 — RECORDING FAILURE DURING A CALL

Decision: Fail safely.

If an active recording unexpectedly stops:

1. Detect the failure using provider events and reconciliation.
2. Prevent continued unrecorded conversation as soon as practicable.
3. Pause the delivered-time timer.
4. Display a secure connection interruption message.
5. Attempt one controlled recording recovery.
6. Resume only after recording readiness is verified.
7. End the session if recovery fails.
8. Refund undelivered service according to policy.
9. Preserve any available partial recording.
10. Create an operational incident.

Record all gaps in recording coverage.

Never mark a partially recorded conversation as fully recorded.

A safety complaint must still be accepted even if recording evidence is missing.

---

# 19. D-017 — EVIDENCE INTEGRITY

Decision: Mandatory chain of custody.

Every preserved recording must include:

- Recording ID.
- Session ID.
- Provider Egress ID.
- Original object key.
- Evidence object key.
- SHA-256 integrity hash.
- File size.
- Recording timestamps.
- Consent records.
- Preservation timestamp.
- Associated safety case.
- Evidence access history.

Use trusted server-side hashing.

Do not use the S3 ETag as a substitute for SHA-256.

Evidence copies must be verified before the temporary source is deleted.

Investigators must have MFA.

Require a valid case reference before playback.

Audit every playback authorisation and access attempt.

Ordinary support agents cannot listen to recordings.

Do not permit routine surveillance of customer conversations.

Do not use recordings for AI training, marketing or unrelated quality assessment.

---

# 20. D-018 — SERVICE OPERATING HOURS

Decision: Controlled staffed availability.

Initial service hours:

10:00 AM to 10:00 PM IST.

Instant calls are available only when:

- Approved listeners are available.
- Safety coverage is active.
- Infrastructure capacity is available.
- Recording services are operational.

Do not accept a session that would extend beyond staffed coverage unless coverage is extended.

Outside operating hours, offer scheduled booking.

Safety reports must remain available at all times.

Clearly display support availability.

The application must not represent itself as an emergency response service.

---

# 21. D-019 — CONTROLLED PILOT LIMITS

Decision: Small invitation-only pilot.

Initial limits:

- Maximum 100 invited customers.
- Maximum 10 approved listeners.
- Maximum 5 simultaneous audio calls.
- Maximum 20 newly started free trials per day.
- Maximum 2 introductory trials per verified customer.
- Hindi, English and Hinglish.
- Audio calls only.
- Adults aged 18 and above.

Daily limits must be configurable through authorised backend settings.

Do not expose arbitrary limit modification to ordinary administrators.

Free trial payout: ₹8.

At the maximum daily trial limit, listener trial compensation could reach ₹160 per day.

The pilot must have a separately approved trial compensation budget.

Increase limits only after reviewing:

- Call connection success.
- Recording success.
- Refund rates.
- Customer satisfaction.
- Repeat bookings.
- Listener quality.
- Safety incidents.
- Infrastructure usage.
- Contribution margin.

---

# 22. D-020 — PRODUCTION RELEASE GATES

Do not commercially launch until all mandatory gates pass.

## Technical gates

- Hosted audio calling verified.
- Hosted Egress-to-R2 integration verified.
- Server-authoritative call expiry verified.
- Recording readiness verified.
- Recording interruption recovery verified.
- Recording deletion verified.
- Evidence preservation verified.
- RTC token replay protection verified.
- Payment reconciliation verified.
- Refunds verified.
- Financial ledger balanced.
- RLS policies tested.
- Security scans completed.
- Real-device testing completed.
- Backup and recovery tested.

## Business gates

- Listener recruitment completed.
- Listener training completed.
- Safety staffing available.
- Customer support workflow ready.
- Refund policy approved.
- Pilot expenditure approved.

## Legal gates

- Recording consent approved.
- Data retention policy approved.
- Data processing arrangements approved.
- Age assurance approved.
- Marketplace payment arrangement approved.
- Tax treatment approved.
- Listener contracts approved.
- App store compliance reviewed.

Do not fabricate approval or substitute AI-generated legal documents for qualified review.

---

# 23. FOUNDER QUESTION RESOLUTION

## Q1 — PostgreSQL expiry and hosted Supabase

Answer: Accept the proposed architecture, subject to hosted reliability testing.

Permit a founder-owned free development project after explicit approval.

## Q2 — Stereo instead of mono

Answer: Accept stereo Opus/Ogg at 32 kbps, subject to speech intelligibility testing.

## Q3 — Additional cleanup endpoint

Answer: Accept `confirm-cleanup-job`, with transactional fencing, durable leases and explicit deletion commitment.

## Q4 — LiveKit and Cloudflare accounts

Answer: Use founder-owned development accounts.

Provide scoped credentials through secure environment configuration.

No paid activation.

## Q5 — Recording decline

Answer: Cancel without charge.

Do not offer unrecorded calls in V1.

## Q6 — Financial rounding

Answer: Round half up using integer paise.

Assign the remainder to the platform.

## Q7 — Monthly infrastructure ceiling

Answer: ₹0 unapproved expenditure during development.

Proposed future pilot contingency: ₹1,000 per month, requiring separate approval.

## Q8 — Data residency

Answer: India-first, with approved APAC fallback only where necessary.

Do not claim guaranteed India-only residency without evidence.

Legal review remains mandatory.

---

# 24. REQUIRED DOCUMENTATION UPDATES

Update:

- `CLAUDE.md`
- `docs/PRD.md`
- `docs/DECISIONS.md`
- `docs/IMPLEMENTATION_PLAN.md`
- `docs/PROGRESS.md`
- `docs/SECURITY.md`
- `docs/TEST_CASES.md`
- `docs/VENDOR_COSTS.md`
- `docs/KNOWN_ISSUES.md`
- `docs/DEPLOYMENT.md`

Create:

- `docs/FOUNDER_DECISIONS_V2.md`
- `docs/RECORDING_LIFECYCLE.md`
- `docs/INFRASTRUCTURE_BUDGET.md`
- `docs/RELEASE_GATES.md`

Where the original PRD conflicts with this document, the approved founder decision takes precedence.

Do not silently resolve conflicts outside the scope of these decisions.

---

# 25. NEXT EXECUTION INSTRUCTION

Upon explicit founder approval of this document:

1. Update the decision register.
2. Record the actual approval date.
3. Update all affected PRD sections.
4. Preserve existing successful Phase 0 test results.
5. Implement the additional safeguards specified here.
6. Identify required development credentials.
7. Validate hosted vendor capabilities.
8. Run the expanded acceptance tests.
9. Record actual infrastructure usage.
10. Report all failed tests and unresolved blockers.

Do not restart the entire project.

Do not discard working proof-of-concept implementations.

Do not begin Phase 1 until Phase 0 completion has been reviewed and approved.

If any requirement cannot be implemented using the selected free-tier architecture, document the exact blocker, measured evidence, proposed alternative and cost.

Do not make material architecture changes independently.

END OF FOUNDER DECISION PRD.