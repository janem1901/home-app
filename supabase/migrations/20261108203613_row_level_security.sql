-- Row level security and grants (CLAUDE.md §6, §9).
--
-- * Household members read and write the data of their own household.
-- * The station user may only insert measurements for its own station.
-- * notification_settings: own row only.
-- * anon gets nothing. All privileges are granted explicitly; where clients
--   may set only some columns, INSERT and UPDATE are granted per column.

-- ---------------------------------------------------------------------------
-- Helper
-- ---------------------------------------------------------------------------

-- True if the signed-in user is the technical user of the given station.
-- Security definer because the station user cannot read public.stations.
create function private.owns_station(p_station_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.stations s
    where s.id = p_station_id
      and s.station_user_id = auth.uid()
  )
$$;
revoke execute on function private.owns_station(uuid) from public;
grant execute on function private.owns_station(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Grants: remove the Data API defaults, then grant what each table needs.
-- ---------------------------------------------------------------------------

revoke all on all tables in schema public from anon, authenticated;

grant select on public.households to authenticated;

grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;

grant select, delete on public.notification_settings to authenticated;
grant insert (ntfy_topic), update (ntfy_topic) on public.notification_settings to authenticated;

grant select on public.shopping_categories to authenticated;

grant select, delete on public.shopping_items to authenticated;
grant insert (name, quantity, category_id) on public.shopping_items to authenticated;
grant update (name, quantity, category_id, is_done) on public.shopping_items to authenticated;

grant select, delete on public.todos to authenticated;
grant insert (title, notes, due_date, assigned_to) on public.todos to authenticated;
grant update (title, notes, due_date, assigned_to, is_done) on public.todos to authenticated;

grant select, delete on public.meal_plan to authenticated;
grant insert (date, dish), update (date, dish) on public.meal_plan to authenticated;

grant select on public.stations to authenticated;

grant select on public.measurements to authenticated;
grant insert (station_id, measured_at, temperature, humidity, pressure)
  on public.measurements to authenticated;

grant select on public.measurements_hourly to authenticated;

-- ---------------------------------------------------------------------------
-- Policies
-- ---------------------------------------------------------------------------
-- (select ...) around helper calls lets Postgres evaluate them once per
-- statement instead of once per row.

create policy "members read their household"
  on public.households for select to authenticated
  using (id = (select private.current_household_id()));

create policy "members read profiles of their household"
  on public.profiles for select to authenticated
  using (household_id = (select private.current_household_id()));

create policy "users update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy "users manage their own notification settings"
  on public.notification_settings for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "members read categories of their household"
  on public.shopping_categories for select to authenticated
  using (household_id = (select private.current_household_id()));

create policy "members manage shopping items of their household"
  on public.shopping_items for all to authenticated
  using (household_id = (select private.current_household_id()))
  with check (household_id = (select private.current_household_id()));

create policy "members manage to-dos of their household"
  on public.todos for all to authenticated
  using (household_id = (select private.current_household_id()))
  with check (household_id = (select private.current_household_id()));

create policy "members manage the meal plan of their household"
  on public.meal_plan for all to authenticated
  using (household_id = (select private.current_household_id()))
  with check (household_id = (select private.current_household_id()));

create policy "members read stations of their household"
  on public.stations for select to authenticated
  using (household_id = (select private.current_household_id()));

create policy "members read measurements of their stations"
  on public.measurements for select to authenticated
  using (
    station_id in (
      select s.id
      from public.stations s
      where s.household_id = (select private.current_household_id())
    )
  );

-- The only write access of the station user (CLAUDE.md §6). The Pi uploads with
-- ON CONFLICT DO NOTHING and without RETURNING, as it has no read access.
create policy "station user inserts measurements of its station"
  on public.measurements for insert to authenticated
  with check (private.owns_station(station_id));

create policy "members read hourly measurements of their stations"
  on public.measurements_hourly for select to authenticated
  using (
    station_id in (
      select s.id
      from public.stations s
      where s.household_id = (select private.current_household_id())
    )
  );
