# Test cases

Master catalogue from PRD §27. Status: **PASS (P0-POC)** = passed in a Phase 0 probe (to be
re-implemented against production code) · **Pending (Pn)** = scheduled for phase n · **Manual** =
needs real devices or people. Evidence paths are relative to the repo root.

## Phase 1 executed results (2026-12-13, local stack)
| Suite | Command | Result |
|---|---|---|
| pgTAP: registration trigger (DOB ≥ 18 IST, policy acceptance, flags) | `pg_prove supabase/tests/database/auth_registration.test.sql` | 22/22 pass |
| pgTAP: RLS matrix (anon, customer, listener, 6 admin roles, AAL1 vs AAL2, callable-function allow-lists) | `pg_prove supabase/tests/database/rls_matrix.test.sql` | 64/64 pass |
| pgTAP: account lifecycle (roles, suspension, deletion request, flags, audit, analytics, server state) | `pg_prove supabase/tests/database/account_lifecycle.test.sql` | 43/43 pass |
| Deno unit: shared module + handlers | `cd supabase/functions && deno test --allow-env --no-prompt tests/*.test.ts` | 35/35 pass |
| Deno E2E: register, verify, enumeration, underage, escalation, admin MFA, suspension, flags, audit, deletion, rate limits | `scripts/test-integration.sh` | 7/7 pass |
| Admin unit (config, envelope, nav, AuthGate states, role routing, flag reason, XSS, suspension) | `cd apps/admin && npm test` | 26/26 pass |
| Admin browser smoke | `scripts/test-admin-smoke.sh` | 12/12 checks pass |
| Flutter unit + widget (validators, config, envelope, router redirects, auth flow, accessibility guidelines at 2.0× text) | `cd apps/mobile && flutter test` | 35/35 pass |
| Policy hash check | `scripts/check-policy-hashes.sh` | pass |
| On-device Flutter integration test | — | **Not run** (no SDKs here) |

## Phase 0 v2 executed results (2026-12-13, Founder Decision PRD v2.0)
| Suite | Command | Result |
|---|---|---|
| pgTAP: session timer v2 (D-002, D-016) | `pg_prove poc/sql/tests/session_deadline.test.sql` | 51/51 pass |
| pgTAP: recording lifecycle v2 (D-005, D-017) | `pg_prove poc/sql/tests/recording_lifecycle.test.sql` | 65/65 pass |
| pgTAP: request nonces (D-007) | `pg_prove poc/sql/tests/request_nonces.test.sql` | 8/8 pass |
| pgTAP: pilot controls (D-012, D-015, D-018, D-019) | `pg_prove poc/sql/tests/pilot_controls.test.sql` | 46/46 pass |
| pgTAP: RTC token policy (D-008, D-011) | `pg_prove poc/sql/tests/rtc_token_policy.test.sql` | 16/16 pass |
| DB races (D-005, D-007) | `node --test --import tsx poc/rtc/test/db-race.test.ts` | 3/3 pass; **10,000 races, 0 violations** (4 passing runs); 50 × 64 concurrent nonce consumers, exactly 1 winner each |
| Deadline E2E v2 (D-002) | `poc/rtc/test/deadline.test.ts` | 6/6 pass; 200-session local lateness p95 1.92 s, p99 2.00 s, max 2.02 s, 0 early, 0 > 10 s |
| Media gate (D-009, D-016) | `poc/rtc/test/gate.test.ts` | 3/3 pass × 3 runs; 0 frames before grant; revoke in 70–79 ms; recovery about 1.0 s |
| Cleanup Worker v2 (D-005, D-007) | `cd workers/recording-cleanup && npm test` | 22/22 pass; typecheck pass |
| Negative control | `MUTANT=skip-confirm RACES=2000 node --test --import tsx test/db-race.test.ts` | **Fails as intended** (detects the evidence loss) |

## Phase 0 executed results (2026-12-12)
| Suite | Command | Result |
|---|---|---|
| pgTAP: session timer/deadline | `pg_prove poc/sql/tests/session_deadline.test.sql` | 15/15 pass |
| pgTAP: recording lifecycle | `pg_prove poc/sql/tests/recording_lifecycle.test.sql` | 22/22 pass |
| Storage (moto) | `node --test --import tsx poc/rtc/test/storage.test.ts` | 4/4 pass (1 assertion emulator-limited, see K3) |
| LiveKit RTC | `poc/rtc/test/rtc.test.ts` | 5/5 pass |
| Deadline E2E | `poc/rtc/test/deadline.test.ts` | 3/3 pass; 10-run lateness 1.70–2.02 s |
| DB race stress | `poc/rtc/test/db-race.test.ts` | 2/2 pass × 5 runs (1,500 races). The first version of the test had a wrong invariant and failed; corrected after diagnosis (see PROGRESS) |
| Egress → S3 | `poc/rtc/test/egress.test.ts` | 4/4 pass |
| Cleanup Worker | `cd workers/recording-cleanup && npm test` | 9/9 pass; typecheck pass |
| pg_cron cadence | manual SQL (PROGRESS §6) | 5 intervals 2.000 ± 0.004 s |

## Catalogue
### Authentication (P1)
AUTH-01 valid registration · AUTH-02 invalid registration (field errors) · AUTH-03 under-18 DOB rejected server-side · AUTH-04 unverified email cannot book · AUTH-05 expired session refresh/redirect · AUTH-06 suspended account blocked · AUTH-07 role escalation via metadata refused · AUTH-08 account deletion workflow · AUTH-09 no account enumeration in errors · AUTH-10 admin without MFA cannot reach privileged routes — *Pending (P1)*

### Matching (P2)
MATCH-01 eligible listener found · 02 none eligible → retry/schedule · 03 stale heartbeat excluded · 04 listener declines · 05 reservation expiry (15 s / 90 s) · 06 concurrent acceptance (only one wins) · 07 double booking prevented · 08 blocked relationship excluded (both directions) · 09 language mismatch excluded · 10 scheduled overlap rejected by exclusion constraint — *Pending (P2)*

### Free trials (P3)
TRIAL-01 first · 02 second (different listener) · 03 third rejected · 04 same-listener second rejected · 05 reinstall keeps entitlement · 06 device clock change has no effect · 07 concurrent start requests (one consumes) · 08 technical-failure restoration · 09 ₹8 payout only if ≥ 120 s or marked satisfactory · 10 no automatic charge — *Pending (P3)*

### Calling
| ID | Case | Status |
|---|---|---|
| CALL-01 | Successful connection, mutual audio | **PASS (P0-POC)** join 194–259 ms, mutual subscription 313–362 ms (local) |
| CALL-02 | Only one participant connected → timer not started | **PASS (P0-POC)** (timer opens only at 2 joined) |
| CALL-03 | Microphone permission denied | Pending (P3), Manual |
| CALL-04 | Speaker switching | Pending (P3), Manual |
| CALL-05 | Bluetooth | Manual (P7) |
| CALL-06 | Backgrounding | Manual (P3/P7) |
| CALL-07 | Screen lock | Manual (P3/P7) |
| CALL-08 | Incoming phone call | Manual (P7) |
| CALL-09 | Wi-Fi ↔ mobile data | Manual (P7) |
| CALL-10 | Weak network | Manual (P7) |
| CALL-11 | Both disconnect | Pending (P3) |
| CALL-12 | App terminated mid-call | Manual (P3) |
| CALL-13 | Reconnection pause/resume; outage not billed | **PASS (P0-POC)** 4 s outage, delivered = allowed, wall 13.3 s for 8 s session |
| CALL-14 | Reconnection grace expiry ends session | **PASS (P0-POC, SQL)** grace deadline computed; live 60 s path Pending (P3) |
| CALL-15 | Server-authoritative expiry without client cooperation | **PASS (P0-POC)** |
| CALL-16 | Unauthorised room access (forged, expired, 3rd party, uncreated room, rejoin after end) | **PASS (P0-POC)** |
| CALL-17 | Duplicate RTC events | **PASS (P0-POC)** |
| CALL-18 | Out-of-order RTC events | **PASS (P0-POC, SQL)** |
| CALL-19 | Video publish refused; data not delivered | **PASS (P0-POC)** |

### Recording
| ID | Case | Status |
|---|---|---|
| REC-01 | Both consent → recording starts | Pending (P4) (consent records not in POC) |
| REC-02/03 | Customer / listener declines → no recording, no call | Pending (P3/P4) |
| REC-04 | Recording startup failure → no unrecorded paid call | Pending (P4) |
| REC-05 | Recording interrupted | Pending (P4) |
| REC-06 | Upload failure | Pending (P4) |
| REC-07 | Duplicate Egress event | Pending (P4) (dedupe pattern proven for RTC events) |
| REC-08 | Correct PII-free object key | **PASS (P0-POC)** egress wrote exactly the requested key |
| REC-09 | Private bucket access | **PASS (P0-POC, emulator)**; real R2 V2 |
| REC-10 | Hash verification | **PASS (P0-POC)** |
| REC-11 | Normal expiry deletion | **PASS (P0-POC + Worker unit)** |
| REC-12 | Cleanup retry | **PASS (Worker unit)** |
| REC-13 | Evidence hold | **PASS (P0-POC)** |
| REC-14 | Report during upload | **PASS (P0-POC, SQL)** `HOLD_PENDING_UPLOAD` |
| REC-15 | Report during deletion race | **PASS (P0-POC)** 1,500 races |
| REC-16 | Evidence copy failure / hash mismatch | **PASS (P0-POC, SQL)** `HASH_MISMATCH` refused |
| REC-17 | Evidence playback authorisation | Pending (P4) |
| REC-18 | Expired signed URL | **Partial**: TTL signed + capped; rejection needs real R2 (V2) |
| REC-19 | Unauthorised support access | Pending (P4) |
| REC-20 | Storage threshold reached | Pending (P4) |
| REC-21 | Room deletion finalises recording | **PASS (P0-POC)** `EGRESS_COMPLETE`, file uploaded |
| REC-22 | Format/bitrate/size measured | **PASS (P0-POC)**: stereo Opus/Ogg 33.2 kbps (D-003) |

### Payments (P5)
PAY-01 sandbox success · 02 failure · 03 pending · 04 invalid signature · 05 client price manipulation · 06 duplicate webhook · 07 delayed webhook · 08 duplicate payment · 09 captured after reservation expiry · 10 full refund · 11 partial refund (formula) · 12 excess refund rejected · 13 ledger balances · 14 settlement reconciliation — *Pending (P5)*

### Safety (P4)
SAFE-01 customer reports listener · 02 listener reports customer · 03 report during call (Shield) · 04 after call · 05 after recording expiry (accepted, evidence unavailable) · 06 evidence preservation · 07 offline report recovery · 08 future matching blocked · 09 temporary restriction · 10 appeal · 11 audit trail — *Pending (P4)*

### UI (P1–P7)
UI-01 small Android · 02 large Android · 03 supported iPhone · 04 large text · 05 screen reader · 06 offline · 07 loading · 08 empty · 09 error recovery · 10 back navigation · 11 interrupted checkout — *Pending*

### Security
SEC-01 anonymous protected access (P1) · SEC-02 cross-account access (P1) · SEC-03 client role manipulation (P1) · SEC-04 SQL injection (P1/P7) · SEC-05 stored XSS in admin (P7) · SEC-06 webhook replay — **PASS (Worker unit, HMAC nonce)**; RTC/payment webhooks Pending · SEC-07 secret leakage — **gitleaks run** (see PROGRESS) · SEC-08 unauthorised recording access (P4) · SEC-09 financial data modification (P5) · SEC-10 rate limits (P1)
