-- Structural checks: RLS everywhere, no anon access, explicit function grants.
begin;
create extension if not exists pgtap with schema extensions;

select plan(8);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and not c.relrowsecurity),
  null::text[],
  'row level security is enabled on every table in public'
);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p', 'v', 'm')
      and (has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
           or has_any_column_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, REFERENCES'))),
  null::text[],
  'anon has no privileges on tables and views in public'
);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'TRUNCATE, REFERENCES, TRIGGER')),
  null::text[],
  'authenticated cannot truncate, reference or add triggers'
);

select is(
  (select array_agg(c.relname::text order by c.relname)
     from pg_class c
     join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', c.oid, 'INSERT, UPDATE')),
  null::text[],
  'authenticated has INSERT and UPDATE only on granted columns, never on whole tables'
);

select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and has_function_privilege('anon', p.oid, 'EXECUTE')),
  null::text[],
  'anon cannot execute functions in public'
);

select ok(
  not has_schema_privilege('anon', 'private', 'USAGE'),
  'anon has no access to schema private'
);

select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and has_function_privilege('authenticated', p.oid, 'EXECUTE')),
  array['current_household_id', 'owns_station'],
  'authenticated may execute only the RLS helpers in private'
);

select is(
  (select array_agg(p.proname::text order by p.proname)
     from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and p.prosecdef),
  array['current_household_id', 'notify_todo_assignment', 'owns_station'],
  'only the RLS helpers and the notification trigger run as security definer'
);

select * from finish();
rollback;
