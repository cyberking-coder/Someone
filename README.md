# someone.

**Everyone deserves to be heard.** No swiping. No dating. No judgment. Just someone who listens.

A marketplace connecting adults in India with verified, trained human listeners for private,
paid one-to-one audio conversations. Not a dating, therapy, medical or emergency service.

## Status
**Phase 0 (feasibility) complete, awaiting founder review.** No application code yet; no
infrastructure deployed; ₹0 spent. See [`docs/PROGRESS.md`](docs/PROGRESS.md).

## Documents
| Document | Purpose |
|---|---|
| [`CLAUDE.md`](CLAUDE.md) | Persistent engineering instructions |
| [`docs/PRD.md`](docs/PRD.md) | Master product requirements (authoritative) |
| [`docs/IMPLEMENTATION_PLAN.md`](docs/IMPLEMENTATION_PLAN.md) | Phases 0–8 and exit criteria |
| [`docs/PROGRESS.md`](docs/PROGRESS.md) | Phase reports |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Decisions and open founder questions |
| [`docs/TEST_CASES.md`](docs/TEST_CASES.md) | Test catalogue and results |
| [`docs/SECURITY.md`](docs/SECURITY.md) | Threats, controls, findings |
| [`docs/DEPLOYMENT.md`](docs/DEPLOYMENT.md) | Environments, runbooks (nothing deployed) |
| [`docs/VENDOR_COSTS.md`](docs/VENDOR_COSTS.md) | Verified pricing and free-tier limits |
| [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md) | Limitations |

## Layout (so far)
```text
poc/                       Phase 0 feasibility probes (not production code)
  sql/                     timer/deadline + recording lifecycle state machines, pgTAP tests
  rtc/                     LiveKit, Egress, storage, race-stress probes (Node/TS)
  livekit/                 local-only LiveKit + Egress configs
  results/                 measured outputs
workers/recording-cleanup/ Cloudflare Worker (cron) for recording deletion
.github/workflows/         CI for suites that need no vendor accounts
```
The full monorepo (`apps/mobile`, `apps/admin`, `supabase/`, …) is created in Phase 1 (PRD §5).
