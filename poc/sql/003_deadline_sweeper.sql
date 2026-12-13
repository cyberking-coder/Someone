-- =============================================================================
-- Phase 0 POC — scheduler half of the deadline mechanism (D-002).
--
-- Production design (validated on hosted Supabase only after dev credentials exist):
--   pg_cron every 2 s -> poc.sweep_due_sessions():
--       due sessions -> request_termination() (ENDING + durable job, one tx)
--       any due job  -> pg_net.http_post to Edge Function `process-termination-jobs`
--                       (signed, D-007); pg_net is asynchronous, so no transaction waits
--                       on the network
--   Edge Function -> claim_termination_jobs -> LiveKit DeleteRoom -> confirm / fail.
--
-- Local substitute for pg_net (not available locally): pg_notify('termination_jobs');
-- a LISTENing enforcer performs the same claim -> DeleteRoom -> confirm/fail sequence.
-- =============================================================================

create or replace function poc.sweep_due_sessions() returns integer language plpgsql as $$
declare n int; due int;
begin
  select count(*) into n from poc.claim_due_sessions('pg_cron', 100);
  select count(*) into due from poc.termination_jobs
   where (status = 'PENDING' and next_attempt_at <= now()) or (status = 'IN_PROGRESS' and lease_expires_at <= now());
  if due > 0 then perform pg_notify('termination_jobs', due::text); end if;
  return n;
end $$;
