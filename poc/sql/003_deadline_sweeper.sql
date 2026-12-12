-- =============================================================================
-- Phase 0 POC — scheduler half of the deadline mechanism.
--
-- Production design (to be validated on a hosted Supabase project):
--   pg_cron job every 2 seconds -> poc.sweep_due_sessions() ->
--   pg_net HTTP POST to Edge Function `end-session` (service auth) ->
--   LiveKit RoomService.DeleteRoom -> complete_session() reconciliation.
--
-- Local POC substitute for pg_net (not installed locally): pg_notify on channel
-- 'session_deadline'; a LISTENing enforcer process performs the provider call.
-- The claim semantics are identical, so the measured latency is representative
-- of scheduler cadence + provider call, minus pg_net/Edge cold-start overhead.
-- =============================================================================

create or replace function poc.sweep_due_sessions() returns integer language plpgsql as $$
declare r record; n int := 0;
begin
  for r in select * from poc.claim_due_sessions('pg_cron', 100) loop
    perform pg_notify('session_deadline', json_build_object('session_id', r.session_id, 'reason', r.reason)::text);
    n := n + 1;
  end loop;
  return n;
end $$;
