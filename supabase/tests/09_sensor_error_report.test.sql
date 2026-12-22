-- The station reports a failing sensor through public.report_sensor_error (CLAUDE.md §4, §7).
--
-- Household A: Anna (1111...), station A (5a00...) with station user aaaa...
-- Household B: Carla (3333...), station B (5b00...) with station user bbbb...
begin;
create extension if not exists pgtap with schema extensions;

-- Start from an empty database, independent of seed.sql (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

select plan(9);

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'anna@example.test'),
  ('33333333-3333-3333-3333-333333333333', 'carla@example.test'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'station-a@example.test'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'station-b@example.test');

do $$
declare
  v_a uuid := private.create_household('Household A');
  v_b uuid := private.create_household('Household B');
begin
  insert into public.profiles (id, household_id, display_name) values
    ('11111111-1111-1111-1111-111111111111', v_a, 'Anna'),
    ('33333333-3333-3333-3333-333333333333', v_b, 'Carla');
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

select lives_ok(
  $$select public.report_sensor_error('5a000000-0000-0000-0000-00000000000a')$$,
  'the station user reports a sensor error of its station');
select throws_ok(
  $$select public.report_sensor_error('5b000000-0000-0000-0000-00000000000b')$$,
  '42501', null, 'the station user cannot report for another station');
select throws_ok(
  $$update public.stations set sensor_error_at = null$$,
  '42501', null, 'the station user cannot update stations directly');
select is_empty('select * from public.stations',
  'the station user still cannot read stations');

-- ---------------------------------------------------------------------------
-- Members and anon
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select results_eq('select name, sensor_error_at from public.stations',
  $$values ('Station A', now())$$, 'Anna sees when the sensor error was reported');
select throws_ok(
  $$select public.report_sensor_error('5a000000-0000-0000-0000-00000000000a')$$,
  '42501', null, 'household members cannot report sensor errors');
select throws_ok(
  $$update public.stations set sensor_error_at = null$$,
  '42501', null, 'household members cannot change the reported time');

select set_config('request.jwt.claims',
  '{"sub": "33333333-3333-3333-3333-333333333333", "role": "authenticated"}', true);
select results_eq('select name, sensor_error_at from public.stations',
  $$values ('Station B', null::timestamptz)$$, 'the station of another household is unaffected');

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role": "anon"}', true);

select throws_ok(
  $$select public.report_sensor_error('5a000000-0000-0000-0000-00000000000a')$$,
  '42501', null, 'anon cannot call the report function');

reset role;
select * from finish();
rollback;
