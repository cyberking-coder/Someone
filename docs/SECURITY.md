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

## 3. Findings and residual risks from Phase 0
| # | Finding | Severity | Status |
|---|---|---|---|
| F1 | LiveKit accepts tokens for up to 60 s past `exp` | Low | Mitigated by room deletion + no auto-create; keep TTL short |
| F2 | Report made after 24 h expiry *during* an in-flight delete can lose evidence | Low | Disclosed honestly (`EVIDENCE_MAY_BE_UNAVAILABLE`); window ≈ one HTTP request |
| F3 | Signed-URL expiry not provable on the emulator | Medium until verified | Verification item V2 on real R2 |
| F4 | R2 has no hard billing cap | Medium (financial) | Application thresholds (PRD §14.12) in Phase 4 |
| F5 | LiveKit Cloud stores/processes media outside India by default (assumed; unverified) | Legal | Founder/legal question Q8 |
| F6 | `rtc-node` logs an FFI "AUDIO_CAPTURE ... server is not configured" error after room deletion | Info | Test-harness noise; no data exposure |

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
RLS matrix tests (P1), admin MFA AAL2 (P1), rate limiting (P1), Razorpay signature/webhook
verification (P5), ZAP scan (P7), backup and restore drill (P7), incident response and CERT-In
reporting procedure (legal review, P8). E2E encryption is **not** claimed (SFU + server-side
recording are incompatible with E2EE).
