-- The station reports that its sensor does not answer (CLAUDE.md §4, §7).
--
-- Without readings the app could not tell a broken sensor from an unreachable Pi. While
-- the sensor fails, the Pi calls this function with every upload cycle. The app compares
-- the time with the latest reading, so nothing has to be reset once the sensor works again.

alter table public.stations add column sensor_error_at timestamptz;

comment on column public.stations.sensor_error_at is
  'Last time the station reported that its sensor gives no readings; not cleared on recovery.';

-- Security definer, as the station user can neither read nor update public.stations.
create function public.report_sensor_error(station_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_station_id uuid := $1;
begin
  if not private.owns_station(v_station_id) then
    raise exception 'not allowed to report for station %', v_station_id
      using errcode = '42501';
  end if;

  update public.stations as s
     set sensor_error_at = now()
   where s.id = v_station_id;
end;
$$;

revoke execute on function public.report_sensor_error(uuid) from public, anon;
grant execute on function public.report_sensor_error(uuid) to authenticated;
