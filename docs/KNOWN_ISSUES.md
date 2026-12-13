# Known issues and limitations

## Phase 0 environment limitations
| # | Issue | Impact | Workaround / next step |
|---|---|---|---|
| K1 | `livekit.io` / `docs.livekit.io` unreachable from the build environment | LiveKit pricing and terms unverified | Founder verifies (VENDOR_COSTS) or allows the hosts |
| K2 | Docker Hub rate-limited (HTTP 429) intermittently; MinIO no longer publishes images | Slowed POC setup | LiveKit built from source; moto used as the S3 stand-in |
| K3 | moto does not enforce presigned-URL expiry; its auth mode returns 500 for presigned GETs | Expiry enforcement unproven | Verify on real R2 (V2) |
| K4 | `pg_net` unavailable locally | HTTP leg of the deadline sweeper replaced by `pg_notify` | Verify on hosted Supabase (V5) |
| K5 | Android SDK absent; iOS needs macOS | No mobile builds possible here | Founder machine or CI runners with SDKs |
| K6 | Ubuntu `postgresql-16-cron` needed a Postgres 16 minor upgrade (`undefined symbol: heap_datum_check`) | Local setup only | Keep server and extension packages in step |
| K7 | Synthetic sine-tone audio | Bitrates/sizes may differ for speech | Measure on real devices (V7) |
| K8 | Self-hosted LiveKit 1.14.0 / Egress 1.15.0, not LiveKit Cloud | Cloud defaults may differ | V1, V3, V4 |
| K9 | Flutter runs as root in the container (warning only) | None | n/a |
| K10 | `developers.cloudflare.com` is blocked by the build environment's proxy | Docs can't be read directly | Read Cloudflare's official docs source from GitHub (`cloudflare/cloudflare-docs`), recording the commit |

## Phase 1 environment limitations
| # | Issue | Impact | Workaround / next step |
|---|---|---|---|
| K11 | `public.ecr.aws` returned "Data limit exceeded"; `ghcr.io` blob host blocked | Supabase images could not be pulled from their default registries here | Pulled the same tags from Docker Hub and re-tagged locally. CI pulls from the default registries |
| K12 | Local edge-runtime container does not trust the sandbox proxy CA | Functions could not fetch npm modules (503) | `nodeModulesDir: "manual"` + `deno install`; modules read from `supabase/functions/node_modules` (gitignored) |
| K13 | `api.osv.dev` blocked by the sandbox proxy | OSV scan not run locally | Runs in CI. `deno.lock` not scanned |
| K14 | Local Kong gateway answers CORS preflights with `Access-Control-Allow-Origin: *` | The function's own CORS allow-list is unit-tested only, not proven end to end | Verify on the hosted dev project |
| K15 | No Android SDK / Xcode | No APK/IPA build, no on-device integration test | Founder machine or CI runners with SDKs |
| K16 | Admin bundle is one 757 kB chunk (223 kB gzip) | Slower first load | Route-level code splitting in a later phase |

## Product/technical limitations found
| # | Limitation | Decision ref |
|---|---|---|
| L1 | Audio-only composite egress is **stereo**; mono not selectable | D-003 — **stereo approved 2026-12-13** |
| L2 | Default composite bitrate ≈ 130 kbps; `audioBitrate: 32` must always be set | D-003 |
| L3 | Track egress follows publisher bitrate; storage not controllable | D-004 |
| L4 | LiveKit JWT leeway 60 s | D-008 |
| L5 | Deadline enforcement overrun up to ≈ 2 s (local); delivered time is capped, so billing is unaffected | D-002 |
| L6 | Cleanup Worker ≤ 12 jobs per run on the Free plan (≈ 3,456/day) | VENDOR_COSTS |
| L7 | Supabase Free pauses inactive projects; unsuitable for production | VENDOR_COSTS |
| L8 | Egress waits for a published track before ACTIVE; the media gate restricts subscription instead of publishing | D-009 / F7 |
| L9 | 2 consecutive DeleteRoom failures → 7.2–7.4 s termination lateness locally (backoff 1 s, 2 s + 2 s sweep) | D-002 / F9 |
| L10 | Admission refuses every session until a founder enters the verified LiveKit allowance and the measured R2 account usage | D-015 (fail closed by design) |
| L11 | Client IP for rate limiting = first `X-Forwarded-For` entry, which is spoofable | SECURITY F11 |
| L12 | Account deletion is request/cancel only; execution and retention rules come later | PRD §16, later phase |
