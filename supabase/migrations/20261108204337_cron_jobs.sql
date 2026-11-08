-- Scheduled jobs for the weather data (CLAUDE.md §7). pg_cron runs in UTC.
create extension if not exists pg_cron;

-- Minute 15 of every hour: aggregate everything received in the last two hours.
select cron.schedule(
  'refresh-hourly-measurements',
  '15 * * * *',
  $$select private.refresh_recent_hours()$$
);

-- Daily at 03:30: delete raw measurements older than 1 year.
select cron.schedule(
  'purge-old-measurements',
  '30 3 * * *',
  $$select private.purge_old_measurements()$$
);
