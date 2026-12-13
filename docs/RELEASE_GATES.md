# Production release gates (D-020)

Approved 2026-12-13. **No commercial launch until every mandatory gate passes.** A gate passes only
with recorded evidence (test output, vendor confirmation, or a signed approval document). Local
POC evidence is noted, but it does **not** pass a gate that names hosted or real-device conditions.
Claude Code cannot pass business or legal gates and will not draft substitute legal approvals.

Status: ⬜ not started · 🟨 local evidence only · 🟥 blocked · ✅ passed (with evidence link)

## Technical gates
| Gate | Status | Evidence so far | What is needed |
|---|---|---|---|
| Hosted audio calling verified | 🟨 | Local LiveKit 1.14.0: join, mutual audio, refusals (`rtc.test.ts`) | LiveKit Cloud dev project (credentials) |
| Hosted Egress-to-R2 verified | 🟥 | Local Egress 1.15.0 → moto | LiveKit Cloud + R2 dev bucket + scoped token |
| Server-authoritative expiry verified | 🟨 | Local: 200 sessions p95 1.92 s / p99 2.00 s; e2e with real media; retries | 200 hosted tests (D-002): Supabase pg_cron/pg_net/Edge + LiveKit Cloud |
| Recording readiness verified | 🟨 | Local subscription gate: 0 frames before ACTIVE (3/3 runs) | Founder acceptance of F7; Cloud Egress behaviour; real devices |
| Recording interruption recovery verified | 🟨 | Local: revoke in 70–79 ms, recovery in about 1 s; SQL pause, gap and incident | Hosted test; real-device UI |
| Recording deletion verified | 🟨 | 10,000 local races; Worker unit tests | Worker on Cloudflare with an R2 binding |
| Evidence preservation verified | 🟨 | Local copy and SHA-256 verify (moto); custody SQL | Real R2 evidence bucket; signed-URL expiry on R2 |
| RTC token replay protection verified | 🟨 | Local: no rejoin after DeleteRoom (auto-create off) | **Mandatory LiveKit Cloud proof** (D-008) |
| Payment reconciliation verified | ⬜ | — | Phase 5 (Razorpay sandbox) |
| Refunds verified | ⬜ | Ledger reversal logic only (`pilot_controls.test.sql`) | Phase 5 |
| Financial ledger balanced | 🟨 | Deferred balance trigger; append-only; D-012 table exact | Phase 5 full ledger + reconciliation |
| RLS policies tested | ⬜ | — | Phase 1 |
| Security scans completed | 🟨 | gitleaks clean; npm audit 0; OSV in CI | Phase 7 full scans (ZAP, mobile) |
| Real-device testing completed | ⬜ | — | Phase 3+ (Android/iOS devices) |
| Backup and recovery tested | ⬜ | — | Supabase plan decision; Phase 7 |

## Business gates (founder)
| Gate | Status |
|---|---|
| Listener recruitment completed | ⬜ |
| Listener training completed | ⬜ |
| Safety staffing available (10:00–22:00 IST; reports 24/7) | ⬜ |
| Customer support workflow ready | ⬜ |
| Refund policy approved | ⬜ |
| Pilot expenditure approved (₹1,000/month infra contingency; trial compensation budget) | ⬜ |

## Legal gates (qualified Indian counsel)
| Gate | Status |
|---|---|
| Recording consent approved (D-011 text, mandatory recording, withdrawal) | ⬜ |
| Data retention policy approved (24 h / 30-day review / holds) | ⬜ |
| Data processing arrangements approved (residency, subprocessors, D-014) | ⬜ |
| Age assurance approved | ⬜ |
| Marketplace payment arrangement approved (Razorpay Route) | ⬜ |
| Tax treatment approved (incl. listener payout basis, D-012) | ⬜ |
| Listener contracts approved | ⬜ |
| App store compliance reviewed | ⬜ |
