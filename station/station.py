#!/usr/bin/env python3
"""Weather station of the home app on the Raspberry Pi (CLAUDE.md §7, phase 5).

Every minute: read the BME280, keep the reading in a local SQLite buffer and check
the alert limits. Every 5 minutes: upload the buffered readings as one batch through
insert_measurements; uploaded rows are deleted, rows that fail stay and are sent
later. While the sensor gives no readings, the station reports that instead. Measures only after the system clock has been synchronised: the Pi has no
real-time clock. Runs as systemd service home-station.service, logs to the journal.

Usage:
    python3 station.py                 run the service loop
    python3 station.py --once          one reading and upload, then exit
    python3 station.py --fake-sensor   simulated sensor for tests off the Pi

Settings: .env (connection, station user, NTFY_TOPIC) and config.toml (limits).
"""
from __future__ import annotations

import argparse
import logging
import math
import signal
import sqlite3
import sys
import threading
import time
import tomllib
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Optional, Protocol

from common import UPLOAD_SETTINGS, Uploader, load_settings, missing_settings, values_valid

HERE = Path(__file__).resolve().parent
DEFAULT_ENV = HERE / ".env"
DEFAULT_CONFIG = HERE / "config.toml"
CLOCK_SYNC_FLAG = Path("/run/systemd/timesync/synchronized")
NTFY_SERVER = "https://ntfy.sh"
BATCH_SIZE = 1000

log = logging.getLogger("home-station")


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------

@dataclass
class AlertLimits:
    temperature_min: float = 16.0
    temperature_max: float = 28.0
    humidity_min: float = 40.0
    humidity_max: float = 60.0
    # How far a value must come back inside the range before its kind can alert again,
    # so a value hovering around a limit does not send a series of alerts.
    temperature_hysteresis: float = 0.5
    humidity_hysteresis: float = 2.0


@dataclass
class Config:
    interval_seconds: float = 60.0
    upload_interval_seconds: float = 300.0
    i2c_address: int = 0x77
    buffer_path: Path = HERE / "buffer.db"
    alerts: AlertLimits = field(default_factory=AlertLimits)


def load_config(path: Path) -> Config:
    """Reads config.toml; missing keys keep their defaults (see config.example.toml)."""
    config = Config()
    if not path.exists():
        return config
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    measurement = data.get("measurement", {})
    config.interval_seconds = float(measurement.get("interval_seconds", config.interval_seconds))
    config.upload_interval_seconds = float(measurement.get("upload_interval_seconds", config.upload_interval_seconds))
    config.i2c_address = int(measurement.get("i2c_address", config.i2c_address))
    if "buffer_path" in measurement:
        buffer_path = Path(measurement["buffer_path"])
        config.buffer_path = buffer_path if buffer_path.is_absolute() else path.parent / buffer_path
    alerts = data.get("alerts", {})
    names = [name for name in AlertLimits.__dataclass_fields__]
    for name in names:
        if name in alerts:
            setattr(config.alerts, name, float(alerts[name]))
    unknown = sorted(set(alerts) - set(names))
    if unknown:
        log.warning("ignoring unknown settings in [alerts] of %s: %s", path.name, ", ".join(unknown))
    return config


# ---------------------------------------------------------------------------
# Readings and buffer
# ---------------------------------------------------------------------------

@dataclass(frozen=True)
class Reading:
    measured_at: datetime  # UTC
    temperature: float
    humidity: float
    pressure: float

    def payload(self) -> dict:
        return {
            "measured_at": self.measured_at.isoformat(),
            "temperature": self.temperature,
            "humidity": self.humidity,
            "pressure": self.pressure,
        }


class Buffer:
    """Readings that are not uploaded yet and the active alerts; both survive restarts."""

    def __init__(self, path: Path | str):
        self.con = sqlite3.connect(str(path))
        self.con.execute(
            "create table if not exists readings ("
            " measured_at text primary key,"
            " temperature real not null,"
            " humidity real not null,"
            " pressure real not null)"
        )
        self.con.execute("create table if not exists active_alerts (tag text primary key)")
        self.con.commit()

    def add(self, reading: Reading) -> None:
        self.con.execute(
            "insert or ignore into readings values (?, ?, ?, ?)",
            (reading.measured_at.isoformat(), reading.temperature, reading.humidity, reading.pressure),
        )
        self.con.commit()

    def pending(self, limit: int = BATCH_SIZE) -> list:
        rows = self.con.execute(
            "select measured_at, temperature, humidity, pressure from readings order by measured_at limit ?",
            (limit,),
        ).fetchall()
        return [Reading(datetime.fromisoformat(row[0]), row[1], row[2], row[3]) for row in rows]

    def remove(self, readings: list) -> None:
        self.con.executemany(
            "delete from readings where measured_at = ?",
            [(reading.measured_at.isoformat(),) for reading in readings],
        )
        self.con.commit()

    def count(self) -> int:
        return self.con.execute("select count(*) from readings").fetchone()[0]

    def active_alerts(self) -> set:
        return {row[0] for row in self.con.execute("select tag from active_alerts")}

    def set_alert_active(self, tag: str, active: bool) -> None:
        if active:
            self.con.execute("insert or ignore into active_alerts values (?)", (tag,))
        else:
            self.con.execute("delete from active_alerts where tag = ?", (tag,))
        self.con.commit()

    def close(self) -> None:
        self.con.close()


# ---------------------------------------------------------------------------
# Sensor
# ---------------------------------------------------------------------------

class Sensor(Protocol):
    def read(self) -> tuple: ...


class Bme280Sensor:
    """BME280 on I2C, read like the old app (advanced driver, one decimal).

    The sensor is set up anew for every reading: after a loose contact it has lost its
    settings and would otherwise return wrong values or errors until the next restart.
    The service also starts while the sensor is missing.
    """

    def __init__(self, address: int):
        import board  # only available on the Pi
        import adafruit_bme280.advanced as adafruit_bme280

        self._address = address
        self._driver = adafruit_bme280.Adafruit_BME280_I2C
        self._open_bus = board.I2C
        self._bus = None

    def read(self) -> tuple:
        if self._bus is None:
            self._bus = self._open_bus()
        sensor = self._driver(self._bus, address=self._address)
        return (
            round(sensor.temperature, 1),
            round(sensor.relative_humidity, 1),
            round(sensor.pressure, 1),
        )


class FakeSensor:
    """Plausible changing values for tests without hardware."""

    def read(self) -> tuple:
        t = time.time()
        return (
            round(21 + 2 * math.sin(t / 600), 1),
            round(50 + 8 * math.sin(t / 900), 1),
            round(960 + math.sin(t / 3600), 1),
        )


# ---------------------------------------------------------------------------
# Alerts: one per excursion and kind
# ---------------------------------------------------------------------------

@dataclass(frozen=True)
class Alert:
    tag: str
    title: str
    message: str


def _number(value: float) -> str:
    return f"{value:.1f}"


class AlertChecker:
    """Alerts once when a value crosses a limit. The kind stays active (no further
    alerts) until the value is back inside the range by the hysteresis; the next
    crossing then alerts again. With a store, active kinds survive restarts."""

    def __init__(self, limits: AlertLimits, store: Optional[Buffer] = None):
        self.limits = limits
        self.store = store
        self.active: set = store.active_alerts() if store else set()
        if self.active:
            log.info("alerts still active from before: %s", ", ".join(sorted(self.active)))

    def check(self, temperature: float, humidity: float) -> list:
        """Alerts that are due now; re-arms the kinds whose value has recovered."""
        limits = self.limits
        t, h = _number(temperature), _number(humidity)
        kinds = [
            (
                temperature < limits.temperature_min,
                temperature >= limits.temperature_min + limits.temperature_hysteresis,
                Alert(
                    "cold_face",
                    f"Temperatur tief: {t} °C",
                    f"Die Temperatur ist auf {t} °C gefallen (Grenze: {_number(limits.temperature_min)} °C).",
                ),
            ),
            (
                temperature > limits.temperature_max,
                temperature <= limits.temperature_max - limits.temperature_hysteresis,
                Alert(
                    "hot_face",
                    f"Temperatur hoch: {t} °C",
                    f"Die Temperatur ist auf {t} °C gestiegen (Grenze: {_number(limits.temperature_max)} °C).",
                ),
            ),
            (
                humidity < limits.humidity_min,
                humidity >= limits.humidity_min + limits.humidity_hysteresis,
                Alert(
                    "cactus",
                    f"Luft sehr trocken: {h} %",
                    f"Die Luftfeuchtigkeit ist auf {h} % gefallen (Grenze: {_number(limits.humidity_min)} %).",
                ),
            ),
            (
                humidity > limits.humidity_max,
                humidity <= limits.humidity_max - limits.humidity_hysteresis,
                Alert(
                    "droplet",
                    f"Luft sehr feucht: {h} %",
                    f"Die Luftfeuchtigkeit ist auf {h} % gestiegen (Grenze: {_number(limits.humidity_max)} %).",
                ),
            ),
        ]
        due = []
        for crossed, recovered, alert in kinds:
            if crossed and alert.tag not in self.active:
                due.append(alert)
            elif recovered and alert.tag in self.active:
                self._set_active(alert.tag, False)
                log.info("alert re-armed, value recovered: %s", alert.tag)
        return due

    def mark_sent(self, tag: str) -> None:
        self._set_active(tag, True)

    def _set_active(self, tag: str, active: bool) -> None:
        if active:
            self.active.add(tag)
        else:
            self.active.discard(tag)
        if self.store:
            self.store.set_alert_active(tag, active)


def send_ntfy(topic: str, alert: Alert, server: str = NTFY_SERVER) -> None:
    """Publishes an alert; title and tags as query parameters, so umlauts are safe."""
    query = urllib.parse.urlencode({"title": alert.title, "priority": "high", "tags": alert.tag})
    request = urllib.request.Request(
        f"{server}/{urllib.parse.quote(topic)}?{query}",
        data=alert.message.encode("utf-8"),
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=15):
        pass


# ---------------------------------------------------------------------------
# Station
# ---------------------------------------------------------------------------

class Station:
    def __init__(
        self,
        config: Config,
        sensor: Sensor,
        buffer: Buffer,
        uploader,
        station_id: str,
        alert_topic: Optional[str],
        notify: Callable = send_ntfy,
        clock: Callable = time.monotonic,
    ):
        self.config = config
        self.sensor = sensor
        self.buffer = buffer
        self.uploader = uploader
        self.station_id = station_id
        self.alert_topic = alert_topic
        self.alerts = AlertChecker(config.alerts, buffer)
        self.notify = notify
        self.clock = clock
        self.failed_reads = 0  # in a row; 0 while the sensor works

    def measure(self) -> Optional[Reading]:
        try:
            temperature, humidity, pressure = self.sensor.read()
        except Exception as error:  # noqa: BLE001 - a sensor hiccup must not stop the service
            self.failed_reads += 1
            log.warning("sensor read failed: %s", error)
            return None
        if not values_valid(temperature, humidity, pressure):
            self.failed_reads += 1
            log.warning("discarding implausible reading T=%s H=%s P=%s", temperature, humidity, pressure)
            return None
        if self.failed_reads:
            log.info("sensor works again after %d failed readings", self.failed_reads)
            self.failed_reads = 0
        reading = Reading(datetime.now(timezone.utc).replace(microsecond=0), temperature, humidity, pressure)
        self.buffer.add(reading)
        log.debug("reading %s T=%s H=%s P=%s", reading.measured_at.isoformat(), temperature, humidity, pressure)
        self.check_alerts(temperature, humidity)
        return reading

    def check_alerts(self, temperature: float, humidity: float) -> None:
        if not self.alert_topic:
            return
        for alert in self.alerts.check(temperature, humidity):
            try:
                self.notify(self.alert_topic, alert)
                self.alerts.mark_sent(alert.tag)
                log.info("alert sent: %s", alert.title)
            except Exception as error:  # noqa: BLE001 - try again with the next reading
                log.warning("alert failed: %s", error)

    def upload(self) -> bool:
        """Uploads everything buffered; returns False if something is left for later."""
        while True:
            readings = self.buffer.pending(BATCH_SIZE)
            if not readings:
                return True
            try:
                new = self.uploader.insert(self.station_id, [reading.payload() for reading in readings], attempts=2)
            except Exception as error:  # noqa: BLE001 - keep the readings and retry later
                log.warning("upload failed, keeping %d buffered readings: %s", self.buffer.count(), error)
                return False
            self.buffer.remove(readings)
            log.info("uploaded %d readings (%d new)", len(readings), new)

    def report_sensor_error(self) -> None:
        """While the sensor fails, tells the app so with every upload cycle."""
        if not self.failed_reads:
            return
        try:
            self.uploader.report_sensor_error(self.station_id)
        except Exception as error:  # noqa: BLE001 - reported again with the next cycle
            log.warning("could not report the sensor error: %s", error)

    def run(self, stop: threading.Event, once: bool = False) -> bool:
        interval = self.config.interval_seconds
        upload_interval = self.config.upload_interval_seconds
        next_measure = self.clock()
        next_upload = self.clock()  # send what is left from before a restart right away
        uploaded = True
        while not stop.is_set():
            now = self.clock()
            if now >= next_measure:
                self.measure()
                next_measure += interval
                if next_measure <= now:  # fell behind, e.g. after a slow upload
                    next_measure = now + interval
            if once or now >= next_upload:
                uploaded = self.upload()
                self.report_sensor_error()
                next_upload = self.clock() + upload_interval
            if once:
                return uploaded
            stop.wait(max(0.5, min(next_measure, next_upload) - self.clock()))
        # Stopping: one last try, so a restart does not delay the readings.
        return self.upload()


def wait_for_clock_sync(stop: threading.Event, flag: Path = CLOCK_SYNC_FLAG, check_seconds: float = 10) -> bool:
    if flag.exists():
        return True
    log.info("waiting for the system clock to be synchronised (no real-time clock)")
    while not stop.wait(check_seconds):
        if flag.exists():
            log.info("system clock synchronised")
            return True
    return False


# ---------------------------------------------------------------------------
# Command line
# ---------------------------------------------------------------------------

def parse_args(argv):
    parser = argparse.ArgumentParser(description="Weather station of the home app.")
    parser.add_argument("--env", type=Path, default=DEFAULT_ENV, help="settings file (.env)")
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG, help="limits (config.toml)")
    parser.add_argument("--once", action="store_true", help="one reading and upload, then exit")
    parser.add_argument("--fake-sensor", action="store_true", help="simulated sensor (tests off the Pi)")
    parser.add_argument("--no-clock-check", action="store_true", help="do not wait for clock sync (tests)")
    parser.add_argument("--verbose", action="store_true", help="log every reading")
    return parser.parse_args(argv)


def main(argv=None) -> int:
    args = parse_args(argv)
    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO, format="%(levelname)s %(message)s")

    settings = load_settings(args.env, (*UPLOAD_SETTINGS, "NTFY_TOPIC"))
    missing = missing_settings(settings, UPLOAD_SETTINGS)
    if missing:
        log.error("missing settings in %s: %s", args.env, ", ".join(missing))
        return 2
    config = load_config(args.config)
    alert_topic = settings.get("NTFY_TOPIC") or None
    if alert_topic and alert_topic.startswith("<"):
        alert_topic = None

    stop = threading.Event()
    for signum in (signal.SIGTERM, signal.SIGINT):
        signal.signal(signum, lambda *_: stop.set())

    if not args.no_clock_check and not wait_for_clock_sync(stop):
        return 0

    sensor = FakeSensor() if args.fake_sensor else Bme280Sensor(config.i2c_address)
    buffer = Buffer(config.buffer_path)
    log.info(
        "station started: every %.0f s, upload every %.0f s, %d readings buffered, alerts %s",
        config.interval_seconds,
        config.upload_interval_seconds,
        buffer.count(),
        "on" if alert_topic else "off (no NTFY_TOPIC)",
    )
    station = Station(
        config,
        sensor,
        buffer,
        Uploader.from_settings(settings, timeout=30),
        settings["STATION_ID"],
        alert_topic,
    )
    try:
        uploaded = station.run(stop, once=args.once)
    finally:
        buffer.close()
    log.info("station stopped")
    return 0 if not args.once or (uploaded and not station.failed_reads) else 1


if __name__ == "__main__":
    sys.exit(main())
