"""Tests for the time conversion and cleaning of import_legacy.py.

Run from the repository root: python -m unittest discover station/tests
"""
import sys
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from import_legacy import Reading, find_stale_rows, is_valid, to_utc  # noqa: E402

ZURICH = ZoneInfo("Europe/Zurich")


def utc(text):
    return datetime.fromisoformat(text).replace(tzinfo=timezone.utc)


def convert(local_times):
    result, previous = [], None
    for text in local_times:
        value = to_utc(datetime.fromisoformat(text), ZURICH, previous)
        result.append(value)
        previous = value or previous
    return result


def series(start, intervals):
    """UTC times starting at start, each following after the given number of seconds."""
    times = [utc(start)]
    for seconds in intervals:
        times.append(times[-1] + timedelta(seconds=seconds))
    return times


class ToUtcTest(unittest.TestCase):
    def test_summer_and_winter_offsets(self):
        self.assertEqual(convert(["2026-07-01T12:00:00"]), [utc("2026-07-01T10:00:00")])
        self.assertEqual(convert(["2026-12-01T12:00:00"]), [utc("2026-12-01T11:00:00")])

    def test_repeated_hour_when_dst_ends(self):
        # 25 Oct 2026: 03:00 CEST becomes 02:00 CET, so 02:xx occurs twice.
        result = convert([
            "2026-10-25T01:59:00",
            "2026-10-25T02:00:00",
            "2026-10-25T02:59:00",
            "2026-10-25T02:00:00",
            "2026-10-25T02:59:00",
            "2026-10-25T03:00:00",
        ])
        self.assertEqual(result, [
            utc("2026-10-24T23:59:00"),
            utc("2026-10-25T00:00:00"),
            utc("2026-10-25T00:59:00"),
            utc("2026-10-25T01:00:00"),
            utc("2026-10-25T01:59:00"),
            utc("2026-10-25T02:00:00"),
        ])

    def test_skipped_hour_when_dst_starts(self):
        # 29 Mar 2026: 02:00 CET becomes 03:00 CEST, 02:30 does not exist.
        self.assertEqual(convert(["2026-03-29T02:30:00"]), [None])

    def test_microseconds_are_kept(self):
        self.assertEqual(convert(["2026-03-22T20:35:11.195018"]),
                         [utc("2026-03-22T19:35:11.195018")])


class FindStaleRowsTest(unittest.TestCase):
    def test_reading_with_clock_going_back(self):
        # Real-world case (legacy id 112437): reboot after a month, the first reading
        # gets the stale time, then the clock jumps forward.
        times = series("2026-11-10T08:40:26", [60, 60, -28, 2805574, 60])
        self.assertEqual(find_stale_rows(times), {3})

    def test_reading_with_clock_almost_standing_still(self):
        times = series("2026-04-05T19:00:16", [60, 60, 8, 158279, 60])
        self.assertEqual(find_stale_rows(times), {3})

    def test_isolated_reading_between_two_gaps(self):
        times = series("2026-06-18T19:37:59", [60, 252662, 3777583, 60])
        self.assertEqual(find_stale_rows(times), {2})

    def test_regular_and_slow_intervals_are_kept(self):
        times = series("2026-03-24T16:24:13", [60, 100, 100, 140, 140, 61, 60])
        self.assertEqual(find_stale_rows(times), set())

    def test_service_restart_without_reboot_is_kept(self):
        times = series("2026-03-22T19:51:41", [60, 13, 60, 60])
        self.assertEqual(find_stale_rows(times), set())

    def test_genuine_reading_before_an_outage_is_kept(self):
        times = series("2026-11-10T08:38:26", [60, 60, 2805574, 60])
        self.assertEqual(find_stale_rows(times), set())

    def test_last_reading_going_back_is_stale(self):
        times = series("2026-11-10T08:40:26", [60, 60, -28])
        self.assertEqual(find_stale_rows(times), {3})


class IsValidTest(unittest.TestCase):
    def reading(self, temperature=20.0, humidity=50.0, pressure=960.0):
        return Reading(1, "", utc("2026-01-01T00:00:00"), temperature, humidity, pressure)

    def test_values_within_sensor_range(self):
        self.assertTrue(is_valid(self.reading()))

    def test_values_outside_or_missing(self):
        self.assertFalse(is_valid(self.reading(temperature=120)))
        self.assertFalse(is_valid(self.reading(humidity=None)))
        self.assertFalse(is_valid(self.reading(pressure=200)))


if __name__ == "__main__":
    unittest.main()
