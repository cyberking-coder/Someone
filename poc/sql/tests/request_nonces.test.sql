begin;
select plan(8);
select ok(poc.consume_request_nonce('dev-2026-12', '11111111-1111-4111-8111-111111111111'), 'first use accepted');
select ok(not poc.consume_request_nonce('dev-2026-12', '11111111-1111-4111-8111-111111111111'), 'replay refused');
select ok(poc.consume_request_nonce('dev-2027-01', '11111111-1111-4111-8111-111111111111'), 'nonce scoped per key id');
select ok((select expires_at - first_seen >= interval '10 minutes' from poc.request_nonces
            where key_id = 'dev-2026-12' and nonce = '11111111-1111-4111-8111-111111111111'), 'retained at least 10 minutes');
select throws_ok($$select poc.consume_request_nonce('dev-2026-12', gen_random_uuid(), 60)$$, 'P0001', null, 'retention below 10 min refused');
select throws_ok($$select poc.consume_request_nonce('DEV KEY', gen_random_uuid())$$, '23514', null, 'malformed key id refused');
update poc.request_nonces set expires_at = now() - interval '1 second' where key_id = 'dev-2027-01';
select ok(poc.purge_request_nonces() >= 1, 'purge runs');
select ok(not exists(select 1 from poc.request_nonces where key_id = 'dev-2027-01')
          and exists(select 1 from poc.request_nonces where key_id = 'dev-2026-12'), 'purge removed the expired row and kept the live one');
select * from finish();
rollback;
