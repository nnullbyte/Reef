#!/usr/bin/env python3
"""Draw the Weather sky's particle sprites → reef/assets/weather/*.png.

White with alpha only: the Sky tints them with tokens.json → weather colors (ImageParticle's
color), so they hold no design values. Standard library only (zlib PNG writer).

    drop.png    a rain streak, fading in from the top (ImageParticle turns it along its fall)
    flake.png   a soft round snowflake
    dot.png     a small firm droplet (splashes, drips, hail)

Run after changing them:   python3 reef/scripts/gen-weather-sprites.py
"""
import math
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "assets" / "weather"


def png(path, w, h, alpha):
    raw = b"".join(b"\x00" + b"".join(struct.pack("BBBB", 255, 255, 255, max(0, min(255, round(alpha(x, y) * 255))))
                                      for x in range(w)) for y in range(h))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)

    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    path.write_bytes(data)
    print(f"wrote {path.relative_to(OUT.parents[2])}")


def soft(r, edge):
    """1 inside r - edge, easing to 0 at r."""
    def f(d):
        return 1.0 if d <= r - edge else max(0.0, (r - d) / edge) ** 1.5
    return f


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # Streak: a thin line down the middle of a square (ImageParticle draws every sprite
    # square), brightest at the bottom (the leading end), soft sides.
    png(OUT / "drop.png", 64, 64, lambda x, y: (y / 63) ** 1.6 * max(0.0, 1 - abs(x - 31.5) / 2.2))
    f = soft(15.5, 12)
    png(OUT / "flake.png", 32, 32, lambda x, y: f(math.hypot(x - 15.5, y - 15.5)))
    g = soft(7.5, 3)
    png(OUT / "dot.png", 16, 16, lambda x, y: g(math.hypot(x - 7.5, y - 7.5)))


if __name__ == "__main__":
    main()
