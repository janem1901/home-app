# Weather station (Raspberry Pi)

Operating guide for the sensor node of the home app (CLAUDE.md §7). The Pi only measures
and uploads; the app, the lists and the charts run without it (E3).

## What runs where

| Part | Details |
|---|---|
| Hardware | Raspberry Pi Zero 2 W, BME280 (SEENGREAT module) on I2C address `0x77` |
| Access | `ssh wetterstation` (Tailscale name, key `~/.ssh/home_app_pi` on Jonas' laptop); at home also `ssh -o HostName=wetterstation.local wetterstation` |
| Code | `~/home-app` (clone of this repository), working directory `~/home-app/station` |
| Service | `home-station.service` runs `station.py` with `~/home-app/station/.venv` |
| Settings | `station/.env` (connection, station user, alert topic) and `station/config.toml` (limits); both gitignored |
| Buffer | `station/buffer.db` (SQLite): readings not uploaded yet |

## How the station works

1. After boot it waits until the clock is synchronised (`/run/systemd/timesync/synchronized`);
   the Pi has no real-time clock, so readings before that would carry a stale time.
2. Every 60 s it reads the sensor (one decimal, as the old app) and stores the reading in the buffer.
   The sensor is set up anew for every reading, so the station recovers from a loose contact
   without a restart.
3. Every 5 minutes it uploads the buffer through the database function `insert_measurements`.
   Uploaded rows are deleted; after a failure they stay and are sent with the next upload.
4. A value that leaves the limits in `config.toml` triggers one ntfy alert to the household
   topic (`NTFY_TOPIC` in `.env`). The same kind alerts again only after the value has come
   back inside the range by the hysteresis (0.5 °C, 2 %). Active alerts are kept in the
   buffer file, so a restart does not repeat them.
5. While the sensor gives no readings, the station reports that with every upload cycle
   (database function `report_sensor_error`).

When no reading arrived for 15 minutes, the app shows «Sensor antwortet nicht seit …» if the
station still reports, otherwise «Station offline seit …».

## Everyday commands

```bash
systemctl status home-station.service          # running?
journalctl -u home-station.service -f          # live log (Ctrl+C to leave)
journalctl -u home-station.service --since today
journalctl -u home-station.service -b -1       # log before the last restart
sudo systemctl restart home-station.service    # after changing .env or config.toml
sudo systemctl stop home-station.service       # e.g. before working on the sensor
```

Readings still in the buffer:

```bash
cd ~/home-app/station && .venv/bin/python -c "import sqlite3; print(sqlite3.connect('buffer.db').execute('select count(*) from readings').fetchone()[0])"
```

A one-off reading with upload, without the service (stop the service first, the sensor
must never be read by two programs):

```bash
cd ~/home-app/station && .venv/bin/python station.py --once
```

## Changing settings

| What | Where | Then |
|---|---|---|
| Alert limits, intervals | `config.toml` (see `config.example.toml`) | restart the service |
| Alert topic | `NTFY_TOPIC` in `.env` (random, at least 20 characters) | restart, subscribe to the new topic in the ntfy app on both phones |
| Password of the station user | Supabase SQL editor (see below), then `STATION_PASSWORD` in `.env` | restart |

New password for the station user (run in the Supabase SQL editor, then delete the query):

```sql
update auth.users
   set encrypted_password = extensions.crypt('NEW_PASSWORD', extensions.gen_salt('bf')),
       updated_at = now()
 where email = '<station user e-mail>';
```

## Updating the code

```bash
cd ~/home-app && git pull --ff-only
cd station && .venv/bin/pip install -r requirements.txt   # only if requirements.txt changed
sudo systemctl restart home-station.service
```

## Installing on a fresh SD card

1. Raspberry Pi OS (64 bit), user `pi`, WLAN, SSH; enable I2C (`sudo raspi-config` →
   Interface Options → I2C). Optionally install Tailscale.
2. Add the laptop's SSH key to `~/.ssh/authorized_keys`.
3. Code and environment:
   ```bash
   git clone https://github.com/janem1901/home-app.git ~/home-app
   cd ~/home-app/station
   python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
   cp config.example.toml config.toml
   cp .env.example .env && chmod 600 .env && nano .env
   ```
   Values for `.env`: project URL and publishable key (Supabase → Project Settings → API Keys),
   e-mail and password of the station user, `STATION_ID` (printed by `bootstrap.sql`, or
   `select id from stations` in the SQL editor), household `NTFY_TOPIC`.
4. Probe and service:
   ```bash
   .venv/bin/python station.py --once
   sudo cp home-station.service /etc/systemd/system/
   sudo systemctl daemon-reload && sudo systemctl enable --now home-station.service
   ```

## WLAN watchdog

`wlan-watchdog.timer` runs `wlan-watchdog.sh` 5 minutes after boot and then every
5 minutes. If neither the internet nor the router answers, it switches the WLAN off and
on and, if that does not help, restarts NetworkManager. If only the internet is down
(router reachable), it does nothing.

```bash
systemctl list-timers wlan-watchdog.timer      # next run
journalctl -u wlan-watchdog.service            # what it did (silent while all is well)
sudo /usr/local/bin/wlan-watchdog.sh --dry-run --simulate-offline   # test the decision only
```

Installation (also after changes to the script):

```bash
cd ~/home-app/station
sudo install -m 755 wlan-watchdog.sh /usr/local/bin/wlan-watchdog.sh
sudo install -m 644 wlan-watchdog.service wlan-watchdog.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now wlan-watchdog.timer
```

It replaces an older script of the same name that was never scheduled and restarted
`dhcpcd`, which this system does not use (backup on Jonas' laptop).

## Journal

Raspberry Pi OS keeps the journal in memory only, so it is lost when the Pi is unplugged.
`60-persistent-journal.conf` stores it on the SD card, limited to 50 MB:

```bash
sudo install -D -m 644 ~/home-app/station/60-persistent-journal.conf /etc/systemd/journald.conf.d/60-persistent-journal.conf
sudo systemctl restart systemd-journald && sudo journalctl --flush
journalctl --list-boots                        # more than one line after the next restart
```

## Troubleshooting

| Symptom | Check |
|---|---|
| App shows «Station offline» | `systemctl status home-station.service`; Pi reachable at all (power, WLAN)? `journalctl -u wlan-watchdog.service` |
| Log: `waiting for the system clock to be synchronised` | no internet yet; the station starts measuring once NTP works |
| Log: `upload failed, keeping … buffered readings` | network or Supabase unreachable; nothing is lost, the buffer is sent later |
| Log: `login as … failed (400)` | wrong `STATION_PASSWORD` in `.env` |
| App shows «Sensor antwortet nicht», log: `sensor read failed` | `/usr/sbin/i2cdetect -y 1` must list `77`. If not: `sudo systemctl poweroff`, unplug, reseat the four sensor wires. Otherwise I2C enabled, `ls /dev/i2c-1`, user `pi` in group `i2c` |
| No alerts on the phones | `alerts on` in the start message of the log? topic subscribed in the ntfy app? |

## History

The station replaced the old Flask app (`~/wetterstation`, `wetterstation.service`) on
13 December 2026. Its readings from 22 March 2026 on were copied with
`import_legacy.py`; a backup of the old app and its database is on Jonas' laptop
(`Desktop\Jonas\Wetterstation\Sicherung-2026-12-13`). To import again from the backup:
`python3 import_legacy.py --db <path to messwerte.db> --dry-run` (existing readings are ignored).
