-- Upload through public.insert_measurements (CLAUDE.md §7).
--
-- Household A: Anna (1111...), station A (5a00...) with station user aaaa...
-- Household B: station B (5b00...) with station user bbbb...
begin;
create extension if not exists pgtap with schema extensions;

-- Start from an empty database, independent of seed.sql (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

select plan(9);

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'anna@example.test'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'station-a@example.test'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'station-b@example.test');

do $$
declare
  v_a uuid := private.create_household('Household A');
  v_b uuid := private.create_household('Household B');
begin
  insert into public.profiles (id, household_id, display_name) values
    ('11111111-1111-1111-1111-111111111111', v_a, 'Anna');
  insert into public.stations (id, household_id, name, station_user_id) values
    ('5a000000-0000-0000-0000-00000000000a', v_a, 'Station A', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
    ('5b000000-0000-0000-0000-00000000000b', v_b, 'Station B', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
end;
$$;

-- ---------------------------------------------------------------------------
-- Station user A
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "role": "authenticated"}', true);

select is(
  public.insert_measurements('5a000000-0000-0000-0000-00000000000a', $$[
    {"measured_at": "2026-12-12T20:00:00+00:00", "temperature": 3.1, "humidity": 80.2, "pressure": 961.0},
    {"measured_at": "2026-12-12T20:01:00+00:00", "temperature": 3.0, "humidity": 80.5, "pressure": 961.0},
    {"measured_at": "2026-12-12T20:02:00.123456+00:00", "temperature": 2.9, "humidity": 80.9, "pressure": 961.1}
  ]$$),
  3, 'the station user uploads a batch and gets the number of new readings');

select is(
  public.insert_measurements('5a000000-0000-0000-0000-00000000000a', $$[
    {"measured_at": "2026-12-12T20:01:00+00:00", "temperature": 3.0, "humidity": 80.5, "pressure": 961.0},
    {"measured_at": "2026-12-12T20:02:00.123456+00:00", "temperature": 2.9, "humidity": 80.9, "pressure": 961.1},
    {"measured_at": "2026-12-12T20:03:00+00:00", "temperature": 2.9, "humidity": 81.0, "pressure": 961.1}
  ]$$),
  1, 'readings that were already uploaded are ignored');

select throws_ok(
  $$select public.insert_measurements('5b000000-0000-0000-0000-00000000000b',
      '[{"measured_at": "2026-12-12T20:00:00+00:00", "temperature": 3, "humidity": 80, "pressure": 961}]')$$,
  '42501', null, 'the station user cannot upload for another station');

select throws_ok(
  $$select public.insert_measurements('5a000000-0000-0000-0000-00000000000a',
      '[{"measured_at": "2026-12-12T21:00:00+00:00", "temperature": 120, "humidity": 80, "pressure": 961}]')$$,
  '23514', null, 'values outside the sensor range reject the batch');

select is_empty('select * from public.measurements',
  'the station user still cannot read measurements');

-- Documents why the function exists: the Data API adds a conflict target, and with it
-- Postgres applies the SELECT policies, which the station user does not pass.
select throws_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-12-12T20:00:00+00:00', 3.1, 80.2, 961.0)
    on conflict (station_id, measured_at) do nothing$$,
  '42501', null, 'a direct upsert with conflict target is rejected for the station user');

-- ---------------------------------------------------------------------------
-- Anna and anon
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select throws_ok(
  $$select public.insert_measurements('5a000000-0000-0000-0000-00000000000a',
      '[{"measured_at": "2026-12-12T22:00:00+00:00", "temperature": 3, "humidity": 80, "pressure": 961}]')$$,
  '42501', null, 'household members cannot upload measurements');

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role": "anon"}', true);

select throws_ok(
  $$select public.insert_measurements('5a000000-0000-0000-0000-00000000000a', '[]')$$,
  '42501', null, 'anon cannot call the upload function');

-- ---------------------------------------------------------------------------
-- Result (as postgres)
-- ---------------------------------------------------------------------------
reset role;

select results_eq(
  $$select count(*)::int, bool_and(received_at is not null)
      from public.measurements
     where station_id = '5a000000-0000-0000-0000-00000000000a'$$,
  $$values (4, true)$$,
  'four readings stored, each with received_at');

select * from finish();
rollback;
