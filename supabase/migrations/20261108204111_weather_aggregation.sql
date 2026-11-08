-- Weather data: hourly aggregation, daily view and series query (CLAUDE.md §7).

-- ---------------------------------------------------------------------------
-- Aggregation
-- ---------------------------------------------------------------------------

-- Recomputes the hourly aggregates for measurements in [p_from, p_to).
-- Hours older than the raw data retention (1 year) are skipped: their raw data
-- may already be partly deleted and would overwrite complete aggregates.
create function private.refresh_hourly(p_from timestamptz, p_to timestamptz)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_from timestamptz := greatest(
    date_trunc('hour', p_from, 'UTC'),
    date_trunc('hour', now() - interval '1 year', 'UTC') + interval '1 hour'
  );
  v_rows integer;
begin
  insert into public.measurements_hourly as h (
    station_id, hour,
    temperature_avg, temperature_min, temperature_max,
    humidity_avg, humidity_min, humidity_max,
    pressure_avg, pressure_min, pressure_max,
    sample_count
  )
  select m.station_id,
         date_trunc('hour', m.measured_at, 'UTC'),
         avg(m.temperature), min(m.temperature), max(m.temperature),
         avg(m.humidity), min(m.humidity), max(m.humidity),
         avg(m.pressure), min(m.pressure), max(m.pressure),
         count(*)
    from public.measurements m
   where m.measured_at >= v_from
     and m.measured_at < p_to
   group by m.station_id, date_trunc('hour', m.measured_at, 'UTC')
  on conflict (station_id, hour) do update set
    temperature_avg = excluded.temperature_avg,
    temperature_min = excluded.temperature_min,
    temperature_max = excluded.temperature_max,
    humidity_avg    = excluded.humidity_avg,
    humidity_min    = excluded.humidity_min,
    humidity_max    = excluded.humidity_max,
    pressure_avg    = excluded.pressure_avg,
    pressure_min    = excluded.pressure_min,
    pressure_max    = excluded.pressure_max,
    sample_count    = excluded.sample_count;

  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

-- Hourly job: recomputes all hours between the oldest and the newest
-- measurement received in the last two hours. This includes late uploads
-- after a WLAN outage and the legacy import (CLAUDE.md E14).
create function private.refresh_recent_hours()
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_from timestamptz;
  v_to   timestamptz;
begin
  select min(m.measured_at), max(m.measured_at)
    into v_from, v_to
    from public.measurements m
   where m.received_at >= now() - interval '2 hours';

  if v_from is null then
    return 0;
  end if;

  return private.refresh_hourly(v_from, date_trunc('hour', v_to, 'UTC') + interval '1 hour');
end;
$$;

-- Daily job: deletes raw measurements older than 1 year (CLAUDE.md E10).
create function private.purge_old_measurements()
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_rows integer;
begin
  delete from public.measurements m
   where m.measured_at < now() - interval '1 year';

  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

revoke execute on function private.refresh_hourly(timestamptz, timestamptz) from public;
revoke execute on function private.refresh_recent_hours() from public;
revoke execute on function private.purge_old_measurements() from public;

-- ---------------------------------------------------------------------------
-- Daily view
-- ---------------------------------------------------------------------------

-- Days follow Europe/Zurich; averages are weighted by sample_count.
-- security_invoker: the view applies the RLS of measurements_hourly.
create view public.measurements_daily
with (security_invoker = true)
as
select h.station_id,
       date_trunc('day', h.hour, 'Europe/Zurich') as day,
       (sum(h.temperature_avg::double precision * h.sample_count) / sum(h.sample_count))::real
         as temperature_avg,
       min(h.temperature_min) as temperature_min,
       max(h.temperature_max) as temperature_max,
       (sum(h.humidity_avg::double precision * h.sample_count) / sum(h.sample_count))::real
         as humidity_avg,
       min(h.humidity_min) as humidity_min,
       max(h.humidity_max) as humidity_max,
       (sum(h.pressure_avg::double precision * h.sample_count) / sum(h.sample_count))::real
         as pressure_avg,
       min(h.pressure_min) as pressure_min,
       max(h.pressure_max) as pressure_max,
       sum(h.sample_count)::integer as sample_count
  from public.measurements_hourly h
 group by h.station_id, date_trunc('day', h.hour, 'Europe/Zurich');

revoke all on public.measurements_daily from anon, authenticated;
grant select on public.measurements_daily to authenticated;

-- ---------------------------------------------------------------------------
-- Series query for the charts
-- ---------------------------------------------------------------------------

-- Returns one JSON object with column arrays, ready for uPlot:
--   { "resolution": "raw" | "hourly" | "daily",
--     "t": [unix seconds, ...], "temperature": [...], "humidity": [...], "pressure": [...] }
-- One object instead of rows keeps the response below the Data API row limit
-- (24h has 1440 points). Runs as invoker, so RLS applies.
create function public.get_weather_series(station_id uuid, range text)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_station_id uuid := $1;
  v_range      text := $2;
  v_result     jsonb;
begin
  if v_range in ('1h', '24h') then
    select jsonb_build_object(
             'resolution',  'raw',
             't',           coalesce(jsonb_agg(extract(epoch from m.measured_at)::bigint order by m.measured_at), '[]'::jsonb),
             'temperature', coalesce(jsonb_agg(m.temperature order by m.measured_at), '[]'::jsonb),
             'humidity',    coalesce(jsonb_agg(m.humidity order by m.measured_at), '[]'::jsonb),
             'pressure',    coalesce(jsonb_agg(m.pressure order by m.measured_at), '[]'::jsonb))
      into v_result
      from public.measurements m
     where m.station_id = v_station_id
       and m.measured_at >= now() - case v_range when '1h' then interval '1 hour'
                                                  else interval '24 hours' end;

  elsif v_range in ('7d', '30d') then
    select jsonb_build_object(
             'resolution',  'hourly',
             't',           coalesce(jsonb_agg(extract(epoch from h.hour)::bigint order by h.hour), '[]'::jsonb),
             'temperature', coalesce(jsonb_agg(h.temperature_avg order by h.hour), '[]'::jsonb),
             'humidity',    coalesce(jsonb_agg(h.humidity_avg order by h.hour), '[]'::jsonb),
             'pressure',    coalesce(jsonb_agg(h.pressure_avg order by h.hour), '[]'::jsonb))
      into v_result
      from public.measurements_hourly h
     where h.station_id = v_station_id
       and h.hour >= date_trunc('hour',
                       now() - case v_range when '7d' then interval '7 days'
                                            else interval '30 days' end,
                       'UTC');

  elsif v_range = '1y' then
    select jsonb_build_object(
             'resolution',  'daily',
             't',           coalesce(jsonb_agg(extract(epoch from d.day)::bigint order by d.day), '[]'::jsonb),
             'temperature', coalesce(jsonb_agg(d.temperature_avg order by d.day), '[]'::jsonb),
             'humidity',    coalesce(jsonb_agg(d.humidity_avg order by d.day), '[]'::jsonb),
             'pressure',    coalesce(jsonb_agg(d.pressure_avg order by d.day), '[]'::jsonb))
      into v_result
      from public.measurements_daily d
     where d.station_id = v_station_id
       and d.day >= date_trunc('day', now() - interval '1 year', 'Europe/Zurich');

  else
    raise exception 'invalid range "%", expected 1h, 24h, 7d, 30d or 1y', v_range
      using errcode = '22023';
  end if;

  return v_result;
end;
$$;

revoke execute on function public.get_weather_series(uuid, text) from public, anon;
grant execute on function public.get_weather_series(uuid, text) to authenticated;
