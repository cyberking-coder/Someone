# Deployment

**Nothing has been deployed.** Phase 1 runs only on the local Supabase CLI stack (see README
"Local development"). No vendor account, bucket, Worker, project or billable resource has
been created. Every step below requires explicit founder approval, and all accounts must be
**owned by the founder** (PRD §32), with engineering access granted via scoped credentials.

## 1. Environments
| Env | Purpose | Providers |
|---|---|---|
| local | Development, automated tests | Supabase CLI local stack, fake providers, local LiveKit/moto for probes |
| development | Integration with real sandboxes | Supabase Free project, LiveKit Cloud (free tier, if terms allow), R2 `*-dev` buckets, Razorpay **test mode** |
| staging | Pre-release verification | Mirrors production config, separate credentials |
| production | Pilot | Paid plans as approved; fake providers refused at config validation |

## 2. Account and resource checklist (founder-owned)
- [ ] GitHub org/repo ownership and branch protection (required checks, manual production approval)
- [ ] Supabase org → dev project (Free). Production plan decision later (Free pauses; see VENDOR_COSTS)
- [ ] Cloudflare account → R2 enabled → private buckets `someone-call-recordings-dev`, `someone-safety-evidence-dev`
      (later `someone-call-recordings-prod`, `someone-safety-evidence-prod`). Confirm the account is **not** on the
      legacy Workers "Bundled" usage model (it has no cron duration limit; D-005 commit lease relies on 15 min).
      **Do not** enable r2.dev public URLs or custom domains on these buckets.
- [ ] R2 API tokens: (a) Egress writer: Object Write, recordings-dev only; (b) evidence copier;
      (c) playback signer: Object Read, evidence-dev only
- [ ] LiveKit Cloud project (dev). Disable room auto-create if available. Webhook URL → Supabase `rtc-webhook`.
- [ ] Razorpay test-mode keys (live mode blocked until PRD §24 gates pass)
- [ ] Firebase project (FCM only)
- [ ] Apple Developer / Google Play accounts (later; fees to be verified)

## 3. Phase 0 completion: real-vendor verification runbook (V1–V7)
Run after founder approval of Q4 and with dev credentials in a local `.env` (never committed):
```bash
# V2 storage behaviour against real R2 (all assertions become strict when R2_ENDPOINT is set)
export R2_ENDPOINT=https://<account>.r2.cloudflarestorage.com R2_ACCESS_KEY_ID=... R2_SECRET_ACCESS_KEY=...
cd poc/rtc && node --test --import tsx test/storage.test.ts
# V1/V3/V4 LiveKit Cloud + Cloud Egress -> R2
export LIVEKIT_URL=wss://<project>.livekit.cloud LIVEKIT_API_KEY=... LIVEKIT_API_SECRET=...
node --test --import tsx test/egress.test.ts      # webhook assertions need a public HTTPS URL; see note
```
Note: Cloud webhooks cannot reach `127.0.0.1`. For V4, point the project webhook at a temporary
dev Edge Function and inspect its logs. V5 needs a hosted Supabase project with `pg_cron` and
`pg_net` enabled. V6 needs `wrangler deploy` (dev account) and `wrangler secret put WORKER_BACKEND_SECRET`, with
`WORKER_KEY_ID=dev-<label>`. Dev and prod secrets must differ (D-007). The backend verifier needs
the nonce table (`poc/sql/004_request_nonces.sql`).
H1 (D-002): run the 200-test hosted expiry matrix with pg_cron `'2 seconds'` and pg_net → Edge →
DeleteRoom, recording p50/p95/p99/max. H2 (D-008): after DeleteRoom on LiveKit Cloud, rejoin with
the old (still valid) token must fail. H3 (D-009): run `poc/rtc/test/gate.test.ts` against Cloud.
Before any hosted session can be admitted, a founder must enter the verified LiveKit allowance and
the measured R2 usage (`set_pilot_setting`), because admission fails closed (D-015).
Set `WRANGLER_SEND_METRICS=false` to disable telemetry.

## 4. Planned deployment procedure (later phases)
1. Migrations: `supabase db push` to staging → pgTAP against staging → production with manual approval.
2. Edge Functions: `supabase functions deploy <name>`; secrets via `supabase secrets set`.
3. Worker: `wrangler deploy --env production` after staging verification.
4. Admin: Cloudflare Pages from `main`, with production deploy gated by manual approval.
5. Mobile: manual builds and store submission by the founder. CI never publishes apps.

## 5. Rollback
- Migrations: forward-fix migrations only. Never edit an applied migration. Take a backup before each production migration.
- Edge Functions / Worker / Pages: redeploy the previous tagged version.
- Emergency switches (feature flags, PRD §21.5) disable new sessions, recordings or checkout
  without erasing entitlements or evidence.

## 6. Backup and recovery
To be defined and **drilled** in Phase 7 (plan-dependent: Supabase backups/PITR availability must be verified).
