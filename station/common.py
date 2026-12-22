"""Shared by station.py and import_legacy.py: settings, value checks and the upload.

Uses only the Python standard library (3.9+).
"""
from __future__ import annotations

import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Iterable, Optional

UPLOAD_SETTINGS = (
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


def values_valid(temperature: Optional[float], humidity: Optional[float], pressure: Optional[float]) -> bool:
    for name, value in (("temperature", temperature), ("humidity", humidity), ("pressure", pressure)):
        low, high = VALID_RANGES[name]
        if value is None or not low <= value <= high:
            return False
    return True


def load_settings(env_path: Path, keys: Iterable[str] = UPLOAD_SETTINGS) -> dict:
    """Reads KEY=VALUE lines from env_path; real environment variables take precedence."""
    settings = {}
    if env_path.exists():
        for line in env_path.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            settings[key.strip()] = value.strip().strip('"').strip("'")
    for key in keys:
        if os.environ.get(key):
            settings[key] = os.environ[key]
    return settings


def missing_settings(settings: dict, keys: Iterable[str] = UPLOAD_SETTINGS) -> list:
    return [key for key in keys if not settings.get(key) or settings[key].startswith("<")]


class Uploader:
    """Uploads measurements through the Data API as the station user (CLAUDE.md §7)."""

    def __init__(self, url: str, publishable_key: str, email: str, password: str, timeout: float = 60):
        self.url = url.rstrip("/")
        self.key = publishable_key
        self.email = email
        self.password = password
        self.timeout = timeout
        self.token = None
        self.token_valid_until = 0.0

    @classmethod
    def from_settings(cls, settings: dict, timeout: float = 60) -> "Uploader":
        return cls(
            settings["SUPABASE_URL"],
            settings["SUPABASE_PUBLISHABLE_KEY"],
            settings["STATION_EMAIL"],
            settings["STATION_PASSWORD"],
            timeout,
        )

    def _request(self, method: str, path: str, body, headers: dict):
        data = json.dumps(body).encode("utf-8")
        request = urllib.request.Request(self.url + path, data=data, method=method)
        request.add_header("apikey", self.key)
        request.add_header("Content-Type", "application/json")
        for name, value in headers.items():
            request.add_header(name, value)
        with urllib.request.urlopen(request, timeout=self.timeout) as response:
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
        payload = self._call("insert_measurements", {"station_id": station_id, "readings": readings}, attempts)
        return int(json.loads(payload))

    def report_sensor_error(self, station_id: str, attempts: int = 2) -> None:
        """Tells the app that the station runs but its sensor gives no readings."""
        self._call("report_sensor_error", {"station_id": station_id}, attempts)

    def _call(self, function: str, body: dict, attempts: int) -> bytes:
        """Calls a database function as the station user; logs in when needed."""
        for attempt in range(1, attempts + 1):
            if self.token is None or time.monotonic() > self.token_valid_until:
                self._login()
            try:
                _, payload = self._request(
                    "POST",
                    f"/rest/v1/rpc/{function}",
                    body,
                    {"Authorization": f"Bearer {self.token}"},
                )
                return payload
            except urllib.error.HTTPError as error:
                detail = error.read().decode("utf-8", "replace")
                if error.code == 401:
                    self.token = None
                elif error.code < 500 or attempt == attempts:
                    raise RuntimeError(f"{function} failed ({error.code}): {detail}") from error
            except urllib.error.URLError as error:
                if attempt == attempts:
                    raise RuntimeError(f"{function} failed: {error.reason}") from error
            time.sleep(2 ** attempt)
        raise RuntimeError(f"{function} failed")
