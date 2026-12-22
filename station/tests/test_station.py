"""Tests for station.py without hardware and without network.

Run from the repository root: python -m unittest discover station/tests
"""
import sys
import tempfile
import threading
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import ModuleType
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from common import Uploader  # noqa: E402
from station import (  # noqa: E402
    AlertChecker,
    AlertLimits,
    Bme280Sensor,
    Buffer,
    Config,
    Reading,
    Station,
    load_config,
    wait_for_clock_sync,
)


def reading(minute: int, temperature: float = 21.0) -> Reading:
    return Reading(datetime(2026, 12, 13, 10, minute, tzinfo=timezone.utc), temperature, 50.0, 960.0)


class FixedSensor:
    def __init__(self, *values):
        self.values = list(values)

    def read(self):
        value = self.values.pop(0) if len(self.values) > 1 else self.values[0]
        if isinstance(value, Exception):
            raise value
        return value


class FakeUploader:
    """Fails the first `failures` calls, then accepts everything."""

    def __init__(self, failures: int = 0):
        self.failures = failures
        self.received = []
        self.sensor_errors = 0

    def _fail_if_down(self):
        if self.failures > 0:
            self.failures -= 1
            raise RuntimeError("network down")

    def insert(self, station_id, readings, attempts=4):
        self._fail_if_down()
        self.received.extend(readings)
        return len(readings)

    def report_sensor_error(self, station_id):
        self._fail_if_down()
        self.sensor_errors += 1


class FakeClock:
    def __init__(self):
        self.now = 1000.0

    def __call__(self):
        return self.now


class BufferTest(unittest.TestCase):
    def test_keeps_readings_in_order_and_ignores_duplicates(self):
        buffer = Buffer(":memory:")
        buffer.add(reading(2))
        buffer.add(reading(1))
        buffer.add(reading(1))
        self.assertEqual([r.measured_at.minute for r in buffer.pending()], [1, 2])
        buffer.remove(buffer.pending(1))
        self.assertEqual(buffer.count(), 1)

    def test_survives_a_restart(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "buffer.db"
            first = Buffer(path)
            first.add(reading(1))
            first.close()
            second = Buffer(path)
            self.assertEqual(second.count(), 1)
            second.close()


LIMITS = AlertLimits(
    temperature_min=16, temperature_max=28, humidity_min=40, humidity_max=60,
    temperature_hysteresis=0.5, humidity_hysteresis=2,
)


class AlertCheckerTest(unittest.TestCase):
    def setUp(self):
        self.checker = AlertChecker(LIMITS)

    def tags(self, temperature, humidity=50.0):
        """Checks one reading and marks its alerts as sent, like the station does."""
        tags = [alert.tag for alert in self.checker.check(temperature, humidity)]
        for tag in tags:
            self.checker.mark_sent(tag)
        return tags

    def test_values_within_limits_give_no_alert(self):
        self.assertEqual(self.checker.check(21.0, 50.0), [])

    def test_each_limit_has_its_own_alert(self):
        self.assertEqual([a.tag for a in self.checker.check(15.0, 70.0)], ["cold_face", "droplet"])
        self.assertEqual([a.tag for a in self.checker.check(29.0, 35.0)], ["hot_face", "cactus"])

    def test_alerts_once_while_the_value_stays_outside(self):
        self.assertEqual(self.tags(15.0), ["cold_face"])
        self.assertEqual(self.tags(15.0), [])
        self.assertEqual(self.tags(12.0), [])

    def test_alerts_again_after_the_value_has_recovered(self):
        self.assertEqual(self.tags(29.0), ["hot_face"])
        self.assertEqual(self.tags(27.5), [])  # 0.5 °C below the limit: recovered
        self.assertEqual(self.tags(28.1), ["hot_face"])

    def test_hovering_around_the_limit_sends_no_series(self):
        self.assertEqual(self.tags(21.0, 39.9), ["cactus"])
        for humidity in (40.1, 39.8, 41.9, 39.5):  # never 2 % above the limit
            self.assertEqual(self.tags(21.0, humidity), [])
        self.assertEqual(self.tags(21.0, 42.0), [])
        self.assertEqual(self.tags(21.0, 39.9), ["cactus"])

    def test_unsent_alert_is_due_again_with_the_next_reading(self):
        self.assertEqual([a.tag for a in self.checker.check(15.0, 50.0)], ["cold_face"])
        self.assertEqual([a.tag for a in self.checker.check(15.0, 50.0)], ["cold_face"])

    def test_active_alerts_survive_a_restart(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "buffer.db"
            before = Buffer(path)
            self.checker = AlertChecker(LIMITS, before)
            self.assertEqual(self.tags(15.0, 65.0), ["cold_face", "droplet"])
            before.close()

            after = Buffer(path)
            self.checker = AlertChecker(LIMITS, after)
            self.assertEqual(self.tags(15.0, 50.0), [])  # still cold, humidity recovered
            self.assertEqual(after.active_alerts(), {"cold_face"})
            after.close()

    def test_texts_are_german_with_one_decimal(self):
        alert = self.checker.check(15.04, 50.0)[0]
        self.assertEqual(alert.title, "Temperatur tief: 15.0 °C")
        self.assertIn("Grenze: 16.0 °C", alert.message)


class StationTest(unittest.TestCase):
    def make_station(self, sensor, uploader, notify=None, topic="household-topic-0123456789"):
        clock = FakeClock()
        sent = []
        station = Station(
            Config(),
            sensor,
            Buffer(":memory:"),
            uploader,
            "station-id",
            topic,
            notify=notify or (lambda topic, alert: sent.append(alert.tag)),
            clock=clock,
        )
        return station, clock, sent

    def test_once_measures_and_uploads(self):
        uploader = FakeUploader()
        station, _, _ = self.make_station(FixedSensor((21.3, 48.0, 961.2)), uploader)
        self.assertTrue(station.run(threading.Event(), once=True))
        self.assertEqual(len(uploader.received), 1)
        self.assertEqual(uploader.received[0]["temperature"], 21.3)
        self.assertEqual(station.buffer.count(), 0)

    def test_failed_upload_keeps_the_readings_for_later(self):
        uploader = FakeUploader(failures=1)
        station, _, _ = self.make_station(FixedSensor((21.3, 48.0, 961.2)), uploader)
        self.assertFalse(station.run(threading.Event(), once=True))
        self.assertEqual(station.buffer.count(), 1)
        self.assertTrue(station.upload())
        self.assertEqual(len(uploader.received), 1)
        self.assertEqual(station.buffer.count(), 0)

    def test_sensor_errors_and_implausible_values_are_skipped(self):
        uploader = FakeUploader()
        station, _, _ = self.make_station(FixedSensor(OSError("i2c"), (120.0, 50.0, 960.0)), uploader)
        self.assertIsNone(station.measure())
        self.assertIsNone(station.measure())
        self.assertEqual(station.buffer.count(), 0)

    def test_alert_is_sent_once_and_retried_if_sending_failed(self):
        attempts = []

        def flaky_notify(topic, alert):
            attempts.append(alert.tag)
            if len(attempts) == 1:
                raise OSError("ntfy unreachable")

        station, _, _ = self.make_station(FixedSensor((15.0, 50.0, 960.0)), FakeUploader(), notify=flaky_notify)
        station.measure()  # fails, not marked as sent
        station.measure()  # sent
        for _ in range(60):
            station.measure()  # still too cold: no further alert
        self.assertEqual(attempts, ["cold_face", "cold_face"])

    def test_new_alert_after_recovery(self):
        sensor = FixedSensor((15.0, 50.0, 960.0), (15.8, 50.0, 960.0), (16.5, 50.0, 960.0), (15.9, 50.0, 960.0))
        station, _, sent = self.make_station(sensor, FakeUploader())
        for _ in range(4):
            station.measure()
        self.assertEqual(sent, ["cold_face", "cold_face"])

    def test_no_alerts_without_topic(self):
        station, _, sent = self.make_station(FixedSensor((15.0, 50.0, 960.0)), FakeUploader(), topic=None)
        station.measure()
        self.assertEqual(sent, [])

    def test_readings_get_utc_time_in_seconds(self):
        station, _, _ = self.make_station(FixedSensor((21.0, 50.0, 960.0)), FakeUploader())
        value = station.measure()
        self.assertEqual(value.measured_at.tzinfo, timezone.utc)
        self.assertEqual(value.measured_at.microsecond, 0)
        self.assertLess(abs(datetime.now(timezone.utc) - value.measured_at), timedelta(seconds=5))


    def test_sensor_error_is_reported_until_the_sensor_works_again(self):
        uploader = FakeUploader()
        sensor = FixedSensor(OSError("i2c"), (120.0, 50.0, 960.0), (21.0, 50.0, 960.0))
        station, _, _ = self.make_station(sensor, uploader)
        for expected in (1, 2, 2):  # no answer, implausible value, works again
            station.measure()
            station.report_sensor_error()
            self.assertEqual(uploader.sensor_errors, expected)
        self.assertEqual(station.failed_reads, 0)

    def test_run_reports_the_sensor_error_after_the_upload(self):
        uploader = FakeUploader()
        station, _, _ = self.make_station(FixedSensor(OSError("i2c")), uploader)
        station.buffer.add(reading(1))
        self.assertTrue(station.run(threading.Event(), once=True))
        self.assertEqual((len(uploader.received), uploader.sensor_errors), (1, 1))

    def test_failed_report_does_not_stop_the_station(self):
        uploader = FakeUploader(failures=1)
        station, _, _ = self.make_station(FixedSensor(OSError("i2c")), uploader)
        station.measure()
        station.report_sensor_error()  # network down, only logged
        station.report_sensor_error()
        self.assertEqual(uploader.sensor_errors, 1)


class Bme280SensorTest(unittest.TestCase):
    """The real sensor class with a simulated driver; hardware libraries exist only on the Pi."""

    def setUp(self):
        test = self
        self.connected = True
        self.buses_opened = 0

        class Driver:
            temperature, relative_humidity, pressure = 21.04, 50.06, 960.0

            def __init__(self, bus, address):
                if not test.connected:
                    raise ValueError(f"No I2C device at address: {address:#x}")

        board, package, advanced = ModuleType("board"), ModuleType("adafruit_bme280"), ModuleType("advanced")
        board.I2C = self.open_bus
        advanced.Adafruit_BME280_I2C = Driver
        package.advanced = advanced
        modules = {"board": board, "adafruit_bme280": package, "adafruit_bme280.advanced": advanced}
        patcher = mock.patch.dict(sys.modules, modules)
        patcher.start()
        self.addCleanup(patcher.stop)

    def open_bus(self):
        self.buses_opened += 1
        return object()

    def test_recovers_without_a_restart(self):
        sensor = Bme280Sensor(0x77)
        self.assertEqual(sensor.read(), (21.0, 50.1, 960.0))
        self.connected = False
        with self.assertRaises(ValueError):
            sensor.read()
        self.connected = True
        self.assertEqual(sensor.read(), (21.0, 50.1, 960.0))
        self.assertEqual(self.buses_opened, 1)

    def test_starts_while_the_sensor_is_missing(self):
        self.connected = False
        sensor = Bme280Sensor(0x77)
        with self.assertRaises(ValueError):
            sensor.read()


class UploaderTest(unittest.TestCase):
    def test_calls_the_database_functions_as_the_station_user(self):
        calls = []

        def request(method, path, body, headers):
            calls.append((path, body, headers.get("Authorization")))
            if path.startswith("/auth/"):
                return 200, b'{"access_token": "token", "expires_in": 3600}'
            return (200, b"2") if path.endswith("insert_measurements") else (204, b"")

        uploader = Uploader("https://example.test", "key", "station@example.test", "password")
        with mock.patch.object(uploader, "_request", request):
            self.assertEqual(uploader.insert("station-id", [{}, {}]), 2)
            uploader.report_sensor_error("station-id")
        self.assertEqual(calls[1:], [
            ("/rest/v1/rpc/insert_measurements", {"station_id": "station-id", "readings": [{}, {}]}, "Bearer token"),
            ("/rest/v1/rpc/report_sensor_error", {"station_id": "station-id"}, "Bearer token"),
        ])


class ConfigTest(unittest.TestCase):
    def test_defaults_without_file(self):
        config = load_config(Path("does-not-exist.toml"))
        self.assertEqual(config.interval_seconds, 60)
        self.assertEqual(config.i2c_address, 0x77)
        self.assertEqual(config.alerts.temperature_max, 28)

    def test_reads_limits_and_relative_buffer_path(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "config.toml"
            path.write_text(
                '[measurement]\ni2c_address = 0x76\nbuffer_path = "data/buffer.db"\n'
                "[alerts]\ntemperature_min = 18\n",
                encoding="utf-8",
            )
            config = load_config(path)
            self.assertEqual(config.i2c_address, 0x76)
            self.assertEqual(config.buffer_path, Path(folder) / "data" / "buffer.db")
            self.assertEqual(config.alerts.temperature_min, 18)
            self.assertEqual(config.alerts.humidity_max, 60)

    def test_example_config_is_valid(self):
        with self.assertNoLogs("home-station", "WARNING"):
            config = load_config(Path(__file__).resolve().parents[1] / "config.example.toml")
        self.assertEqual(config.upload_interval_seconds, 300)
        self.assertEqual(config.alerts.temperature_hysteresis, 0.5)
        self.assertEqual(config.alerts.humidity_hysteresis, 2)

    def test_unknown_alert_settings_are_ignored_with_a_warning(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "config.toml"
            path.write_text("[alerts]\nrepeat_minutes = 30\nhumidity_max = 65\n", encoding="utf-8")
            with self.assertLogs("home-station", "WARNING") as logs:
                config = load_config(path)
            self.assertIn("repeat_minutes", logs.output[0])
            self.assertEqual(config.alerts.humidity_max, 65)


class ClockSyncTest(unittest.TestCase):
    def test_returns_at_once_when_synchronised(self):
        with tempfile.TemporaryDirectory() as folder:
            flag = Path(folder) / "synchronized"
            flag.touch()
            self.assertTrue(wait_for_clock_sync(threading.Event(), flag))

    def test_stops_waiting_when_the_service_stops(self):
        stop = threading.Event()
        stop.set()
        self.assertFalse(wait_for_clock_sync(stop, Path("missing-flag"), check_seconds=0.01))


if __name__ == "__main__":
    unittest.main()
