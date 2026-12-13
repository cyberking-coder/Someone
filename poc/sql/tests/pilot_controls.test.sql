-- D-012 rounding + ledger reversals, D-015 budget guards, D-018 hours, D-019 pilot limits.
begin;
select plan(46);

-- ---- D-012 table from the founder decision ------------------------------------------------
select is((select array[listener_paise, platform_paise] from poc.split_paise(4900)),  array[3185::bigint, 1715], '₹49  -> ₹31.85 / ₹17.15');
select is((select array[listener_paise, platform_paise] from poc.split_paise(7900)),  array[5135::bigint, 2765], '₹79  -> ₹51.35 / ₹27.65');
select is((select array[listener_paise, platform_paise] from poc.split_paise(14900)), array[9685::bigint, 5215], '₹149 -> ₹96.85 / ₹52.15');
select is((select array[listener_paise, platform_paise] from poc.split_paise(29900)), array[19435::bigint, 10465], '₹299 -> ₹194.35 / ₹104.65');
select is(poc.listener_payout_paise(10), 7::bigint, '6.5 paise rounds half up to 7');
select is(poc.listener_payout_paise(1), 1::bigint, '0.65 paise rounds to 1');
select is(poc.listener_payout_paise(0), 0::bigint, 'zero');
select throws_ok('select poc.split_paise(-1)', 'P0001', null, 'negative amounts refused');
select is((select count(*)::int from generate_series(0, 200000) x
            where poc.listener_payout_paise(x) <> round(x::numeric * 65 / 100)
               or (select listener_paise + platform_paise from poc.split_paise(x)) <> x), 0,
          'exhaustive 0..₹2,000: half-up exact, shares always sum to the amount');
select is(poc.trial_payout_paise(), 800::bigint, 'trial compensation ₹8');

-- ---- ledger: recognition, idempotency, refund by reversal ----------------------------------
create temp table s as select gen_random_uuid() id;
select ok(poc.recognise_session_earnings((select id from s), 4900) is not null, 'earnings recognised');
select is(poc.recognise_session_earnings((select id from s), 4900),
          (select id from poc.ledger_transactions where idempotency_key = 'earn:' || (select id from s)), 'second recognition returns the same txn');
select is((select count(*)::int from poc.ledger_transactions where session_id = (select id from s)), 1, 'no duplicate payout');
select is(poc.apply_service_refund((select id from s), '00000000-0000-4000-8000-00000000aaaa', 1000)->>'listener_paise', '2535',
          'refund ₹10 -> eligible ₹39 -> listener ₹25.35');
select is((select sum(case direction when 'C' then amount_paise else -amount_paise end) from poc.ledger_entries e
             join poc.ledger_transactions t on t.id = e.txn_id where t.session_id = (select id from s) and account = 'listener_payable'),
          2535::numeric, 'net listener payable after reversal');
select is((select count(*)::int from poc.ledger_transactions where session_id = (select id from s) and kind = 'EARNING_REVERSED'), 1, 'reversal entry, not mutation');
select ok((poc.apply_service_refund((select id from s), '00000000-0000-4000-8000-00000000aaaa', 1000)->>'replayed')::boolean, 'refund replay is harmless');
select throws_ok(format($$select poc.apply_service_refund('%s', gen_random_uuid(), 999999)$$, (select id from s)), 'P0001', null, 'refund cannot exceed eligible');
select throws_ok('update poc.ledger_entries set amount_paise = 1', 'P0001', null, 'ledger entries are append-only');
select throws_ok('delete from poc.ledger_transactions', 'P0001', null, 'ledger transactions are append-only');
set constraints all immediate;
select throws_ok($$with t as (insert into poc.ledger_transactions(idempotency_key, kind) values ('bad', 'X') returning id)
                  insert into poc.ledger_entries(txn_id, account, direction, amount_paise) select id, 'a', 'D', 5 from t$$,
                 'P0001', null, 'unbalanced transaction rejected');
set constraints all deferred;

-- ---- D-019 settings authority ------------------------------------------------------------
select is(poc.set_pilot_setting(gen_random_uuid(), 'admin', 'max_simultaneous_calls', 50), 'NOT_AUTHORISED', 'ordinary admin cannot change limits');
select is(poc.setting('max_simultaneous_calls'), 5::bigint, 'limit unchanged');
select is((select outcome from poc.pilot_settings_audit order by id desc limit 1), 'NOT_AUTHORISED', 'refused attempt audited');

-- ---- admission: fail closed on unknown inputs -----------------------------------------------
create temp table k as select '2026-12-14 12:00:00+05:30'::timestamptz noon, gen_random_uuid() cust;
select is(poc.admit_session(gen_random_uuid(), (select cust from k), false, 600, (select noon from k)), 'RTC_BUDGET_ALLOWANCE_UNKNOWN', 'unverified LiveKit allowance -> refuse');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'livekit_monthly_allowance_minutes', 10000);
select is(poc.admit_session(gen_random_uuid(), (select cust from k), false, 600, (select noon from k)), 'STORAGE_USAGE_UNKNOWN', 'unmeasured R2 account usage -> refuse');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'r2_other_usage_bytes', 0);
select is(poc.admit_session('00000000-0000-4000-8000-000000000a01', (select cust from k), false, 600, (select noon from k)), 'ADMITTED', 'admitted at noon IST');
select is((select reserved_bytes from poc.storage_reservations where session_id = '00000000-0000-4000-8000-000000000a01'), 4000000::bigint, 'storage reserved for the whole session up front');
select is(poc.admit_session('00000000-0000-4000-8000-000000000a01', (select cust from k), false, 600, (select noon from k)), 'ALREADY_ADMITTED', 'idempotent');

-- ---- D-018 hours -----------------------------------------------------------------------------
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, '2026-12-14 09:59:00+05:30'), 'OUTSIDE_STAFFED_HOURS', 'before 10:00 IST refused');
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 900, '2026-12-14 21:50:00+05:30'), 'OUTSIDE_STAFFED_HOURS', 'session that would run past 22:00 IST refused');

-- ---- D-019 concurrency and trials ------------------------------------------------------------
select poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, (select noon from k)) from generate_series(1, 4);
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, (select noon from k)), 'CAPACITY_FULL', '6th simultaneous call refused');
update poc.session_admissions set status = 'DONE';
select is(poc.admit_session('00000000-0000-4000-8000-000000000b01', (select cust from k), true, 180, (select noon from k)), 'ADMITTED', 'trial 1');
select poc.release_admission('00000000-0000-4000-8000-000000000b01', true);   -- consent declined: trial restored
select is((select status from poc.storage_reservations where session_id = '00000000-0000-4000-8000-000000000b01'), 'RELEASED', 'storage released on decline');
select is(poc.admit_session(gen_random_uuid(), (select cust from k), true, 180, (select noon from k)), 'ADMITTED', 'restored trial does not count');
update poc.session_admissions set status = 'DONE' where status = 'ACTIVE';
select is(poc.admit_session(gen_random_uuid(), (select cust from k), true, 180, (select noon from k)), 'ADMITTED', 'trial 2');
update poc.session_admissions set status = 'DONE' where status = 'ACTIVE';
select is(poc.admit_session(gen_random_uuid(), (select cust from k), true, 180, (select noon from k)), 'TRIAL_CUSTOMER_LIMIT', '3rd trial for one customer refused');
do $$ begin for i in 1..18 loop
  perform poc.admit_session(gen_random_uuid(), gen_random_uuid(), true, 180, '2026-12-14 12:00:00+05:30');
  update poc.session_admissions set status = 'DONE' where status = 'ACTIVE';
end loop; end $$;
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), true, 180, (select noon from k)), 'TRIAL_DAILY_LIMIT', '21st trial of the IST day refused');
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), true, 180, '2026-12-15 12:00:00+05:30'), 'ADMITTED', 'daily trial limit resets on the next IST day');
update poc.session_admissions set status = 'DONE' where status = 'ACTIVE';

-- ---- D-015 R2 thresholds (projected, counting reservations) ----------------------------------
create temp table base as select projected - other_usage as b from poc.projected_r2_bytes();
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'r2_other_usage_bytes', 7000000000 - (select b from base));
select is(poc.r2_status(), 'WARNING', '7 GB projected -> WARNING');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'r2_other_usage_bytes', 8000000000 - (select b from base));
select is(poc.r2_status(), 'CRITICAL', '8 GB projected -> CRITICAL');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'r2_other_usage_bytes', 9000000000 - (select b from base) - 3000000);
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, (select noon from k)), 'STORAGE_BUDGET_STOP',
          'refused when the reservation would bring projected usage to 9 GB (before the bucket reaches it)');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'r2_other_usage_bytes', 0);

-- ---- D-015 LiveKit thresholds -------------------------------------------------------------------
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'livekit_used_minutes_this_month', 7000);
select is(poc.livekit_status(), 'WARNING', '70% -> WARNING');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'livekit_used_minutes_this_month', 8500);
select is(poc.livekit_status(), 'ESCALATE', '85% -> ESCALATE');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'livekit_used_minutes_this_month', 9480);
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, (select noon from k)), 'RTC_BUDGET_STOP',
          'refused when the session would push projected usage to 95%');
select poc.set_pilot_setting(gen_random_uuid(), 'founder', 'livekit_used_minutes_this_month', 9300);
select poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 3600, (select noon from k));   -- reserves 180 min, still ACTIVE
select is(poc.admit_session(gen_random_uuid(), gen_random_uuid(), false, 600, (select noon from k)), 'RTC_BUDGET_STOP',
          'minutes reserved by in-flight sessions count toward the projection');

select * from finish();
rollback;
