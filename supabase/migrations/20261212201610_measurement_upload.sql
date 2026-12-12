-- Upload of measurements by the station user (CLAUDE.md §7: batch upload, ignore duplicates).
--
-- The Data API always sends "ignore duplicates" as ON CONFLICT (station_id, measured_at)
-- DO NOTHING. With a conflict target Postgres also applies the SELECT policies, and the
-- station user deliberately has no read access. This function inserts on its behalf
-- after checking that the user owns the station, so the user still cannot read anything.

create function public.insert_measurements(station_id uuid, readings jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_station_id uuid := $1;
  v_readings   jsonb := $2;
  v_rows       integer;
begin
  if not private.owns_station(v_station_id) then
    raise exception 'not allowed to upload measurements for station %', v_station_id
      using errcode = '42501';
  end if;

  insert into public.measurements as m (station_id, measured_at, temperature, humidity, pressure)
  select v_station_id, r.measured_at, r.temperature, r.humidity, r.pressure
    from jsonb_to_recordset(v_readings)
           as r(measured_at timestamptz, temperature real, humidity real, pressure real)
  on conflict on constraint measurements_pkey do nothing;

  -- Number of new readings; duplicates are not counted.
  get diagnostics v_rows = row_count;
  return v_rows;
end;
$$;

revoke execute on function public.insert_measurements(uuid, jsonb) from public, anon;
grant execute on function public.insert_measurements(uuid, jsonb) to authenticated;
