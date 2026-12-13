# Vendor costs, free-tier limits and commercial terms

**Verification date:** 2026-12-12. Prices change. Re-verify before every approval decision.
Legend: ✅ verified from the vendor's own published page or docs · ⚠️ third-party or secondary
source only, **not verified** · ❓ not yet researched.

No paid plan has been activated and no vendor account has been created by engineering.

## Summary
| Vendor | Use | Free allowance | Commercial use on free tier? | Status |
|---|---|---|---|---|
| Cloudflare R2 | Recordings + evidence | 10 GB-month Standard, 1 M Class A, 10 M Class B ops/month, zero egress | Yes, but **no hard spending cap**: usage beyond free is billed | ✅ |
| Cloudflare Workers | Cleanup cron | 100k req/day, 10 ms CPU/invocation, 5 cron triggers/account, 50 subrequests/invocation | Yes, but limits must fit (see below) | ✅ |
| Cloudflare Pages | Admin hosting | ❓ | ❓ | ❓ |
| Supabase | DB, Auth, Edge Functions | 2 projects, 500 MB DB/project, 500k Edge invocations, **paused after 7 days of low activity** | Pausing makes Free unsuitable for production. Pro plan cost ❓ | ✅ (limits) |
| LiveKit Cloud | Audio + Egress | Reported: "Build" $0/month, ~5,000 WebRTC min, 50 GB bandwidth, limited concurrency | **Unknown.** Egress/recording rate **unknown** | ⚠️ |
| Razorpay | Payments | n/a (per-transaction) | Requires merchant onboarding; Route eligibility unknown | ⚠️ partial |
| Firebase Cloud Messaging | Push | Believed no-cost | ❓ | ❓ |
| Apple Developer Program | iOS distribution | Paid annual fee | n/a | ❓ |
| Google Play Console | Android distribution | One-time fee | n/a | ❓ |
| SMS OTP provider | Phone auth (later) | **Never assumed free** | n/a | ❓ not selected |
| Sentry | Errors (optional) | ❓ | ❓ privacy review needed | ❓ |
| GitHub Actions | CI | ❓ depends on repo visibility/plan | ❓ | ❓ |

## Details

### Cloudflare R2 ✅
- Free per month: 10 GB-month Standard storage, 1,000,000 Class A, 10,000,000 Class B. Free tier
  does **not** apply to Infrequent Access. Egress is free. DeleteObject is free.
- Paid (Standard): $0.015/GB-month, $4.50 per million Class A, $0.36 per million Class B.
- Sources: <https://developers.cloudflare.com/r2/pricing/>, <https://www.cloudflare.com/en-in/rates/>
- **No hard billing cap.** The D-015 application thresholds (7 GB warning, 8 GB critical, stop new
  recorded sessions at a *projected* 9 GB) are therefore mandatory. They are implemented in
  `poc/sql/005_pilot_controls.sql`.

**Projection from Phase 0 measurements** (composite, 32 kbps stereo ≈ 14.9 MB/recorded hour, 24 h retention):
| Recorded hours/day | Peak stored (normal recordings) | % of 10 GB free |
|---|---|---|
| 50 | ≈ 0.75 GB | 7.5 % |
| 200 | ≈ 3.0 GB | 30 % |
| 470 | ≈ 7.0 GB (warning threshold) | 70 % |
Preserved evidence (30 days+) adds to this and must be tracked separately. Class A ops: each
recording costs a handful of writes (multipart part count depends on Egress), well below 1 M/month at pilot scale.
**Caveat:** synthetic tones, not real speech. Re-measure on devices.

### Cloudflare Workers ✅
- Free: 100,000 requests/day, 10 ms CPU per invocation (network wait excluded), 5 Cron Triggers per
  account, 50 subrequests per invocation, 128 MB memory.
- Source: <https://developers.cloudflare.com/workers/platform/limits/>
- Design impact: the cleanup Worker caps itself at **12 jobs per run** (1 + 4 × 12 = 49 subrequests),
  about 3,456 deletions/day at a 5-minute cadence. Batch confirm/complete endpoints would raise this
  if needed. **Cron Trigger duration limit: 15 min** (Free and Paid). Verified 2026-12-13 from Cloudflare's
  docs source (`cloudflare/cloudflare-docs` `src/content/docs/workers/platform/limits.mdx` @ `fdfea8bce2d2`).
  The legacy Bundled plan has no limit.

### Supabase ✅ (limits) / ❓ (paid pricing)
- Free: 2 active projects, 500 MB database per project, 500k Edge Function invocations/month
  (one source says this is org-wide, so re-verify). Free projects are **paused after 7 days of low
  activity** and can be restored within 90 days.
- Sources: <https://supabase.com/docs/guides/platform/free-project-pausing>, <https://supabase.com/pricing>
- **Implication:** Free is acceptable for development, but **not for a commercial production service**.
  A pg_cron job every 2 s would generate continuous activity, but relying on that to avoid pausing is
  not an acceptable production strategy. Production requires founder approval of a paid plan (cost to verify).
- Edge Function invocations from the 2 s deadline sweeper: pg_cron itself is not an invocation. A
  `pg_net` call happens **only when a session is due**, so invocations scale with sessions, not with time.

### LiveKit Cloud ⚠️ NOT VERIFIED
`livekit.io` and `docs.livekit.io` are **not reachable from this build environment**, so the official
pricing page could not be read. Third-party pages dated Oct–Nov 2026 report:
- "Build" plan: $0/month, ~5,000 WebRTC minutes, 50 GB downstream bandwidth, concurrency limits,
  no card required; overage behaviour reported inconsistently (hard cap vs. not listed).
- "Ship" $50/month, "Scale" $500/month.
- Egress/recording is billed separately, at a rate **not confirmed** by any source found.
- Sources (unverified): <https://micdrop.dev/blog/livekit-pricing>,
  <https://www.forasoft.com/blog/article/livekit-vs-agora-cost-analysis>
**Founder action:** read <https://livekit.io/pricing> and the LiveKit Cloud terms. Confirm (a) whether
Build may be used commercially, (b) audio-only composite egress price per minute, (c) WebRTC minute
accounting (per participant?), (d) region options for India, (e) whether room auto-create can be
disabled. Until confirmed, LiveKit cost is the **largest unknown** in the budget.
Self-hosting LiveKit + Egress (proven locally in Phase 0) is a fallback but needs a server, which is a cost.

### Razorpay ⚠️ partial
- Official Route docs give a worked example: 2 % payment pricing plan plus a **0.25 % transfer fee
  on the transferred amount + 18 % GST**. Linked accounts require seller onboarding (bank details,
  KYC). Eligibility criteria for marketplace/Route were **not found** in public docs.
- Sources: <https://razorpay.com/docs/payments/route/transfer-fees-example.md>,
  <https://razorpay.com/docs/payments/route/>
- **Founder action:** confirm merchant category acceptance for this service, Route eligibility, the
  actual MDR, and settlement timelines with Razorpay directly.

### Not yet researched ❓
FCM, Apple Developer Program, Google Play Console fees, Cloudflare Pages limits, SMS OTP providers,
Sentry, GitHub Actions minutes. To be verified before Phase 1 setup (Pages, Actions) and Phase 6
(FCM) and before store submission. **No figure is assumed here.**

## Phase 0 expenditure
**₹0** (2026-12-12 to 2026-12-13). All work used local open-source software in the cloud development
container. No vendor account was created. See `INFRASTRUCTURE_BUDGET.md` for the D-015 guards.
