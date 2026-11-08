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

`seed.sql` creates the local users `anna@example.com` and `ben@example.com` (sign in with an
email one-time code, mails arrive in Mailpit at http://127.0.0.1:54324), the station user
`station@example.com` and synthetic weather data for one year.

## Production setup

The production database is set up once with `supabase/bootstrap.example.sql`; see the
instructions in the file. The filled-in copy `supabase/bootstrap.sql` is gitignored.
