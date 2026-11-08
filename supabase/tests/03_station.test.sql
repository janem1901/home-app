-- The station user may only insert measurements for its own station (CLAUDE.md §6, §9).
--
-- Household A: Anna (1111...), station A (5a00...) with station user aaaa...
-- Household B: station B (5b00...) with station user bbbb...
begin;
create extension if not exists pgtap with schema extensions;

-- Start from an empty database, independent of seed.sql (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

select plan(21);

-- ---------------------------------------------------------------------------
-- Setup (as postgres)
-- ---------------------------------------------------------------------------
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
  insert into public.shopping_items (household_id, name) values (v_a, 'Milch');
end;
$$;

-- ---------------------------------------------------------------------------
-- Station user A
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "role": "authenticated"}', true);

select lives_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 10:00+00', 8.5, 81.2, 962.4)$$,
  'station user inserts a measurement for its station');
select lives_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 10:00+00', 8.5, 81.2, 962.4),
           ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 10:01+00', 8.6, 81.0, 962.3)
    on conflict do nothing$$,
  'batch upload ignores rows that were already uploaded');
select throws_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5b000000-0000-0000-0000-00000000000b', '2026-11-08 10:00+00', 8.5, 81.2, 962.4)$$,
  '42501', null, 'station user cannot insert measurements for another station');
select throws_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure, received_at)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 10:02+00', 8.5, 81.2, 962.4, now())$$,
  '42501', null, 'station user cannot set received_at');
select throws_ok(
  $$update public.measurements set temperature = 0$$,
  '42501', null, 'station user cannot update measurements');
select throws_ok(
  $$delete from public.measurements$$,
  '42501', null, 'station user cannot delete measurements');

select is_empty('select * from public.measurements', 'station user cannot read measurements');
select is_empty('select * from public.measurements_hourly', 'station user cannot read hourly measurements');
select is_empty('select * from public.stations', 'station user cannot read stations');
select is_empty('select * from public.households', 'station user cannot read households');
select is_empty('select * from public.profiles', 'station user cannot read profiles');
select is_empty('select * from public.shopping_items', 'station user cannot read shopping items');
select throws_ok(
  $$insert into public.shopping_items (name) values ('Bier')$$,
  '42501', null, 'station user cannot add shopping items');
select throws_ok(
  $$insert into public.notification_settings (ntfy_topic) values ('station-topic-0123456789')$$,
  '23503', null, 'station user cannot store notification settings');

-- ---------------------------------------------------------------------------
-- Anna (household A)
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select results_eq(
  'select measured_at from public.measurements order by measured_at',
  array['2026-11-08 10:00+00'::timestamptz, '2026-11-08 10:01+00'::timestamptz],
  'Anna reads the measurements of her station, duplicates were ignored');
select throws_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 10:05+00', 8.5, 81.2, 962.4)$$,
  '42501', null, 'household members cannot insert measurements');
select results_eq('select name from public.stations',
  array['Station A'], 'Anna sees only the station of her household');

-- ---------------------------------------------------------------------------
-- Invariants (as postgres)
-- ---------------------------------------------------------------------------
reset role;

select ok(
  (select bool_and(received_at is not null) from public.measurements),
  'received_at is filled by the database');
select throws_ok(
  $$insert into public.profiles (id, household_id, display_name)
    select 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', id, 'Station' from public.households limit 1$$,
  'P0001', null, 'a station user cannot get a profile');
select throws_ok(
  $$insert into public.stations (household_id, name, station_user_id)
    select id, 'Station C', '11111111-1111-1111-1111-111111111111' from public.households limit 1$$,
  'P0001', null, 'a household member cannot become a station user');
select throws_ok(
  $$insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
    values ('5a000000-0000-0000-0000-00000000000a', '2026-11-08 11:00+00', 120, 50, 960)$$,
  '23514', null, 'temperatures outside the sensor range are rejected');

select * from finish();
rollback;
