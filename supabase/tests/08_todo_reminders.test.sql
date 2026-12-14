-- Daily reminder of the to-dos due today (CLAUDE.md §8).
-- pg_net only queues requests in net.http_request_queue; this test rolls back, so
-- nothing leaves the database.
--
-- Household A: Anna (1111...), Ben (2222...)   Household B: Carla (3333...)
begin;
create extension if not exists pgtap with schema extensions;

truncate public.households cascade;
delete from auth.users;

select plan(10);

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'anna@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'ben@example.test'),
  ('33333333-3333-3333-3333-333333333333', 'carla@example.test');

do $$
declare
  v_a uuid := private.create_household('Household A');
  v_b uuid := private.create_household('Household B');
  v_anna uuid := '11111111-1111-1111-1111-111111111111';
  v_ben uuid := '22222222-2222-2222-2222-222222222222';
  v_carla uuid := '33333333-3333-3333-3333-333333333333';
begin
  insert into public.profiles (id, household_id, display_name) values
    (v_anna, v_a, 'Anna'), (v_ben, v_a, 'Ben'), (v_carla, v_b, 'Carla');
  insert into public.notification_settings (user_id, ntfy_topic) values
    (v_anna, 'anna-topic-0123456789'),
    (v_ben, 'ben-topic-01234567890'),
    (v_carla, 'carla-topic-012345678');

  insert into public.todos (household_id, title, due_date, assigned_to, is_done, done_at) values
    (v_a, 'Velo flicken', '2026-12-15', v_ben, false, null),
    (v_a, 'Altpapier', '2026-12-15', null, false, null),        -- «beide»
    (v_a, 'Steuern', '2026-12-15', v_anna, false, null),
    (v_a, 'Erledigt', '2026-12-15', v_anna, true, now()),       -- done
    (v_a, 'Überfällig', '2026-12-14', v_anna, false, null),     -- overdue
    (v_a, 'Morgen', '2026-12-16', v_ben, false, null),          -- not yet due
    (v_a, 'Ohne Datum', null, v_ben, false, null),
    (v_b, 'Carla Sache', '2026-12-15', v_carla, false, null);
end;
$$;

-- The inserts above queued assignment messages; only reminders count from here on.
delete from net.http_request_queue;

create function pg_temp.queued() returns setof jsonb language sql as $$
  select convert_from(body, 'UTF8')::jsonb from net.http_request_queue order by id
$$;

-- ---------------------------------------------------------------------------
-- Time of day: 08:00 Swiss time, in winter (CET) and summer (CEST)
-- ---------------------------------------------------------------------------
select is(private.send_due_reminders('2026-12-15 06:00:00+00'), 0,
  'winter: the 06:00 UTC run (07:00 in Zurich) sends nothing');
select is((select count(*)::int from net.http_request_queue), 0,
  'winter: nothing is queued before 08:00');

select is(private.send_due_reminders('2026-12-15 07:00:00+00'), 3,
  'winter: the 07:00 UTC run (08:00 in Zurich) sends one reminder per member with due to-dos');

-- ---------------------------------------------------------------------------
-- Content and recipients
-- ---------------------------------------------------------------------------
select results_eq(
  $$select b ->> 'topic', b ->> 'title', b ->> 'message', b -> 'tags', u
      from (select convert_from(body, 'UTF8')::jsonb as b, url as u from net.http_request_queue) q
     order by 1$$,
  $$values
      ('anna-topic-0123456789', '2 To-dos heute fällig', E'• Altpapier\n• Steuern', '["calendar"]'::jsonb, 'https://ntfy.sh/'),
      ('ben-topic-01234567890', '2 To-dos heute fällig', E'• Altpapier\n• Velo flicken', '["calendar"]'::jsonb, 'https://ntfy.sh/'),
      ('carla-topic-012345678', '1 To-do heute fällig', E'• Carla Sache', '["calendar"]'::jsonb, 'https://ntfy.sh/')$$,
  'each member gets their own and «beide» to-dos due today; done, overdue and later ones are left out'
);

-- ---------------------------------------------------------------------------
-- Summer time
-- ---------------------------------------------------------------------------
delete from net.http_request_queue;
insert into public.todos (household_id, title, due_date, assigned_to)
select household_id, 'Sommerfest', '2026-07-15', id from public.profiles where display_name = 'Anna';
delete from net.http_request_queue;

select is(private.send_due_reminders('2026-07-15 07:00:00+00'), 0,
  'summer: the 07:00 UTC run (09:00 in Zurich) sends nothing');
select is(private.send_due_reminders('2026-07-15 06:00:00+00'), 1,
  'summer: the 06:00 UTC run (08:00 in Zurich) sends');

-- ---------------------------------------------------------------------------
-- Members without a topic, days without due to-dos
-- ---------------------------------------------------------------------------
delete from net.http_request_queue;
delete from public.notification_settings where user_id = '22222222-2222-2222-2222-222222222222';

select is(private.send_due_reminders('2026-12-15 07:00:00+00'), 2,
  'members without a topic get no reminder');
select is((select array_agg(q ->> 'topic' order by q ->> 'topic') from pg_temp.queued() q),
  array['anna-topic-0123456789', 'carla-topic-012345678'],
  'only members with a topic are reminded');

delete from net.http_request_queue;
select is(private.send_due_reminders('2026-12-20 07:00:00+00'), 0,
  'days without due to-dos send nothing');

select ok(
  not has_function_privilege('authenticated', 'private.send_due_reminders(timestamptz)', 'EXECUTE'),
  'the app cannot trigger reminders'
);

select * from finish();
rollback;
