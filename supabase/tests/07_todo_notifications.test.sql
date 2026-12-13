-- ntfy message when a to-do is assigned (CLAUDE.md §8).
-- pg_net only queues requests in net.http_request_queue and sends them after the
-- commit; this test rolls back, so nothing leaves the database.
--
-- Household A: Anna (1111...), Ben (2222...)   Household B: Carla (3333...)
begin;
create extension if not exists pgtap with schema extensions;

truncate public.households cascade;
delete from auth.users;
delete from net.http_request_queue;

select plan(11);

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'anna@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'ben@example.test'),
  ('33333333-3333-3333-3333-333333333333', 'carla@example.test');

do $$
declare
  v_a uuid := private.create_household('Household A');
  v_b uuid := private.create_household('Household B');
begin
  insert into public.profiles (id, household_id, display_name) values
    ('11111111-1111-1111-1111-111111111111', v_a, 'Anna'),
    ('22222222-2222-2222-2222-222222222222', v_a, 'Ben'),
    ('33333333-3333-3333-3333-333333333333', v_b, 'Carla');
  insert into public.notification_settings (user_id, ntfy_topic) values
    ('11111111-1111-1111-1111-111111111111', 'anna-topic-0123456789'),
    ('22222222-2222-2222-2222-222222222222', 'ben-topic-01234567890'),
    ('33333333-3333-3333-3333-333333333333', 'carla-topic-012345678');
end;
$$;

-- Topics of all queued requests, oldest first.
create function pg_temp.queued_topics() returns text[] language sql as $$
  select coalesce(array_agg(convert_from(body, 'UTF8')::jsonb ->> 'topic' order by id), '{}')
    from net.http_request_queue
$$;

create function pg_temp.act_as(p_user uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true)
$$;

-- ---------------------------------------------------------------------------
-- Anna assigns
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.act_as('11111111-1111-1111-1111-111111111111');
insert into public.todos (title, due_date, assigned_to)
values ('Velo flicken', '2026-12-15', '22222222-2222-2222-2222-222222222222');
reset role;

select is(pg_temp.queued_topics(), array['ben-topic-01234567890'],
  'assigning a to-do to Ben notifies Ben');

select results_eq(
  $$select b ->> 'title', b ->> 'message', b -> 'tags', u
      from (select convert_from(body, 'UTF8')::jsonb as b, url as u from net.http_request_queue) q$$,
  $$values ('To-do für dich', 'Velo flicken · fällig 15.12.2026 · von Anna', '["memo"]'::jsonb, 'https://ntfy.sh/')$$,
  'the message names the to-do, the due date and who assigned it'
);

set local role authenticated;
select pg_temp.act_as('11111111-1111-1111-1111-111111111111');
insert into public.todos (title, assigned_to) values ('Steuern', '11111111-1111-1111-1111-111111111111');
reset role;
select is(pg_temp.queued_topics(), array['ben-topic-01234567890'],
  'assigning a to-do to oneself sends nothing');

set local role authenticated;
select pg_temp.act_as('11111111-1111-1111-1111-111111111111');
insert into public.todos (title) values ('Altpapier');
reset role;
select is(pg_temp.queued_topics(), array['ben-topic-01234567890', 'ben-topic-01234567890'],
  '«beide» notifies everyone except the person making the change');
select is(
  (select convert_from(body, 'UTF8')::jsonb ->> 'title' from net.http_request_queue order by id desc limit 1),
  'To-do für euch beide',
  '«beide» has its own title');

-- ---------------------------------------------------------------------------
-- Ben changes to-dos
-- ---------------------------------------------------------------------------
set local role authenticated;
select pg_temp.act_as('22222222-2222-2222-2222-222222222222');
update public.todos set assigned_to = '11111111-1111-1111-1111-111111111111' where title = 'Velo flicken';
reset role;
select is((pg_temp.queued_topics())[3], 'anna-topic-0123456789',
  'reassigning a to-do notifies the new assignee');

set local role authenticated;
select pg_temp.act_as('22222222-2222-2222-2222-222222222222');
update public.todos set title = 'Velo flicken lassen', due_date = '2026-12-16' where title = 'Velo flicken';
reset role;
select is(cardinality(pg_temp.queued_topics()), 3,
  'changing other fields sends nothing');

set local role authenticated;
select pg_temp.act_as('22222222-2222-2222-2222-222222222222');
update public.todos set is_done = true where title = 'Altpapier';
update public.todos set assigned_to = '11111111-1111-1111-1111-111111111111' where title = 'Altpapier';
reset role;
select is(cardinality(pg_temp.queued_topics()), 3,
  'reassigning a done to-do sends nothing');

-- ---------------------------------------------------------------------------
-- Members without a topic, other households
-- ---------------------------------------------------------------------------
delete from public.notification_settings where user_id = '22222222-2222-2222-2222-222222222222';
set local role authenticated;
select pg_temp.act_as('11111111-1111-1111-1111-111111111111');
insert into public.todos (title, assigned_to) values ('Keller', '22222222-2222-2222-2222-222222222222');
reset role;
select is(cardinality(pg_temp.queued_topics()), 3,
  'members without a topic get nothing');

select ok(not ('carla-topic-012345678' = any (pg_temp.queued_topics())),
  'members of other households are never notified');

select lives_ok(
  $$insert into public.todos (household_id, title)
    select household_id, 'Ohne Person' from public.profiles where display_name = 'Anna'$$,
  'changes without a signed-in person (e.g. SQL editor) still work');

select * from finish();
rollback;
