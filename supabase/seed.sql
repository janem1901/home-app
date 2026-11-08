-- Local development data (CLAUDE.md §6 "Startdaten"). Runs only on `supabase db reset`.
--
-- Users (sign in locally with an email one-time code; mails arrive in Mailpit,
-- http://127.0.0.1:54324):
--   anna@example.com, ben@example.com  household members
--   station@example.com                technical station user (no password;
--                                      set one in Studio to test station.py locally)
--
-- Weather data: raw values per minute for the last 30 days, hourly values for
-- the rest of the year, so every chart range has data.

-- ---------------------------------------------------------------------------
-- Users
-- ---------------------------------------------------------------------------
insert into auth.users (
  id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, recovery_token, email_change_token_new, email_change
)
select u.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       u.email, '', now(),
       '{"provider": "email", "providers": ["email"]}', '{}', now(), now(),
       '', '', '', ''
  from (values
    ('11111111-1111-1111-1111-111111111111'::uuid, 'anna@example.com'),
    ('22222222-2222-2222-2222-222222222222'::uuid, 'ben@example.com'),
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'station@example.com')
  ) as u(id, email);

insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select u.id::text, u.id,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
  from auth.users u;

-- ---------------------------------------------------------------------------
-- Household, members, station
-- ---------------------------------------------------------------------------
do $$
declare
  v_household uuid := private.create_household('Zuhause');
begin
  insert into public.profiles (id, household_id, display_name) values
    ('11111111-1111-1111-1111-111111111111', v_household, 'Anna'),
    ('22222222-2222-2222-2222-222222222222', v_household, 'Ben');

  insert into public.stations (id, household_id, name, station_user_id) values
    ('5a000000-0000-0000-0000-00000000000a', v_household, 'Garten',
     'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
end;
$$;

-- ---------------------------------------------------------------------------
-- Shopping list, to-dos, meal plan
-- ---------------------------------------------------------------------------
insert into public.shopping_items (
  household_id, name, quantity, category_id, is_done, done_at, done_by, created_by
)
select h.id, i.name, i.quantity, c.id,
       i.is_done,
       case when i.is_done then now() end,
       case when i.is_done then '22222222-2222-2222-2222-222222222222'::uuid end,
       i.created_by
  from public.households h
  cross join (values
    ('Milch',        '2 l',     'Milchprodukte & Eier', false, '11111111-1111-1111-1111-111111111111'::uuid),
    ('Äpfel',        '1 kg',    'Früchte & Gemüse',     false, '11111111-1111-1111-1111-111111111111'::uuid),
    ('Ruchbrot',     null,      'Brot & Backwaren',     true,  '22222222-2222-2222-2222-222222222222'::uuid),
    ('Katzenfutter', '6 Dosen', 'Tierbedarf',           false, '22222222-2222-2222-2222-222222222222'::uuid),
    ('WC-Papier',    '1 Pack',  'Haushalt & Drogerie',  false, '11111111-1111-1111-1111-111111111111'::uuid),
    ('Batterien AA', '4 Stück', 'Diverses',             false, '22222222-2222-2222-2222-222222222222'::uuid)
  ) as i(name, quantity, category, is_done, created_by)
  join public.shopping_categories c on c.household_id = h.id and c.name = i.category;

insert into public.todos (household_id, title, notes, due_date, assigned_to, created_by)
select h.id, t.title, t.notes, t.due_date, t.assigned_to, t.created_by
  from public.households h
  cross join (values
    ('Velo-Service buchen', null, current_date - 2,
     '11111111-1111-1111-1111-111111111111'::uuid, '22222222-2222-2222-2222-222222222222'::uuid),
    ('Altpapier bereitstellen', 'Bündeln, nicht in Säcken', current_date,
     null, '11111111-1111-1111-1111-111111111111'::uuid),
    ('Steuererklärung', null, current_date + 10,
     '22222222-2222-2222-2222-222222222222'::uuid, '11111111-1111-1111-1111-111111111111'::uuid),
    ('Fotos sortieren', null, null,
     null, '22222222-2222-2222-2222-222222222222'::uuid)
  ) as t(title, notes, due_date, assigned_to, created_by);

-- The meal plan trigger records auth.uid() as updated_by, so act as Anna.
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', false);

insert into public.meal_plan (household_id, date, dish)
select h.id, date_trunc('week', current_date)::date + m.day_offset, m.dish
  from public.households h
  cross join (values
    (0, 'Älplermagronen'),
    (1, 'Gemüsecurry mit Reis'),
    (2, 'Rösti mit Spiegelei'),
    (3, 'Pasta al pomodoro'),
    (4, 'Fischknusperli mit Salat')
  ) as m(day_offset, dish);

select set_config('request.jwt.claim.sub', '', false);

-- ---------------------------------------------------------------------------
-- Weather data (synthetic: season, day/night cycle, weather fronts)
-- ---------------------------------------------------------------------------

-- Raw values: one per minute for the last 30 days.
insert into public.measurements (station_id, measured_at, temperature, humidity, pressure)
select '5a000000-0000-0000-0000-00000000000a', s.ts,
       round(v.temperature, 1), round(v.humidity, 1), round(v.pressure, 1)
  from generate_series(date_trunc('minute', now()) - interval '30 days' + interval '1 minute',
                       date_trunc('minute', now()),
                       interval '1 minute') as s(ts)
  cross join lateral (
    select (9 - 8 * cos(2 * pi() * (extract(doy from s.ts) - 20) / 365.25)
              + 5 * sin(2 * pi() * (extract(epoch from s.ts) / 3600 - 9) / 24)
              + 2 * sin(2 * pi() * extract(epoch from s.ts) / 3600 / 144))::numeric as temperature,
           (72 - 15 * sin(2 * pi() * (extract(epoch from s.ts) / 3600 - 9) / 24))::numeric as humidity,
           (962 + 7 * sin(2 * pi() * extract(epoch from s.ts) / 3600 / 120))::numeric as pressure
  ) as v;

select private.refresh_hourly(now() - interval '31 days', now() + interval '1 hour');

-- Older hourly values, as if the raw data had already been aggregated and purged.
insert into public.measurements_hourly (
  station_id, hour,
  temperature_avg, temperature_min, temperature_max,
  humidity_avg, humidity_min, humidity_max,
  pressure_avg, pressure_min, pressure_max,
  sample_count
)
select '5a000000-0000-0000-0000-00000000000a', s.hour,
       v.temperature, v.temperature - 0.4, v.temperature + 0.4,
       v.humidity, v.humidity - 2, v.humidity + 2,
       v.pressure, v.pressure - 0.2, v.pressure + 0.2,
       60
  from generate_series(date_trunc('hour', now() - interval '364 days', 'UTC'),
                       date_trunc('hour', now() - interval '30 days', 'UTC') - interval '1 hour',
                       interval '1 hour') as s(hour)
  cross join lateral (
    select 9 - 8 * cos(2 * pi() * (extract(doy from s.hour) - 20) / 365.25)
             + 5 * sin(2 * pi() * (extract(epoch from s.hour) / 3600 - 9) / 24)
             + 2 * sin(2 * pi() * extract(epoch from s.hour) / 3600 / 144) as temperature,
           72 - 15 * sin(2 * pi() * (extract(epoch from s.hour) / 3600 - 9) / 24) as humidity,
           962 + 7 * sin(2 * pi() * extract(epoch from s.hour) / 3600 / 120) as pressure
  ) as v
on conflict (station_id, hour) do nothing;
