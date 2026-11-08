-- Weather aggregation and series query (CLAUDE.md §7, §10).
--
-- Household A: Anna (1111...), station A (5a00...) with 30 days of minute data,
--              station Calc (5c00...) with hand-picked values.
-- Household B: Carla (3333...), no station.
begin;
create extension if not exists pgtap with schema extensions;

-- Start from an empty database, independent of seed.sql (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

select plan(20);

-- ---------------------------------------------------------------------------
-- Setup (as postgres)
-- ---------------------------------------------------------------------------
insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'anna@example.test'),
  ('33333333-3333-3333-3333-333333333333', 'carla@example.test'),
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'station-a@example.test'),
  ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'station-calc@example.test');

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
    ('5c000000-0000-0000-0000-00000000000c', v_a, 'Station Calc', 'cccccccc-cccc-cccc-cccc-cccccccccccc');

  -- 1 July 00:00 UTC of the summer within the retention window, so the test
  -- does not depend on the current date.
  perform set_config('test.july',
    (date_trunc('year', now() - interval '6 months', 'UTC') + interval '6 months')::text, true);
end;
$$;

-- Station A: one value per minute for the last 30 days.
insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
select '5a000000-0000-0000-0000-00000000000a',
       date_trunc('minute', now()) - i * interval '1 minute',
       10 + (i % 60) / 10.0, 50, 950
  from generate_series(0, 30 * 1440 - 1) as i;

-- Station Calc: summer days in Zurich are UTC+2, so 22:00 UTC already belongs to 2 July.
--   1 July (Zurich): 20:00 UTC -> 0 (1 value), 21:xx UTC -> 10, 20, 30 (3 values)
--   2 July (Zurich): 22:xx UTC -> 40, 50 (2 values)
-- Weighted daily average for 1 July: (0*1 + 20*3) / 4 = 15 (unweighted would be 10).
-- Plus one value older than the 1-year retention.
insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
select '5c000000-0000-0000-0000-00000000000c',
       current_setting('test.july')::timestamptz + v.offset_from_july,
       v.temperature, 50, 950
  from (values
    (interval '20 hours',             0),
    (interval '21 hours',            10),
    (interval '21 hours 10 minutes', 20),
    (interval '21 hours 20 minutes', 30),
    (interval '22 hours',            40),
    (interval '22 hours 30 minutes', 50)
  ) as v(offset_from_july, temperature);

insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
values ('5c000000-0000-0000-0000-00000000000c', now() - interval '400 days', 5, 50, 950);

-- ---------------------------------------------------------------------------
-- Aggregation (as postgres)
-- ---------------------------------------------------------------------------
select ok(private.refresh_recent_hours() > 0,
  'hourly job aggregates all newly received data, including late uploads');

select results_eq(
  $$select temperature_avg, temperature_min, temperature_max, sample_count
      from public.measurements_hourly
     where station_id = '5c000000-0000-0000-0000-00000000000c'
       and hour = current_setting('test.july')::timestamptz + interval '21 hours'$$,
  $$values (20::real, 10::real, 30::real, 3)$$,
  'hourly aggregate has correct avg, min, max and sample_count');

select is_empty(
  $$select 1 from public.measurements_hourly where hour < now() - interval '1 year'$$,
  'hours older than the raw data retention are not aggregated');

select is(
  private.refresh_hourly(now() - interval '2 years', now() - interval '1 year' - interval '1 day'),
  0,
  'refresh_hourly skips ranges older than 1 year');

select results_eq(
  $$select day, temperature_avg, sample_count
      from public.measurements_daily
     where station_id = '5c000000-0000-0000-0000-00000000000c'
     order by day$$,
  $$values (current_setting('test.july')::timestamptz - interval '2 hours', 15::real, 4),
           (current_setting('test.july')::timestamptz + interval '22 hours', 45::real, 2)$$,
  'daily view uses Zurich days and weights averages by sample_count');

select ok(
  (select 'security_invoker=true' = any (reloptions)
     from pg_class where oid = 'public.measurements_daily'::regclass),
  'measurements_daily runs with security_invoker');

-- ---------------------------------------------------------------------------
-- Series query as Anna
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select ok(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '1h') -> 't')
    between 60 and 61,
  '1h returns about 60 raw points');
select ok(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '24h') -> 't')
    between 1440 and 1441,
  '24h returns about 1440 raw points (at most 1500)');
select ok(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '7d') -> 't')
    between 168 and 169,
  '7d returns about 168 hourly points');
select ok(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '30d') -> 't')
    between 720 and 721,
  '30d returns about 720 hourly points');
select ok(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '1y') -> 't')
    between 30 and 32,
  '1y returns one point per day with data');
select is(
  public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '7d') ->> 'resolution',
  'hourly',
  '7d reports hourly resolution');

select ok(
  (with s as (select public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '24h') as j)
   select jsonb_array_length(j -> 't') = jsonb_array_length(j -> 'temperature')
      and jsonb_array_length(j -> 't') = jsonb_array_length(j -> 'humidity')
      and jsonb_array_length(j -> 't') = jsonb_array_length(j -> 'pressure')
     from s),
  'all series arrays have the same length');
select ok(
  (with s as (select public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '1h') -> 't' as t)
   select (t ->> 0)::bigint < (t ->> 1)::bigint
      and (t ->> 0)::bigint > extract(epoch from now() - interval '1 hour')::bigint - 60
     from s),
  'timestamps are ascending unix seconds');

select throws_ok(
  $$select public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '2w')$$,
  '22023', null, 'unknown ranges are rejected');

select ok((select count(*) > 0 from public.measurements_daily),
  'Anna reads the daily view of her stations');

-- ---------------------------------------------------------------------------
-- Other users
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "33333333-3333-3333-3333-333333333333", "role": "authenticated"}', true);

select is(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '24h') -> 't'),
  0, 'a member of another household gets no data');
select is_empty('select * from public.measurements_daily',
  'a member of another household sees nothing in the daily view');

select set_config('request.jwt.claims',
  '{"sub": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "role": "authenticated"}', true);

select is(
  jsonb_array_length(public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '24h') -> 't'),
  0, 'the station user gets no data');

reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role": "anon"}', true);

select throws_ok(
  $$select public.get_weather_series('5a000000-0000-0000-0000-00000000000a', '24h')$$,
  '42501', null, 'anon cannot query weather series');

select * from finish();
rollback;
