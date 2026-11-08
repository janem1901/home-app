-- Household members see and change only their own household (CLAUDE.md §6, §9).
--
-- Household A: Anna (1111...), Ben (2222...)
-- Household B: Carla (3333...)
begin;
create extension if not exists pgtap with schema extensions;

-- Start from an empty database, independent of seed.sql (rolled back at the end).
truncate public.households cascade;
delete from auth.users;

select plan(37);

-- ---------------------------------------------------------------------------
-- Setup (as postgres)
-- ---------------------------------------------------------------------------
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

  insert into public.shopping_items (household_id, name) values
    (v_a, 'Milch'),
    (v_b, 'Käse');
  insert into public.todos (household_id, title, assigned_to) values
    (v_a, 'Velo flicken', '22222222-2222-2222-2222-222222222222'),
    (v_b, 'Steuererklärung', null);
  insert into public.meal_plan (household_id, date, dish) values
    (v_a, '2026-11-09', 'Rösti'),
    (v_b, '2026-11-09', 'Pasta');

  -- Anna must not be able to look this up herself.
  perform set_config('test.foreign_category_id',
    (select c.id::text from public.shopping_categories c
      where c.household_id = v_b and c.name = 'Diverses'), true);
end;
$$;

-- ---------------------------------------------------------------------------
-- Anna (household A)
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);

select results_eq('select name from public.households',
  array['Household A'], 'Anna sees only her household');
select results_eq('select display_name from public.profiles order by display_name',
  array['Anna', 'Ben'], 'Anna sees the profiles of her household');
select is((select count(*)::int from public.shopping_categories), 10,
  'Anna sees the 10 categories of her household');
select results_eq('select name from public.shopping_items',
  array['Milch'], 'Anna sees only the shopping items of her household');
select results_eq('select title from public.todos',
  array['Velo flicken'], 'Anna sees only the to-dos of her household');
select results_eq('select dish from public.meal_plan',
  array['Rösti'], 'Anna sees only the meal plan of her household');

-- Insert with defaults
select lives_ok($$insert into public.shopping_items (name, quantity) values ('Brot', '1 Stück')$$,
  'Anna adds a shopping item without household_id');
select results_eq(
  $$select i.household_id = h.id, i.created_by, c.name
      from public.shopping_items i
      join public.households h on true
      join public.shopping_categories c on c.id = i.category_id
     where i.name = 'Brot'$$,
  $$values (true, '11111111-1111-1111-1111-111111111111'::uuid, 'Diverses'::text)$$,
  'new item: own household, created_by Anna, category Diverses');

-- Protected columns
select throws_ok(
  $$insert into public.shopping_items (household_id, name) select id, 'Fremd' from public.households$$,
  '42501', null, 'clients cannot set household_id');
select throws_ok(
  $$insert into public.shopping_items (name, created_by) values ('Fremd', '22222222-2222-2222-2222-222222222222')$$,
  '42501', null, 'clients cannot set created_by');
select throws_ok(
  $$update public.shopping_items set done_by = '22222222-2222-2222-2222-222222222222'$$,
  '42501', null, 'clients cannot set done_by');

-- Done fields
select lives_ok($$update public.shopping_items set is_done = true where name = 'Brot'$$,
  'Anna ticks off an item');
select ok(
  (select done_by = '11111111-1111-1111-1111-111111111111' and done_at is not null
     from public.shopping_items where name = 'Brot'),
  'ticking off sets done_by and done_at');
select lives_ok($$update public.shopping_items set is_done = false where name = 'Brot'$$,
  'Anna unticks the item');
select ok(
  (select done_by is null and done_at is null from public.shopping_items where name = 'Brot'),
  'unticking clears done_by and done_at');

-- Other household is invisible and unchangeable
select is_empty($$update public.shopping_items set name = 'x' where name = 'Käse' returning id$$,
  'Anna cannot update shopping items of another household');
select is_empty($$delete from public.todos where title = 'Steuererklärung' returning id$$,
  'Anna cannot delete to-dos of another household');
select throws_ok(
  $$insert into public.shopping_items (name, category_id)
    values ('Fremd', current_setting('test.foreign_category_id')::uuid)$$,
  '23503', null, 'Anna cannot use a category of another household');

-- Assignments stay inside the household
select lives_ok(
  $$insert into public.todos (title, due_date, assigned_to)
    values ('Altpapier', '2026-11-10', '22222222-2222-2222-2222-222222222222')$$,
  'Anna assigns a to-do to Ben');
select throws_ok(
  $$insert into public.todos (title, assigned_to) values ('Fremd', '33333333-3333-3333-3333-333333333333')$$,
  '23503', null, 'Anna cannot assign a to-do to a member of another household');

-- Meal plan upsert
select lives_ok(
  $$insert into public.meal_plan (date, dish) values ('2026-11-09', 'Risotto')
    on conflict (household_id, date) do update set dish = excluded.dish$$,
  'Anna replaces the dish of a day');
select results_eq(
  $$select dish, updated_by from public.meal_plan where date = '2026-11-09'$$,
  $$values ('Risotto'::text, '11111111-1111-1111-1111-111111111111'::uuid)$$,
  'meal plan records the new dish and who changed it');

-- Profiles
select lives_ok($$update public.profiles set display_name = 'Anna B.' where id = auth.uid()$$,
  'Anna changes her display name');
select is_empty(
  $$update public.profiles set display_name = 'x' where id = '22222222-2222-2222-2222-222222222222' returning id$$,
  'Anna cannot change the display name of Ben');
select throws_ok($$update public.profiles set household_id = null$$,
  '42501', null, 'clients cannot move a profile to another household');

-- Notification settings
select lives_ok(
  $$insert into public.notification_settings (ntfy_topic) values ('anna-topic-0123456789abcdef')$$,
  'Anna stores her ntfy topic');
select throws_ok($$update public.notification_settings set ntfy_topic = 'too-short'$$,
  '23514', null, 'ntfy topics shorter than 20 characters are rejected');

-- ---------------------------------------------------------------------------
-- Ben (household A)
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);

select results_eq('select name from public.shopping_items order by name',
  array['Brot', 'Milch'], 'Ben sees the shopping items Anna added');
select is_empty('select * from public.notification_settings',
  'Ben cannot read the ntfy topic of Anna');
select is_empty($$update public.notification_settings set ntfy_topic = 'ben-overwrites-0123456789' returning user_id$$,
  'Ben cannot change the ntfy topic of Anna');

-- ---------------------------------------------------------------------------
-- Carla (household B)
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "33333333-3333-3333-3333-333333333333", "role": "authenticated"}', true);

select results_eq('select name from public.households',
  array['Household B'], 'Carla sees only her household');
select results_eq('select display_name from public.profiles',
  array['Carla'], 'Carla sees no profiles of household A');
select results_eq('select name from public.shopping_items',
  array['Käse'], 'Carla sees no shopping items of household A');
select results_eq('select title from public.todos',
  array['Steuererklärung'], 'Carla sees no to-dos of household A');
select results_eq('select dish from public.meal_plan',
  array['Pasta'], 'Carla sees no meal plan of household A');

-- ---------------------------------------------------------------------------
-- anon
-- ---------------------------------------------------------------------------
reset role;
set local role anon;
select set_config('request.jwt.claims', '{"role": "anon"}', true);

select throws_ok('select * from public.shopping_items', '42501', null,
  'anon cannot read shopping items');
select throws_ok('select * from public.profiles', '42501', null,
  'anon cannot read profiles');

select * from finish();
rollback;
