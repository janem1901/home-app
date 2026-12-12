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
import sqlite3
import sys
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional
from zoneinfo import ZoneInfo

from common import UPLOAD_SETTINGS, Uploader, load_settings, missing_settings, values_valid

DEFAULT_DB = Path.home() / "wetterstation" / "messwerte.db"
DEFAULT_ENV = Path(__file__).resolve().parent / ".env"
DEFAULT_TIMEZONE = "Europe/Zurich"
BATCH_SIZE = 1000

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
    return values_valid(reading.temperature, reading.humidity, reading.pressure)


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
# Command line
# ---------------------------------------------------------------------------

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
    missing = missing_settings(settings, UPLOAD_SETTINGS)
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

    uploader = Uploader.from_settings(settings)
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
