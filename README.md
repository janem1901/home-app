# home-app

Shared home app for a two-person household: weather from our own station, shopping list, to-dos and meal plan.

- `web/` – Svelte PWA, hosted on GitHub Pages
- `supabase/` – database schema (migrations), row level security, tests
- `station/` – sensor node on the Raspberry Pi

The project brief with architecture and decisions is in [CLAUDE.md](CLAUDE.md).

## Local database

Requires Docker Desktop and the Supabase CLI.

```bash
supabase start      # start the local stack
supabase db reset   # apply migrations and seed.sql
supabase test db    # run the pgTAP tests
```
