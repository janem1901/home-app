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
