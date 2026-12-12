# Phase 0 feasibility proofs-of-concept

**Not production code.** These probes answer the Phase 0 questions in PRD §30 using
local infrastructure only. Nothing here was deployed and no billable resource was
created. Results: `docs/PROGRESS.md` (Phase 0 report) and `poc/results/`.

| Probe | Location | What it proves |
|---|---|---|
| Session timer + deadline (SQL) | `sql/001_session_deadline.sql` | Server-clock timer, pause on disconnect, 60 s/120 s reconnection grace, SKIP LOCKED claim, delivered ≤ allowed |
| Recording lifecycle (SQL) | `sql/002_recording_lifecycle.sql` | Lease→confirm→delete→complete protocol, evidence holds win, PII-free keys, hash-verified preservation |
| pg_cron sweeper (SQL) | `sql/003_deadline_sweeper.sql` | Sub-minute scheduler → claim → notify enforcer |
| LiveKit audio | `rtc/src/livekit.ts`, `rtc/test/rtc.test.ts` | Scoped audio-only tokens, 2-person rooms, refusals, webhooks, DeleteRoom termination |
| Deadline end-to-end | `rtc/test/deadline.test.ts` | pg_cron(2 s) → DeleteRoom with no client cooperation; reconnection pause/resume |
| Race stress | `rtc/test/db-race.test.ts` | Concurrent workers vs Safety Shield holds on real Postgres connections |
| Egress → S3 | `rtc/test/egress.test.ts` | OGG/Opus format, channels, bitrate, size, startup latency, finalisation on room deletion |
| Storage ops | `rtc/src/storage.ts`, `rtc/test/storage.test.ts` | Key shape, trusted SHA-256, evidence copy + verify, delete + verify, 60 s signed URLs |
| Cleanup Worker | `../workers/recording-cleanup` | Cron Worker, R2 binding, HMAC-signed backend calls with replay protection |

## Local stand-ins (and their limits)
- **LiveKit server 1.14.0** built from source (`github.com/livekit/livekit`), self-hosted locally.
  LiveKit **Cloud** behaviour, quotas and pricing are *not* proven by this.
- **LiveKit Egress** (`livekit/egress:latest` Docker image), self-hosted. LiveKit Cloud Egress
  may differ in defaults and is billed separately.
- **moto** (Python S3 emulator) stands in for Cloudflare R2. It does **not** enforce signed-URL
  expiry, and its auth mode returns 500 on presigned URLs. R2-specific behaviour is listed under
  "Pending real-vendor verification" in `docs/PROGRESS.md`.
- **pg_net** was not available locally; the sweeper uses `pg_notify` + a listening enforcer
  in its place. Claim semantics are identical.
- Audio is **synthetic sine tones** (440/660 Hz). Speech bitrates on real devices must be measured.

## Reproduce
Prerequisites: Docker, Node 22, Postgres 16 with `postgresql-16-pgtap` and `postgresql-16-cron`
(`cron.use_background_workers = on`, `cron.database_name = 'someone_poc'`), ffprobe, Go ≥ 1.26 (to build LiveKit).

```bash
# 1. Postgres
createdb someone_poc
psql someone_poc -c 'create extension pgtap; create extension pg_cron;'
for f in poc/sql/0*.sql; do psql someone_poc -v ON_ERROR_STOP=1 -f "$f"; done
pg_prove -d someone_poc poc/sql/tests/*.test.sql

# 2. S3 emulator (R2 stand-in)
python3 -m venv .venv && .venv/bin/pip install "moto[server]"
.venv/bin/moto_server -H 127.0.0.1 -p 9000 &

# 3. LiveKit + Redis + Egress (local only)
docker run -d --name poc-redis --network host redis:7-alpine
livekit-server --config poc/livekit/livekit-dev.yaml &
docker run -d --name poc-egress --network host --cap-add SYS_ADMIN \
  -e EGRESS_CONFIG_FILE=/cfg/egress.yaml \
  -v "$PWD/poc/livekit/egress-dev.yaml:/cfg/egress.yaml:ro" livekit/egress:latest

# 4. Tests
cd poc/rtc && npm ci
node --test --import tsx test/storage.test.ts
node --test --test-concurrency=1 --import tsx test/rtc.test.ts      # ~75 s (token leeway wait)
node --test --import tsx test/deadline.test.ts
node --test --import tsx test/db-race.test.ts
node --test --import tsx test/egress.test.ts                        # ~2 min
cd ../../workers/recording-cleanup && npm ci && npm test && npm run typecheck
```

The credentials in `poc/livekit/*.yaml` and the test defaults are **local-only dummy values**
for a server bound to 127.0.0.1. They are not secrets and must never be reused anywhere.
