/**
 * someone. — recording cleanup Worker (PRD §14.9 as amended by D-005/D-006/D-007).
 *
 * Every 5 minutes:
 *   1. claim expired recordings from the backend: each job carries a fencing token and
 *      a phase (DELETE | RESUME | VERIFY_ONLY)
 *   2. DELETE: confirm (commit) immediately before deleting; anything but COMMITTED -> skip
 *   3. delete via the R2 binding (DELETE / RESUME only; VERIFY_ONLY never deletes)
 *   4. verify with head()
 *   5. complete(fence, object_present). The backend decides DELETED / PRESERVATION_PENDING /
 *      RETRY / DELETED_EVIDENCE_UNAVAILABLE and writes the audit event.
 *
 * Rules (see docs/RECORDING_LIFECYCLE.md):
 *  * object_present is reported only from a head() that follows a delete call which
 *    returned. If delete or head throws, NOTHING is reported: the commit lease expires and
 *    the row is re-claimed as RESUME / VERIFY_ONLY. "Unknown" is never reported as a fact.
 *  * No delete starts after MAX_RUN_MS. The backend's commit lease (960 s) is longer than
 *    both this budget and the platform's invocation limit, so no stale delete can land
 *    after the row has been re-claimed.
 *  * The Worker holds no database credentials and no S3 keys; it only has the R2 binding
 *    for the recordings bucket. Logs carry recording UUIDs only, never object keys or URLs.
 */
import { signRequest } from './signing';

export interface Env {
  RECORDINGS: R2Bucket;
  BACKEND_URL: string; // e.g. https://<project>.supabase.co/functions/v1
  WORKER_KEY_ID: string; // e.g. dev-2026-12
  WORKER_BACKEND_SECRET: string;
  MAX_JOBS_PER_RUN?: string;
}

export type Phase = 'DELETE' | 'RESUME' | 'VERIFY_ONLY';
export interface CleanupJob {
  recording_id: string;
  bucket: string;
  object_key: string;
  fence: string; // bigint as decimal string
  phase: Phase;
}

export type JobOutcome =
  | 'DELETED' | 'DELETED_EVIDENCE_UNAVAILABLE' | 'PRESERVATION_PENDING' | 'RETRY'
  | 'SKIPPED' | 'DEFERRED' | 'INVALID_KEY' | 'STALE_FENCE';

const KEY_RE = /^recordings\/\d{4}\/\d{2}\/\d{2}\/[0-9a-f-]{36}\/[0-9a-f-]{36}\.ogg$/;
export const MAX_RUN_MS = 120_000;

async function call<T>(env: Env, path: string, payload: unknown): Promise<T> {
  const body = JSON.stringify(payload);
  const url = `${env.BACKEND_URL}/${path}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      ...(await signRequest({ keyId: env.WORKER_KEY_ID, secret: env.WORKER_BACKEND_SECRET, method: 'POST', url, body })),
    },
    body,
  });
  if (!res.ok) throw new Error(`${path} HTTP ${res.status}`);
  const json = (await res.json()) as { success: boolean; data?: T; error?: { code: string } };
  if (!json.success) throw new Error(`${path} ${json.error?.code ?? 'UNKNOWN'}`);
  return json.data as T;
}

const complete = (env: Env, job: CleanupJob, object_present: boolean, error?: string) =>
  call<{ result: JobOutcome }>(env, 'complete-cleanup-job', { recording_id: job.recording_id, fence: job.fence, object_present, error })
    .then((r) => r.result);

export async function processJob(env: Env, job: CleanupJob, deadline: number, now: () => number = Date.now): Promise<JobOutcome> {
  // Defence in depth (the DB also enforces the key shape): never touch anything else.
  if (!KEY_RE.test(job.object_key)) return 'INVALID_KEY';

  if (job.phase === 'VERIFY_ONLY') {
    let present: boolean;
    try { present = (await env.RECORDINGS.head(job.object_key)) !== null; } catch { return 'DEFERRED'; }
    return complete(env, job, present);
  }

  if (job.phase === 'DELETE') {
    const { result } = await call<{ result: string }>(env, 'confirm-cleanup-job', { recording_id: job.recording_id, fence: job.fence });
    if (result !== 'COMMITTED') return result === 'STALE_FENCE' ? 'STALE_FENCE' : 'SKIPPED';
  }
  if (now() > deadline) return 'DEFERRED'; // committed; RESUME after lease expiry

  try {
    await env.RECORDINGS.delete(job.object_key);
  } catch {
    return 'DEFERRED'; // outcome unknown: report nothing
  }
  let present: boolean;
  try { present = (await env.RECORDINGS.head(job.object_key)) !== null; } catch { return 'DEFERRED'; }
  return complete(env, job, present, present ? 'STILL_PRESENT_AFTER_DELETE' : undefined);
}

export async function runCleanup(env: Env, now = Date.now): Promise<Record<JobOutcome | 'ERROR', number>> {
  const tally: Record<JobOutcome | 'ERROR', number> = {
    DELETED: 0, DELETED_EVIDENCE_UNAVAILABLE: 0, PRESERVATION_PENDING: 0, RETRY: 0,
    SKIPPED: 0, DEFERRED: 0, INVALID_KEY: 0, STALE_FENCE: 0, ERROR: 0,
  };
  const deadline = now() + MAX_RUN_MS;
  // Free plan: 50 subrequests/invocation. 1 claim + up to 4 per job (confirm, delete, head, complete)
  // => at most 12 jobs/run. R2 binding calls are conservatively counted as subrequests.
  const limit = Math.min(Number(env.MAX_JOBS_PER_RUN ?? 12), 12);
  const { jobs } = await call<{ jobs: CleanupJob[] }>(env, 'claim-cleanup-jobs', { limit });
  for (const job of jobs) {
    try {
      const outcome = await processJob(env, job, deadline, now);
      tally[outcome]++;
      if (outcome === 'INVALID_KEY') console.error(JSON.stringify({ msg: 'cleanup_invalid_key', recording_id: job.recording_id }));
    } catch (e) {
      tally.ERROR++;
      console.error(JSON.stringify({ msg: 'cleanup_job_failed', recording_id: job.recording_id, error: e instanceof Error ? e.message : 'unknown' }));
    }
  }
  console.log(JSON.stringify({ msg: 'cleanup_run', ...tally }));
  return tally;
}

export default {
  async scheduled(_event: ScheduledController, env: Env, ctx: ExecutionContext) {
    ctx.waitUntil(runCleanup(env));
  },
} satisfies ExportedHandler<Env>;
