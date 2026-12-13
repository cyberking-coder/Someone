# Security

Living document. Controls are labelled **[Implemented+tested]**, **[POC-tested]** (proven in the
Phase 0 probe, not yet in production code) or **[Planned]**.

## 1. Assets and threats (summary)
| Asset | Main threats | Key controls |
|---|---|---|
| Call recordings / evidence | Unauthorised playback, leakage via URLs or logs, premature deletion, tampering | Private buckets, scoped tokens, ≤ 60 s signed URLs, SAFETY role + MFA + case ref, access logs, SHA-256 chain of custody, hold-wins deletion protocol |
| Live calls | Eavesdropping, uninvited joiners, overrun, impersonation | Backend-issued, short-lived, room-scoped audio-only tokens; max 2 participants; no auto-create; server-side termination |
| Money | Price tampering, duplicate capture, forged webhooks, ledger manipulation | Server prices in paise, signature verification, idempotency, append-only balanced ledger |
| Accounts / roles | Escalation, enumeration, takeover | Roles from `role_assignments`, RLS default-deny, admin MFA, rate limits, generic auth errors |
| Personal data | Over-exposure to listeners, PII in vendor metadata/keys | Restricted views, opaque RTC identities, UUID-only object keys |

## 2. Controls proven in Phase 0
- **[POC-tested]** RTC token: TTL ≤ 120 s; grants restricted to `session_{uuid}`, microphone only,
  no data, no admin/create/list/record; no name/metadata (PII) sent to the RTC vendor.
- **[POC-tested]** Forged-secret tokens refused. Expired tokens refused **after TTL + 60 s** (LiveKit's
  fixed JWT leeway, see D-008). A third participant is refused. Joining a room the backend did not
  create is refused. A still-valid token cannot re-open a terminated session.
- **[POC-tested]** Camera publish rejected by `canPublishSources`. Data packets from a
  `canPublishData:false` participant never reach the peer (with a positive control).
- **[POC-tested]** Webhook signature verification (LiveKit `WebhookReceiver`) and event-ID dedupe.
- **[POC-tested]** Object keys contain only UUIDs; the DB `CHECK` rejects other shapes; key builders reject non-UUID input.
- **[POC-tested]** Integrity: SHA-256 computed by streaming stored bytes server-side. The ETag is not
  used as a hash (asserted unequal). The evidence copy is re-hashed and compared before `PRESERVED`.
- **[POC-tested]** Deletion cannot win over a hold placed before deletion confirmation; a DB trigger
  refuses `DELETED` under an active hold; 1,500 concurrent races with no violation.
- **[Implemented+tested]** Worker ⇄ backend HMAC-SHA256 with timestamp (±300 s) and nonce replay
  protection, constant-time comparison; the Worker refuses keys outside `recordings/`; logs carry no object keys.

## 2a. Controls added for Founder Decision PRD v2.0 (2026-12-13)
- **[POC-tested]** D-009 media gate: the waiting token has `canSubscribe=false`, enforced by the
  SFU. Even a modified client forcing subscription decoded **0** audio frames before the server
  grant. On recording failure, listening is revoked within 70–79 ms.
- **[POC-tested]** D-005 fencing tokens and expiring leases. A stale worker's confirm and complete
  are rejected (`STALE_FENCE`). A DB trigger refuses `DELETION_COMMITTED` under an active hold;
  `DELETED` is terminal and reachable only from COMMITTED. The commit lease (960 s) exceeds the
  platform's cron duration limit (900 s, verified from Cloudflare docs) so a stale delete cannot
  land after a re-claim. A negative-control mutant is detected.
- **[Implemented+tested]** D-007 HMAC v2:
  - signs canonical method, path, query, timestamp, nonce, key ID and body SHA-256;
  - verifies with `crypto.subtle.verify` (constant time);
  - names keys `<env>-<label>`, and prod refuses dev keys;
  - supports rotation through a keyring;
  - stores nonces atomically and durably (900 s), consuming one only after the signature
    verifies.
- **[POC-tested]** D-008 issuance: tokens are refused for non-members, suspended accounts,
  terminated sessions, missing or old-version consent, and conflicting live sessions. One live
  session per participant is enforced by a DB trigger.
- **[POC-tested]** D-017: PRESERVED requires the copy's hash and size to equal the source's.
  Playback needs the investigator role, MFA and a linked case. Every attempt goes to an
  append-only access log, and support agents are always refused.
- **[POC-tested]** Ledger entries and transactions are append-only (trigger); each transaction is
  balanced at commit.

## 2b. Controls added in Phase 1 (tested locally)
| Control | Evidence |
|---|---|
| RLS default-deny on every exposed table; roles only from `role_assignments` | `rls_matrix.test.sql` (anon, customer, listener, each admin role) |
| Exact allow-list of functions callable by `anon` and `authenticated` | `rls_matrix.test.sql` set_eq tests |
| `service_role` has no table privileges | E2E asserts insert into `role_assignments` is refused |
| Admin = active + admin role + AAL2 TOTP, enforced in SQL | pgTAP + E2E + browser smoke |
| Metadata role claims ignored (forged `app_metadata`) | pgTAP + E2E |
| No account enumeration in registration and sign-in messages | E2E (same 202 for duplicates), smoke (generic sign-in error) |
| DOB ≥ 18 enforced server-side twice (function + DB trigger) | E2E: direct GoTrue signup with underage DOB creates no user |
| Suspension revokes sessions and refresh tokens | E2E |
| Every admin change requires a reason and writes an audit row with request ID | pgTAP + E2E + smoke |
| Clients refuse service-role keys in config (Flutter, admin) | Unit tests |
| Responses use the envelope; raw DB errors never returned or shown | Deno + Vitest unit tests |
| Logger redacts sensitive keys (passwords, OTPs, tokens, phone, DOB, URLs, content, bank details) and JWT- or email-shaped values anywhere | Deno unit tests |
| Admin CSP, no-referrer, frame-ancestors none, no `dangerouslySetInnerHTML` (lint rule); stored markup rendered inert | `public/_headers`, ESLint, Vitest XSS test |
| Fake providers refused outside local/test/development | Deno unit tests |

## 3. Findings and residual risks from Phase 0
| # | Finding | Severity | Status |
|---|---|---|---|
| F1 | LiveKit accepts tokens for up to 60 s past `exp` | Low | Mitigated by room deletion + no auto-create; keep TTL short |
| F2 | Report made after 24 h expiry *during* an in-flight delete can lose evidence | Low | v2: window limited to post-commit; if the object survives it is preserved instead; otherwise reported as unavailable, never as preserved |
| F3 | Signed-URL expiry not provable on the emulator | Medium until verified | Verification item V2 on real R2 |
| F4 | R2 has no hard billing cap | Medium (financial) | v2: admission gate with projected-usage reservation (7/8/9 GB), fails closed (POC-tested) |
| F5 | LiveKit Cloud stores/processes media outside India by default (assumed; unverified) | Legal | Founder/legal question Q8 |
| F6 | `rtc-node` logs an FFI "AUDIO_CAPTURE ... server is not configured" error after room deletion | Info | Test-harness noise; no data exposure |
| F7 | Egress (RoomComposite audio-only) never becomes ACTIVE with zero published tracks, so a "mic restricted until ACTIVE" gate deadlocks | Design | Subscription gate implemented and tested; founder to accept (DECISIONS D-009) |
| F8 | With the subscription gate, microphones are captured into the recording during the waiting state (after both consents) | Privacy/UX | Consent copy should say recording starts on connection; legal review |
| F9 | Consecutive provider (DeleteRoom) failures delay termination beyond the 5 s p99 target (7.2–7.4 s locally with 2 failures) | Reliability | Billing unaffected (accrual stops at request time); escalation after 5 attempts; measure on hosted (H1) |
| F10 | Supabase default privileges granted EXECUTE on new functions to `anon`/`authenticated` (e.g. `get_my_account`, `rate_limit_hit`, `idempotency_begin`) | High (found in Phase 1 before any deployment) | **Fixed**: revoke-all then explicit grants; pgTAP allow-list prevents regression |
| F11 | Rate-limit client IP is the first `X-Forwarded-For` entry; spoofable | Medium | Email limit (3/h) and GoTrue limits still apply; verify the trusted header on the hosted gateway before launch |
| F12 | Local gateway adds permissive CORS, hiding the function's allow-list | Low (local only) | Unit-tested; verify on hosted (K14) |

## 4. Secrets handling
- `.env.example` holds placeholders only. `.gitignore` blocks `.env*`, keys, service-account files and audio files.
- Separate credentials per environment; separate R2 tokens per purpose (see `.env.example`).
- The service-role key is only ever in Edge Function secrets. Worker secrets go through `wrangler secret put`.
- `poc/livekit/*.yaml` contains **local dummy credentials** for a 127.0.0.1-bound dev server. They
  are allowlisted in `.gitleaks.toml` with a justification and are never valid anywhere else.
- Gitleaks runs locally and in CI. OSV-Scanner runs over lockfiles.

## 5. Logging rules
Never log passwords, OTPs, access/refresh tokens, payment credentials, conversation content,
identity documents, recording/object URLs, object keys, R2 credentials. Log UUIDs and error codes only.

## 6. Planned (later phases)
Razorpay signature/webhook
verification (P5), ZAP scan (P7), backup and restore drill (P7), incident response and CERT-In
reporting procedure (legal review, P8). E2E encryption is **not** claimed (SFU + server-side
recording are incompatible with E2EE).
