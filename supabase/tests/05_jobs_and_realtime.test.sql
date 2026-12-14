-- Scheduled jobs, raw data retention and realtime publication (CLAUDE.md §6, §7).
begin;
create extension if not exists pgtap with schema extensions;

select plan(4);

select results_eq(
  $$select jobname::text, schedule::text, command::text from cron.job order by jobname$$,
  $$values ('purge-old-measurements', '30 3 * * *', 'select private.purge_old_measurements()'),
           ('refresh-hourly-measurements', '15 * * * *', 'select private.refresh_recent_hours()'),
           ('todo-due-reminders', '0 6,7 * * *', 'select private.send_due_reminders()')$$,
  'hourly aggregation, daily purge and to-do reminders are scheduled'
);

select is(
  (select array_agg(tablename::text order by tablename)
     from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'),
  array['meal_plan', 'shopping_items', 'todos'],
  'realtime publishes shopping items, to-dos and the meal plan'
);

-- Retention, starting from an empty database (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

insert into auth.users (id, email) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'station-a@example.test');

do $$
begin
  insert into public.stations (id, household_id, name, station_user_id) values
    ('5a000000-0000-0000-0000-00000000000a', private.create_household('Household A'),
     'Station A', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
end;
$$;

insert into public.measurements (station_id, measured_at, temperature, humidity, pressure) values
  ('5a000000-0000-0000-0000-00000000000a', now() - interval '1 year' - interval '1 minute', 5, 50, 950),
  ('5a000000-0000-0000-0000-00000000000a', now() - interval '1 year' + interval '1 minute', 5, 50, 950);

select is(private.purge_old_measurements(), 1,
  'purge deletes raw measurements older than 1 year');
select is((select count(*)::int from public.measurements), 1,
  'purge keeps raw measurements younger than 1 year');

select * from finish();
rollback;
