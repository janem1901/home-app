-- One-time setup of the production database (CLAUDE.md §6 "Startdaten", E15).
--
-- 1. Create the three users in the Supabase dashboard (Authentication > Users):
--    two persons and the technical user "station".
-- 2. Copy this file to supabase/bootstrap.sql (gitignored) and replace all
--    <PLACEHOLDERS>. Never commit the filled-in copy.
-- 3. Run it once in the SQL editor. It prints the station_id for station/.env.
--
-- The script stops without changes if a household already exists or a user
-- cannot be found.

do $$
declare
  v_person_1   uuid := (select id from auth.users where email = '<EMAIL_PERSON_1>');
  v_person_2   uuid := (select id from auth.users where email = '<EMAIL_PERSON_2>');
  v_station    uuid := (select id from auth.users where email = '<EMAIL_STATION_USER>');
  v_household  uuid;
  v_station_id uuid;
begin
  if exists (select 1 from public.households) then
    raise exception 'a household already exists, bootstrap has already been run';
  end if;
  if v_person_1 is null or v_person_2 is null or v_station is null then
    raise exception 'user not found, check the e-mail addresses';
  end if;

  v_household := private.create_household('<HOUSEHOLD_NAME>');

  insert into public.profiles (id, household_id, display_name) values
    (v_person_1, v_household, '<DISPLAY_NAME_PERSON_1>'),
    (v_person_2, v_household, '<DISPLAY_NAME_PERSON_2>');

  insert into public.stations (household_id, name, station_user_id)
  values (v_household, '<STATION_NAME>', v_station)
  returning id into v_station_id;

  raise notice 'household_id: %', v_household;
  raise notice 'station_id for station/.env: %', v_station_id;
end;
$$;
