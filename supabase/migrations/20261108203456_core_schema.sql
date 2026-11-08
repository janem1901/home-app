-- Core schema for home-app (CLAUDE.md §6).
--
-- * Every table has row level security enabled from the start; policies and
--   grants follow in the row_level_security migration.
-- * Helper functions live in the schema "private", which is not exposed
--   through the Data API.
-- * Columns that clients must not set (household_id, created_by, done_at, ...)
--   are filled by defaults and triggers.

create schema private;
revoke all on schema private from public;
grant usage on schema private to authenticated;

-- ---------------------------------------------------------------------------
-- Households and members
-- ---------------------------------------------------------------------------

create table public.households (
  id   uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 100)
);
alter table public.households enable row level security;

create table public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  household_id uuid not null references public.households (id) on delete restrict,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 50),
  -- Target for composite foreign keys that keep references inside one household.
  unique (household_id, id)
);
alter table public.profiles enable row level security;

-- Household of the signed-in user, NULL for users without a profile (e.g. the
-- station user). Security definer avoids recursive policies on profiles.
create function private.current_household_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.household_id
  from public.profiles p
  where p.id = auth.uid()
$$;
revoke execute on function private.current_household_id() from public;
grant execute on function private.current_household_id() to authenticated;

create table public.notification_settings (
  user_id    uuid primary key default auth.uid() references public.profiles (id) on delete cascade,
  -- ntfy topics act as passwords: random, at least 20 characters (CLAUDE.md §8).
  ntfy_topic text not null check (ntfy_topic ~ '^[A-Za-z0-9_-]{20,64}$')
);
alter table public.notification_settings enable row level security;

-- ---------------------------------------------------------------------------
-- Shopping list
-- ---------------------------------------------------------------------------

create table public.shopping_categories (
  id           uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households (id) on delete cascade,
  name         text not null check (char_length(btrim(name)) between 1 and 50),
  sort_order   integer not null,
  unique (household_id, name),
  unique (household_id, sort_order),
  unique (household_id, id)
);
alter table public.shopping_categories enable row level security;

create table public.shopping_items (
  id           uuid primary key default gen_random_uuid(),
  household_id uuid not null default private.current_household_id()
               references public.households (id) on delete cascade,
  name         text not null check (char_length(btrim(name)) between 1 and 200),
  quantity     text check (char_length(quantity) <= 50),
  -- Filled with the household's "Diverses" category when omitted (trigger below).
  category_id  uuid not null,
  is_done      boolean not null default false,
  done_at      timestamptz,
  done_by      uuid references public.profiles (id) on delete set null,
  created_by   uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now(),
  foreign key (household_id, category_id)
    references public.shopping_categories (household_id, id),
  check (is_done = (done_at is not null))
);
alter table public.shopping_items enable row level security;
create index shopping_items_household_category_idx
  on public.shopping_items (household_id, category_id);

-- ---------------------------------------------------------------------------
-- To-dos
-- ---------------------------------------------------------------------------

create table public.todos (
  id           uuid primary key default gen_random_uuid(),
  household_id uuid not null default private.current_household_id()
               references public.households (id) on delete cascade,
  title        text not null check (char_length(btrim(title)) between 1 and 200),
  notes        text check (char_length(notes) <= 2000),
  due_date     date,
  -- NULL means "both" (all household members).
  assigned_to  uuid,
  is_done      boolean not null default false,
  done_at      timestamptz,
  done_by      uuid references public.profiles (id) on delete set null,
  created_by   uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at   timestamptz not null default now(),
  -- Only members of the same household can be assignees.
  foreign key (household_id, assigned_to)
    references public.profiles (household_id, id) on delete set null (assigned_to),
  check (is_done = (done_at is not null))
);
alter table public.todos enable row level security;
create index todos_household_due_date_idx on public.todos (household_id, due_date);

-- ---------------------------------------------------------------------------
-- Meal plan
-- ---------------------------------------------------------------------------

create table public.meal_plan (
  household_id uuid not null default private.current_household_id()
               references public.households (id) on delete cascade,
  date         date not null,
  dish         text not null check (char_length(btrim(dish)) between 1 and 200),
  updated_by   uuid default auth.uid() references public.profiles (id) on delete set null,
  updated_at   timestamptz not null default now(),
  primary key (household_id, date)
);
alter table public.meal_plan enable row level security;

-- ---------------------------------------------------------------------------
-- Weather station
-- ---------------------------------------------------------------------------

create table public.stations (
  id              uuid primary key default gen_random_uuid(),
  household_id    uuid not null references public.households (id) on delete cascade,
  name            text not null check (char_length(btrim(name)) between 1 and 50),
  station_user_id uuid not null unique references auth.users (id) on delete restrict
);
alter table public.stations enable row level security;

create table public.measurements (
  station_id  uuid not null references public.stations (id) on delete cascade,
  measured_at timestamptz not null,
  -- Ranges follow the BME280 operating range, so a valid reading is never rejected.
  temperature real not null check (temperature between -40 and 85),
  humidity    real not null check (humidity between 0 and 100),
  pressure    real not null check (pressure between 300 and 1100),
  -- Arrival time in the database; drives the hourly aggregation (CLAUDE.md E14).
  received_at timestamptz not null default now(),
  primary key (station_id, measured_at)
);
alter table public.measurements enable row level security;
create index measurements_received_at_idx on public.measurements (received_at);

create table public.measurements_hourly (
  station_id      uuid not null references public.stations (id) on delete cascade,
  hour            timestamptz not null,
  temperature_avg real not null,
  temperature_min real not null,
  temperature_max real not null,
  humidity_avg    real not null,
  humidity_min    real not null,
  humidity_max    real not null,
  pressure_avg    real not null,
  pressure_min    real not null,
  pressure_max    real not null,
  sample_count    integer not null check (sample_count > 0),
  primary key (station_id, hour)
);
alter table public.measurements_hourly enable row level security;

-- ---------------------------------------------------------------------------
-- Trigger functions
-- ---------------------------------------------------------------------------

-- Sets done_at/done_by whenever is_done changes (shopping_items, todos).
create function private.set_done_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.is_done then
    new.done_at := now();
    new.done_by := auth.uid();
  else
    new.done_at := null;
    new.done_by := null;
  end if;
  return new;
end;
$$;

create trigger shopping_items_set_done_fields
  before update of is_done on public.shopping_items
  for each row when (new.is_done is distinct from old.is_done)
  execute function private.set_done_fields();

create trigger todos_set_done_fields
  before update of is_done on public.todos
  for each row when (new.is_done is distinct from old.is_done)
  execute function private.set_done_fields();

-- Uses the household's "Diverses" category when no category is given.
-- The name matches the default list in private.create_household().
create function private.set_default_category()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.category_id is null then
    select c.id
      into new.category_id
      from public.shopping_categories c
     where c.household_id = new.household_id
       and c.name = 'Diverses';
  end if;
  return new;
end;
$$;

create trigger shopping_items_set_default_category
  before insert or update of category_id on public.shopping_items
  for each row execute function private.set_default_category();

-- Records who changed a meal plan entry and when.
create function private.set_updated_fields()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end;
$$;

create trigger meal_plan_set_updated_fields
  before insert or update on public.meal_plan
  for each row execute function private.set_updated_fields();

-- A station user must never become a household member: a profile would give it
-- read access to all household data through current_household_id().
create function private.check_station_user_not_member()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_table_name = 'profiles' then
    if exists (select 1 from public.stations s where s.station_user_id = new.id) then
      raise exception 'user % is a station user and cannot have a profile', new.id;
    end if;
  elsif exists (select 1 from public.profiles p where p.id = new.station_user_id) then
    raise exception 'user % has a profile and cannot be a station user', new.station_user_id;
  end if;
  return new;
end;
$$;

create trigger profiles_check_station_user
  before insert or update of id on public.profiles
  for each row execute function private.check_station_user_not_member();

create trigger stations_check_station_user
  before insert or update of station_user_id on public.stations
  for each row execute function private.check_station_user_not_member();

-- ---------------------------------------------------------------------------
-- Setup helper
-- ---------------------------------------------------------------------------

-- Creates a household with the default shopping categories in store order.
-- Used by seed.sql (local) and bootstrap.sql (production), CLAUDE.md §6.
create function private.create_household(p_name text)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_household_id uuid;
begin
  insert into public.households (name)
  values (p_name)
  returning id into v_household_id;

  insert into public.shopping_categories (household_id, name, sort_order)
  select v_household_id, c.name, c.position::integer * 10
    from unnest(array[
           'Früchte & Gemüse',
           'Brot & Backwaren',
           'Milchprodukte & Eier',
           'Fleisch & Fisch',
           'Vorräte',
           'Tiefkühl',
           'Getränke',
           'Haushalt & Drogerie',
           'Tierbedarf',
           'Diverses'
         ]) with ordinality as c(name, position);

  return v_household_id;
end;
$$;

-- Trigger and setup functions are not meant to be called by API roles.
revoke execute on function private.set_done_fields() from public;
revoke execute on function private.set_default_category() from public;
revoke execute on function private.set_updated_fields() from public;
revoke execute on function private.check_station_user_not_member() from public;
revoke execute on function private.create_household(text) from public;
