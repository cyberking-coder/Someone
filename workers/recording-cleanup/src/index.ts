/**
 * someone. — recording cleanup Worker (PRD §14.9).
 *
 * Every 5 minutes:
 *   1. claim expired recordings from the backend (lease-based, SKIP LOCKED)
 *   2. per job: ask backend to CONFIRM immediately before deleting
 *      (backend refuses if an evidence hold arrived — preservation wins)
 *   3. delete the object via the R2 binding (no S3 credentials in the Worker)
 *   4. verify deletion with head()
 *   5. report the result; the backend updates metadata + writes the audit event
 *   6. failures are reported as retryable; the lease is released for a later run
 *
 * The Worker holds no database credentials and decides nothing about retention:
 * eligibility lives entirely in the backend's transactional state machine.
 * Logs contain recording UUIDs only — never object URLs or user data.
 */
import { signRequest } from './signing';

export interface Env {
  RECORDINGS: R2Bucket;
  BACKEND_URL: string; // e.g. https://<project>.supabase.co/functions/v1
  WORKER_BACKEND_SECRET: string;
  MAX_JOBS_PER_RUN?: string;
}

export interface CleanupJob {
  recording_id: string;
  bucket: string;
  object_key: string;
  lease: string;
}

export type JobOutcome = 'DELETED' | 'SKIPPED_HOLD' | 'RETRY' | 'STALE_LEASE' | 'DELETED_EVIDENCE_UNAVAILABLE';

const KEY_RE = /^recordings\/\d{4}\/\d{2}\/\d{2}\/[0-9a-f-]{36}\/[0-9a-f-]{36}\.ogg$/;

async function call<T>(env: Env, path: string, payload: unknown): Promise<T> {
  const body = JSON.stringify(payload);
  const res = await fetch(`${env.BACKEND_URL}/${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', ...(await signRequest(env.WORKER_BACKEND_SECRET, body)) },
    body,
  });
  if (!res.ok) throw new Error(`${path} HTTP ${res.status}`);
  const json = (await res.json()) as { success: boolean; data?: T; error?: { code: string } };
  if (!json.success) throw new Error(`${path} ${json.error?.code ?? 'UNKNOWN'}`);
  return json.data as T;
}

export async function processJob(env: Env, job: CleanupJob): Promise<JobOutcome> {
  // Defence in depth: never delete anything outside the recordings/ namespace.
  if (!KEY_RE.test(job.object_key)) {
    await call(env, 'complete-cleanup-job', { recording_id: job.recording_id, lease: job.lease, deleted: false, error: 'INVALID_KEY' });
    return 'RETRY';
  }
  const { confirmed } = await call<{ confirmed: boolean }>(env, 'confirm-cleanup-job', { recording_id: job.recording_id, lease: job.lease });
  if (!confirmed) return 'SKIPPED_HOLD';

  let deleted = false;
  let error: string | undefined;
  try {
    await env.RECORDINGS.delete(job.object_key);
    deleted = (await env.RECORDINGS.head(job.object_key)) === null;
    if (!deleted) error = 'STILL_PRESENT_AFTER_DELETE';
  } catch (e) {
    error = e instanceof Error ? e.name : 'R2_ERROR';
  }
  const { result } = await call<{ result: JobOutcome }>(env, 'complete-cleanup-job', {
    recording_id: job.recording_id, lease: job.lease, deleted, error,
  });
  return result;
}

export async function runCleanup(env: Env): Promise<Record<JobOutcome | 'ERROR', number>> {
  const tally: Record<JobOutcome | 'ERROR', number> = { DELETED: 0, SKIPPED_HOLD: 0, RETRY: 0, STALE_LEASE: 0, DELETED_EVIDENCE_UNAVAILABLE: 0, ERROR: 0 };
  // Free plan: 50 subrequests/invocation. 1 claim + up to 4 per job (confirm, delete, head, complete)
  // => at most 12 jobs/run. R2 binding calls are conservatively counted as subrequests.
  const limit = Math.min(Number(env.MAX_JOBS_PER_RUN ?? 12), 12);
  const { jobs } = await call<{ jobs: CleanupJob[] }>(env, 'claim-cleanup-jobs', { limit });
  for (const job of jobs) {
    try {
      tally[await processJob(env, job)]++;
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
