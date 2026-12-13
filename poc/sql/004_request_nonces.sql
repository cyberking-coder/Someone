-- =============================================================================
-- Phase 0 POC — durable, atomic replay protection for signed service requests (D-007).
-- One row per (key_id, nonce). consume_request_nonce() returns true only for the
-- first caller (INSERT .. ON CONFLICT DO NOTHING is atomic under concurrency).
-- Rows are retained >= 900 s (> the ±300 s validity window); purge removes expired rows.
-- An expired row is never "re-consumable" inside the window, because a request whose
-- timestamp is valid now cannot have been first seen more than 600 s ago.
-- =============================================================================
create schema if not exists poc;

create table if not exists poc.request_nonces (
  key_id      text not null check (key_id ~ '^(dev|test|prod)-[a-z0-9][a-z0-9-]{0,30}$'),
  nonce       uuid not null,
  first_seen  timestamptz not null default now(),
  expires_at  timestamptz not null,
  primary key (key_id, nonce)
);
create index if not exists request_nonces_expiry on poc.request_nonces(expires_at);

create or replace function poc.consume_request_nonce(p_key_id text, p_nonce uuid, p_retain_seconds int default 900)
returns boolean language plpgsql as $$
declare inserted int;
begin
  if p_retain_seconds < 600 then raise exception 'NONCE_RETENTION_TOO_SHORT' using errcode = 'P0001'; end if;
  insert into poc.request_nonces(key_id, nonce, expires_at)
  values (p_key_id, p_nonce, now() + make_interval(secs => p_retain_seconds))
  on conflict (key_id, nonce) do nothing;
  get diagnostics inserted = row_count;
  return inserted = 1;
end $$;

create or replace function poc.purge_request_nonces() returns int language sql as $$
  with d as (delete from poc.request_nonces where expires_at < now() returning 1) select count(*)::int from d
$$;
