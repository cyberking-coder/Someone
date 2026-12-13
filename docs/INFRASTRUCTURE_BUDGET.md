# Infrastructure budget (D-013, D-015, D-019)

Approved 2026-12-13. Implementation: `poc/sql/005_pilot_controls.sql` (`admit_session`,
`projected_r2_bytes`, `r2_status`, `livekit_status`, `pilot_settings`). Prices: `VENDOR_COSTS.md`.

## 1. Spending rules
| Item | Rule | Status |
|---|---|---|
| Development spend | **₹0**: no LiveKit, R2, Supabase or Workers overage; no paid upgrades | In force |
| Pilot infrastructure contingency | ₹1,000/month combined (LiveKit + R2 + recording), **proposed only** | **Not activated**; needs explicit founder activation |
| Trial compensation | ₹8 per delivered trial, up to ₹160/day at 20 trials/day | **Needs a separately approved budget** before the pilot |
| Accounts | Founder-owned only; no card details; no production resources | No account has been created by engineering |
| Free allowance too small for a required test | Stop and report the exact expected cost | No such case yet |

Application-level controls are **not** vendor billing caps. R2 has no hard cap, and the
LiveKit cap behaviour is unverified.

## 2. Actual infrastructure usage to date
| Period | LiveKit | R2 | Supabase | Workers | Spend |
|---|---|---|---|---|---|
| Phase 0 (2026-12-12 → 2026-12-13) | none (self-hosted locally) | none (moto emulator) | none (local Postgres) | none (not deployed) | **₹0** |

Hosted usage starts only after the founder authorises dev accounts (D-013). From then on this table
will be updated with figures read from each vendor's dashboard, not estimates.

## 3. R2 storage guard (D-015)
Units are decimal bytes (1 GB = 10⁹ B), which is more conservative than GiB.

**Projected usage** = stored recordings (UPLOADED, VERIFIED, PRESERVATION_PENDING, PRESERVED,
DELETION_CLAIMED) + evidence copies + failed cleanups (still DELETION_COMMITTED) + **active
reservations** (sessions admitted but not yet uploaded, which covers pending uploads) + other
account-level R2 usage (`r2_other_usage_bytes`, measured from the dashboard).

| Projected usage | State | Action |
|---|---|---|
| ≥ 7 GB | WARNING | Alert operations |
| ≥ 8 GB | CRITICAL | Escalate to the founder |
| would reach 9 GB **with this session's reservation** | STOP | `admit_session` refuses new recorded sessions |
| other usage unknown | UNKNOWN_OTHER_USAGE | **Refuse** (fail closed) |

**Reservation per session:** `allowed_seconds × 5,000 B + 1 MB`, taken before the session is
accepted. A 60-minute session reserves 19 MB, against a measured 14.9 MB/h at 32 kbps stereo.
The reservation is released if the session never starts and consumed when the upload completes.

Existing calls are never interrupted, and evidence is never deleted, to save storage.

## 4. LiveKit usage guard (D-015)
**Projected minutes** = minutes used this month (from the vendor dashboard) + minutes reserved by
in-flight admissions + this session (`allowed_seconds × 3 / 60`: two participants plus Egress).

| Projected / approved allowance | State | Action |
|---|---|---|
| ≥ 70 % | WARNING | Alert |
| ≥ 85 % | ESCALATE | Founder decision |
| would reach 95 % with this session | STOP | Refuse new sessions |
| allowance not entered | ALLOWANCE_UNKNOWN | **Refuse** (fail closed) |

**Blocker:** LiveKit Cloud pricing, free allowance and minute accounting are **unverified**
(`livekit.io` is unreachable from the build environment; see `VENDOR_COSTS.md`). The allowance
must be read from the founder's own LiveKit dashboard and entered with
`set_pilot_setting(..., 'livekit_monthly_allowance_minutes', N)` by a founder or super_admin.
Until then, no hosted session can be admitted. That is deliberate.

Still to track (Phase 4/7 dashboards): participant connection minutes, Egress minutes, concurrent
rooms, recording failures, remaining free allowance, and estimated monthly charges.

## 5. Pilot limits (D-019), stored in `pilot_settings`
100 invited customers · 10 approved listeners · **5 simultaneous calls** · **20 new trials per IST
day** · **2 trials per customer** · staffed hours **10:00–22:00 IST** (D-018). Only the `founder`
or `super_admin` roles can change these, and every attempt is audited. The limits on simultaneous
calls, trials per day, trials per customer and staffed hours are enforced in `admit_session` and
tested. The customer and listener caps are enforced at invitation and approval time (Phase 1/2).

## 6. Verified free allowances used in this plan
| Vendor | Allowance | Source | Verified |
|---|---|---|---|
| Cloudflare R2 | 10 GB-month, 1 M Class A, 10 M Class B, free egress, no hard cap | Cloudflare pricing page (2026-12-12) | ✅ |
| Cloudflare Workers Free | 100k req/day, 10 ms CPU, 50 subrequests, 5 crons; **cron duration limit 15 min** | `cloudflare/cloudflare-docs` `workers/platform/limits.mdx` @ `fdfea8bce2d2` (2026-12-13) | ✅ |
| Supabase Free | 2 projects, 500 MB DB, pauses after 7 days of low activity | Supabase docs (2026-12-12) | ✅ |
| LiveKit Cloud | — | — | ❌ **unverified** |
