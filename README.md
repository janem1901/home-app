# home-app

Shared home app for a two-person household: weather from our own station, shopping list, to-dos and meal plan.

- `web/` – Svelte PWA, hosted on GitHub Pages
- `supabase/` – database schema (migrations), row level security, tests
- `station/` – sensor node on the Raspberry Pi, see [station/README.md](station/README.md)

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

## Web app

Requires Node.js LTS. Copy `web/.env.example` to `web/.env.local` and fill in the values
shown by `supabase status`.

```bash
cd web
npm install
npm run dev     # development server against the local database
npm run check   # type check
npm test        # unit tests
npm run build   # production build in web/dist
```

Pushes to `main` that touch `web/` are built and published on GitHub Pages by
`.github/workflows/deploy.yml`.

## Production setup

The production database is set up once with `supabase/bootstrap.example.sql`; see the
instructions in the file. The filled-in copy `supabase/bootstrap.sql` is gitignored.

GitHub: Pages source «GitHub Actions», repository variables `SUPABASE_URL` and
`SUPABASE_PUBLISHABLE_KEY` (the publishable key, never the secret key).

## Backups

Supabase Free makes no backups. `supabase/backup.ps1` exports the data of the production
database (schema `public`, data only) to `%USERPROFILE%\Backups\home-app` as
`home-app-data_<date>.sql.zip` (about 1 MB) and keeps the newest 12. `backup.log` in that
folder records every run.

- **Before every `supabase db push --remote`:** run `powershell -NoProfile -File supabase\backup.ps1`.
- **Monthly:** the Windows scheduled task `home-app\Monatliches Backup` runs it on the 1st at
  12:00, also on battery, and catches up a missed run when the laptop is on again.

The export contains household data including the ntfy topics: keep it out of the repository
and out of shared folders.

Restore into the same project (e.g. after a faulty migration): unzip, empty the affected
tables, then load the file with `psql` and the connection string from the Supabase
dashboard (Connect). The local Supabase container has `psql`:

```bash
docker exec -i supabase_db_home-app psql "<connection string>" < home-app-data_<date>.sql
```

The file starts with `SET session_replication_role = replica`, so triggers (e.g. the
to-do notifications) do not fire while loading. A restore into a new project also needs the
three auth users with their previous ids (see `profiles.id` and `stations.station_user_id`).
