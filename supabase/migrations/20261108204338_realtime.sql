-- Realtime sync between the devices (CLAUDE.md §6).
-- Realtime applies the RLS policies of these tables to postgres_changes subscriptions.
alter publication supabase_realtime
  add table public.shopping_items, public.todos, public.meal_plan;
