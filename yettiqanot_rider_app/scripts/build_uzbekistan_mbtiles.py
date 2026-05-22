#!/usr/bin/env python3
"""Build assets/maps/uzbekistan.mbtiles — full Uzbekistan, zoom 6-12 (Tashkent-level detail).

Coverage: entire Uzbekistan at the same zoom range previously used for Tashkent
(street-level z10-12) plus country overview z6-9.

Run before release:
  python scripts/build_uzbekistan_mbtiles.py

Expect ~33k tiles, ~60-90 MB MBTiles, ~30-90 min download time.
"""

from __future__ import annotations

import io
import math
import sqlite3
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "maps" / "uzbekistan.mbtiles"

# south, west, north, east — all of Uzbekistan
UZBEKISTAN = (37.2, 56.0, 45.6, 73.1)

USER_AGENT = "YettiQanotRider/1.0 (offline-map-build; uz.yettiqanot.rider)"
TILE_URL = "https://tile.openstreetmap.org/{z}/{x}/{y}.png"
MIN_ZOOM = 6
MAX_ZOOM = 12
WORKERS = 2
COMMIT_EVERY = 200


def deg2num(lat: float, lon: float, zoom: int) -> tuple[int, int]:
    lat_rad = math.radians(lat)
    n = 2**zoom
    x = int((lon + 180.0) / 360.0 * n)
    y = int((1.0 - math.asinh(math.tan(lat_rad)) / math.pi) / 2.0 * n)
    return x, y


def tile_bounds(south: float, west: float, north: float, east: float, z: int):
    x_min, y_max = deg2num(south, west, z)
    x_max, y_min = deg2num(north, east, z)
    return x_min, x_max, y_min, y_max


def tms_row(z: int, y_xyz: int) -> int:
    return (2**z - 1) - y_xyz


def iter_tiles():
    south, west, north, east = UZBEKISTAN
    for z in range(MIN_ZOOM, MAX_ZOOM + 1):
        x_min, x_max, y_min, y_max = tile_bounds(south, west, north, east, z)
        for x in range(x_min, x_max + 1):
            for y in range(y_min, y_max + 1):
                yield z, x, y


def fetch_tile(z: int, x: int, y: int) -> tuple[int, int, int, bytes] | None:
    url = TILE_URL.format(z=z, x=x, y=y)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=45) as resp:
            if resp.status != 200:
                return None
            data = resp.read()
            if len(data) < 100:
                return None
            try:
                from PIL import Image

                im = Image.open(io.BytesIO(data))
                buf = io.BytesIO()
                im.save(buf, format="PNG", optimize=True)
                data = buf.getvalue()
            except ImportError:
                pass
            return z, x, tms_row(z, y), data
    except (urllib.error.URLError, TimeoutError, OSError):
        return None


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    if OUT.exists():
        OUT.unlink()

    conn = sqlite3.connect(OUT)
    conn.execute(
        "CREATE TABLE tiles (zoom_level INTEGER, tile_column INTEGER, "
        "tile_row INTEGER, tile_data BLOB)"
    )
    conn.execute("CREATE TABLE metadata (name TEXT, value TEXT)")
    conn.execute(
        "CREATE UNIQUE INDEX tile_index ON tiles "
        "(zoom_level, tile_column, tile_row)"
    )

    metadata = {
        "name": "Uzbekistan",
        "description": "YettiQanot Rider offline basemap — full UZ, zoom 6-12",
        "format": "png",
        "type": "baselayer",
        "minzoom": str(MIN_ZOOM),
        "maxzoom": str(MAX_ZOOM),
        "bounds": "56.0,37.2,73.1,45.6",
    }
    for k, v in metadata.items():
        conn.execute("INSERT INTO metadata VALUES (?, ?)", (k, v))

    tiles = list(iter_tiles())
    total = len(tiles)
    print(f"Downloading {total} tiles (zoom {MIN_ZOOM}-{MAX_ZOOM}, all Uzbekistan)")
    print(f"Output: {OUT}")

    ok = 0
    done = 0
    t0 = time.time()

    with ThreadPoolExecutor(max_workers=WORKERS) as pool:
        futures = {pool.submit(fetch_tile, z, x, y): (z, x, y) for z, x, y in tiles}
        for fut in as_completed(futures):
            done += 1
            row = fut.result()
            if row:
                z, x, tms_y, data = row
                conn.execute(
                    "INSERT OR REPLACE INTO tiles VALUES (?, ?, ?, ?)",
                    (z, x, tms_y, sqlite3.Binary(data)),
                )
                ok += 1
            if done % COMMIT_EVERY == 0:
                conn.commit()
                elapsed = time.time() - t0
                rate = done / elapsed if elapsed > 0 else 0
                eta = (total - done) / rate if rate > 0 else 0
                print(
                    f"  {done}/{total} ({ok} saved) "
                    f"{elapsed/60:.1f}m elapsed, ETA {eta/60:.1f}m"
                )
            time.sleep(0.05)

    conn.commit()
    conn.close()
    size_mb = OUT.stat().st_size / (1024 * 1024)
    print(f"Done: {ok}/{total} tiles, {size_mb:.1f} MB, {(time.time()-t0)/60:.1f} min")


if __name__ == "__main__":
    main()
