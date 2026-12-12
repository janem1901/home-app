#!/usr/bin/env python3
"""Imports the weather data of the old Flask app into Supabase (CLAUDE.md §12, phase 2).

Reads ~/wetterstation/messwerte.db read-only, converts the naive local timestamps to
UTC and uploads the readings as the station user. Readings that already exist are
ignored, so the import can run any number of times; phase 5 runs it again to close
the gap before the old app is switched off.

Readings taken right after a reboot carry the stale clock of the Pi, which has no
real-time clock. They are skipped, see find_stale_rows().

Usage:
    python3 import_legacy.py --dry-run          # analyse only, no upload
    python3 import_legacy.py                    # upload everything
    python3 import_legacy.py --since 2026-12-01 # upload readings from this local date on

Uses only the Python standard library (3.9+).
"""
from __future__ import annotations

import argparse
import json
import os
import sqlite3
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional
from zoneinfo import ZoneInfo

DEFAULT_DB = Path.home() / "wetterstation" / "messwerte.db"
DEFAULT_ENV = Path(__file__).resolve().parent / ".env"
DEFAULT_TIMEZONE = "Europe/Zurich"
BATCH_SIZE = 1000
REQUIRED_SETTINGS = (
    "SUPABASE_URL",
    "SUPABASE_PUBLISHABLE_KEY",
    "STATION_EMAIL",
    "STATION_PASSWORD",
    "STATION_ID",
)

# Value ranges of public.measurements (BME280 operating range). A value outside
# would make the database reject the whole batch.
VALID_RANGES = {
    "temperature": (-40.0, 85.0),
    "humidity": (0.0, 100.0),
    "pressure": (300.0, 1100.0),
}

# The old app reads the sensor every 60 s (sometimes 100 or 140 s). After a reboot
# its first reading still has the stale clock and the clock jumps right after it.
SHORT_INTERVAL_S = 50
JUMP_AFTER_SHORT_S = 150
ISOLATED_GAP_S = 200


@dataclass
class Reading:
    legacy_id: int
    local_time: str
    measured_at: Optional[datetime]  # UTC; None if the local time does not exist
    temperature: Optional[float]
    humidity: Optional[float]
    pressure: Optional[float]


# ---------------------------------------------------------------------------
# Time conversion and cleaning
# ---------------------------------------------------------------------------

def to_utc(naive: datetime, tz: ZoneInfo, previous: Optional[datetime]) -> Optional[datetime]:
    """Converts a naive local time to UTC.

    Ambiguous times (the repeated hour when daylight saving time ends) are resolved
    by order: as soon as the first occurrence would go back in time, the second one
    is meant. Returns None for local times that do not exist (skipped hour in spring).
    """
    first = naive.replace(tzinfo=tz, fold=0)
    second = naive.replace(tzinfo=tz, fold=1)
    candidate = first
    if first.utcoffset() != second.utcoffset() and previous is not None:
        if first.astimezone(timezone.utc) < previous:
            candidate = second
    utc = candidate.astimezone(timezone.utc)
    if utc.astimezone(tz).replace(tzinfo=None) != naive:
        return None
    return utc


def find_stale_rows(times: list) -> set:
    """Returns the indices of readings taken before the clock synced after a boot.

    Pattern A: the clock went back or almost stood still, and jumps forward right after.
    Pattern B: an isolated reading between two gaps, i.e. the first reading after an
    outage, followed by the clock correction.
    """
    stale = set()
    for i in range(1, len(times)):
        previous, current = times[i - 1], times[i]
        if previous is None or current is None:
            continue
        before = (current - previous).total_seconds()
        if i == len(times) - 1:
            if before < 0:
                stale.add(i)
            continue
        following = times[i + 1]
        if following is None:
            continue
        after = (following - current).total_seconds()
        if before < SHORT_INTERVAL_S and after > JUMP_AFTER_SHORT_S:
            stale.add(i)
        elif before > ISOLATED_GAP_S and after > ISOLATED_GAP_S:
            stale.add(i)
    return stale


def is_valid(reading: Reading) -> bool:
    for name, (low, high) in VALID_RANGES.items():
        value = getattr(reading, name)
        if value is None or not low <= value <= high:
            return False
    return True


def read_legacy(db_path: Path, tz: ZoneInfo) -> list:
    """Reads all readings in insertion order and converts their timestamps to UTC."""
    con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=10)
    try:
        rows = con.execute(
            "select id, zeitpunkt, temperatur, feuchtigkeit, luftdruck "
            "from messungen order by id"
        ).fetchall()
    finally:
        con.close()

    readings = []
    previous = None
    for legacy_id, local_time, temperature, humidity, pressure in rows:
        measured_at = to_utc(datetime.fromisoformat(local_time), tz, previous)
        if measured_at is not None:
            previous = measured_at
        readings.append(Reading(legacy_id, local_time, measured_at, temperature, humidity, pressure))
    return readings


# ---------------------------------------------------------------------------
# Upload
# ---------------------------------------------------------------------------

class Uploader:
    """Uploads measurements through the Data API as the station user."""

    def __init__(self, url: str, publishable_key: str, email: str, password: str):
        self.url = url.rstrip("/")
        self.key = publishable_key
        self.email = email
        self.password = password
        self.token = None
        self.token_valid_until = 0.0

    def _request(self, method: str, path: str, body, headers: dict):
        data = json.dumps(body).encode("utf-8")
        request = urllib.request.Request(self.url + path, data=data, method=method)
        request.add_header("apikey", self.key)
        request.add_header("Content-Type", "application/json")
        for name, value in headers.items():
            request.add_header(name, value)
        with urllib.request.urlopen(request, timeout=60) as response:
            return response.status, response.read()

    def _login(self):
        try:
            _, payload = self._request(
                "POST",
                "/auth/v1/token?grant_type=password",
                {"email": self.email, "password": self.password},
                {},
            )
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", "replace")
            raise RuntimeError(f"login as {self.email} failed ({error.code}): {detail}") from error
        session = json.loads(payload)
        self.token = session["access_token"]
        self.token_valid_until = time.monotonic() + int(session.get("expires_in", 3600)) - 120

    def insert(self, station_id: str, readings: list, attempts: int = 4) -> int:
        """Uploads readings and returns how many were new; existing ones are ignored.

        Uses the function insert_measurements: a plain upsert through the Data API would
        need read access, which the station user does not have.
        """
        for attempt in range(1, attempts + 1):
            if self.token is None or time.monotonic() > self.token_valid_until:
                self._login()
            try:
                _, payload = self._request(
                    "POST",
                    "/rest/v1/rpc/insert_measurements",
                    {"station_id": station_id, "readings": readings},
                    {"Authorization": f"Bearer {self.token}"},
                )
                return int(json.loads(payload))
            except urllib.error.HTTPError as error:
                detail = error.read().decode("utf-8", "replace")
                if error.code == 401:
                    self.token = None
                elif error.code < 500 or attempt == attempts:
                    raise RuntimeError(f"upload failed ({error.code}): {detail}") from error
            except urllib.error.URLError as error:
                if attempt == attempts:
                    raise RuntimeError(f"upload failed: {error.reason}") from error
            time.sleep(2 ** attempt)


# ---------------------------------------------------------------------------
# Command line
# ---------------------------------------------------------------------------

def load_settings(env_path: Path) -> dict:
    """Reads KEY=VALUE lines from env_path; real environment variables take precedence."""
    settings = {}
    if env_path.exists():
        for line in env_path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            settings[key.strip()] = value.strip().strip('"').strip("'")
    for key in REQUIRED_SETTINGS:
        if os.environ.get(key):
            settings[key] = os.environ[key]
    return settings


def parse_args(argv):
    parser = argparse.ArgumentParser(description="Import legacy weather data into Supabase.")
    parser.add_argument("--db", type=Path, default=DEFAULT_DB, help="legacy SQLite database")
    parser.add_argument("--env", type=Path, default=DEFAULT_ENV, help="settings file (.env)")
    parser.add_argument("--timezone", default=DEFAULT_TIMEZONE,
                        help="time zone of the legacy timestamps (see timedatectl)")
    parser.add_argument("--since", help="only readings from this local date/time on, e.g. 2026-12-01")
    parser.add_argument("--dry-run", action="store_true", help="analyse only, upload nothing")
    return parser.parse_args(argv)


def main(argv=None) -> int:
    args = parse_args(argv)
    tz = ZoneInfo(args.timezone)
    settings = load_settings(args.env)
    missing = [key for key in REQUIRED_SETTINGS if not settings.get(key)]
    if missing and not args.dry_run:
        print(f"missing settings in {args.env}: {', '.join(missing)}", file=sys.stderr)
        return 2

    readings = read_legacy(args.db, tz)
    stale = find_stale_rows([r.measured_at for r in readings])
    since = to_utc(datetime.fromisoformat(args.since), tz, None) if args.since else None

    selected, skipped_stale, skipped_missing, skipped_invalid = [], [], [], []
    for index, reading in enumerate(readings):
        if reading.measured_at is None:
            skipped_missing.append(reading)
        elif since is not None and reading.measured_at < since:
            continue
        elif index in stale:
            skipped_stale.append(reading)
        elif not is_valid(reading):
            skipped_invalid.append(reading)
        else:
            selected.append(reading)

    print(f"legacy readings:         {len(readings)}")
    if since is not None:
        print(f"since (UTC):             {since.isoformat()}")
    print(f"skipped, stale clock:    {len(skipped_stale)}")
    for reading in skipped_stale:
        print(f"    id {reading.legacy_id} {reading.local_time}")
    print(f"skipped, no such time:   {len(skipped_missing)}")
    print(f"skipped, invalid values: {len(skipped_invalid)}")
    for reading in skipped_invalid:
        print(f"    id {reading.legacy_id} {reading.local_time} "
              f"T={reading.temperature} H={reading.humidity} P={reading.pressure}")
    print(f"to upload:               {len(selected)}")
    if selected:
        print(f"range (UTC):             {min(r.measured_at for r in selected).isoformat()} "
              f".. {max(r.measured_at for r in selected).isoformat()}")

    if args.dry_run or not selected:
        return 0

    uploader = Uploader(settings["SUPABASE_URL"], settings["SUPABASE_PUBLISHABLE_KEY"],
                        settings["STATION_EMAIL"], settings["STATION_PASSWORD"])
    station_id = settings["STATION_ID"]
    batches = (len(selected) + BATCH_SIZE - 1) // BATCH_SIZE
    inserted = 0
    for number, start in enumerate(range(0, len(selected), BATCH_SIZE), 1):
        batch = selected[start:start + BATCH_SIZE]
        inserted += uploader.insert(station_id, [
            {
                "measured_at": r.measured_at.isoformat(),
                "temperature": r.temperature,
                "humidity": r.humidity,
                "pressure": r.pressure,
            }
            for r in batch
        ])
        if number % 10 == 0 or number == batches:
            print(f"uploaded batch {number}/{batches}")
    print(f"new readings: {inserted}, already present: {len(selected) - inserted}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
