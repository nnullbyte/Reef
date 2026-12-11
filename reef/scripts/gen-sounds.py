#!/usr/bin/env python3
"""Synthesize Reef's UI sounds from design/tokens.json → reef/assets/sounds/<name>.wav.

DESIGN.md § 8: very subtle, short (under 150 ms), soft. Alarm sounds (Clock) are the
exception: up to 1.6 s, played once per alarm-beat while one rings. Each note is a sine with a few
soft overtones, a short linear attack and an exponential decay that reaches silence at
the note's end; `to` glides the pitch. Standard library only.

Mechanical sounds (the clicks and the keystrokes) add two kinds of note:
  { "noise": [lo, hi], "at", "dur", "gain" }   white noise band-passed to lo…hi Hz with a
      near-instant attack and a fast decay: a switch's click, a bottom-out's clack
  { "hz", "body": true, … }                     a pure sine (no overtones) that dies away
      faster (`decay`, default 9): a housing's thock
`gain` scales any note (default 1). The noise is seeded by the sound's name, so the files
come out the same every run.

Run after changing the `sound` group in tokens.json:  python3 reef/scripts/gen-sounds.py
"""
import json
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOKENS = ROOT / "design" / "tokens.json"
OUT = ROOT / "reef" / "assets" / "sounds"


def bandpass(samples: list[float], lo: float, hi: float, rate: int) -> list[float]:
    """Two RBJ band-pass biquads in series (constant 0 dB peak) centred between lo and hi."""
    f0 = math.sqrt(lo * hi)
    q = f0 / max(1.0, hi - lo)
    w = 2 * math.pi * f0 / rate
    alpha = math.sin(w) / (2 * q)
    b0, b2 = alpha, -alpha
    a0, a1, a2 = 1 + alpha, -2 * math.cos(w), 1 - alpha
    out = samples
    for _ in range(2):
        x1 = x2 = y1 = y2 = 0.0
        res = []
        for x in out:
            y = (b0 * x + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2, x1, y2, y1 = x1, x, y1, y
            res.append(y)
        out = res
    return out


def render(sound: dict, cfg: dict) -> list[float]:
    rate = cfg["rate"]
    attack = cfg["attack"] / 1000
    overtones = cfg["overtones"]
    end = max(n["at"] + n["dur"] for n in sound["notes"]) / 1000
    # Alarm sounds (category "alarm") ring in a loop and may be longer.
    limit = 1.6 if sound.get("category") == "alarm" else 0.15
    if end > limit:
        raise SystemExit(f"{sound['name']}: {end * 1000:.0f} ms is longer than {limit * 1000:.0f} ms")
    out = [0.0] * (int(end * rate) + 1)
    rng = random.Random(sound["name"])
    for n in sound["notes"]:
        start, dur = n["at"] / 1000, n["dur"] / 1000
        gain = n.get("gain", 1.0)
        count = int(dur * rate)
        if "noise" in n:
            lo, hi = n["noise"]
            # A little silence before and after, so the filter rings in and out cleanly.
            raw = [rng.uniform(-1, 1) for _ in range(count)]
            band = bandpass(raw, lo, hi, rate)
            for i, v in enumerate(band):
                t = i / rate
                env = min(1.0, t / 0.0004) * math.exp(-n.get("decay", 7.0) * t / dur) * (1 - t / dur)
                out[int(start * rate) + i] += v * env * gain * 3
            continue
        f0, f1 = n["hz"], n.get("to", n["hz"])
        tones = [1.0] if n.get("body") else overtones
        decay = n.get("decay", 9.0 if n.get("body") else 6.9)
        a = 0.0008 if n.get("body") else attack
        phase = 0.0
        for i in range(count):
            t = i / rate
            # Exponential pitch glide, so a glide sounds even across octaves.
            f = f0 * (f1 / f0) ** (t / dur)
            phase += 2 * math.pi * f / rate
            # Decay to about -60 dB at the end, then a tiny linear tail to exact zero.
            env = min(1.0, t / a) * math.exp(-decay * t / dur) * (1 - t / dur)
            s = sum(amp * math.sin(phase * (k + 1)) for k, amp in enumerate(tones))
            out[int(start * rate) + i] += s * env * gain
    return out


def main():
    tokens = json.loads(TOKENS.read_text())
    cfg = tokens["sound"]
    OUT.mkdir(parents=True, exist_ok=True)
    for sound in cfg["sounds"]:
        samples = render(sound, cfg)
        peak = max(abs(s) for s in samples) or 1
        scale = sound.get("peak", cfg["peak"]) / peak
        path = OUT / f"{sound['name']}.wav"
        with wave.open(str(path), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(cfg["rate"])
            w.writeframes(b"".join(struct.pack("<h", round(s * scale * 32767)) for s in samples))
        print(f"{path.relative_to(ROOT)}  {len(samples) / cfg['rate'] * 1000:.0f} ms")


if __name__ == "__main__":
    main()
