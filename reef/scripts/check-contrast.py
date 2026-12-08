#!/usr/bin/env python3
"""Check text contrast in design/tokens.json (CLAUDE.md: text at least 4.5:1).

Covers the reference schemes (all four themes) and the Island's fixed roles: every
on-* role against the role it sits on, body text on every surface, and the Island's text
on its black and grays. Generated schemes follow M3's tone recipe (contrast by
construction) and classic palettes are corrected at runtime by schemegen's classic(), so
this guards the values Reef shows by default and the fixed ones it never regenerates.

Exit status 1 if any pair is below its minimum.   python3 reef/scripts/check-contrast.py
"""
import json
import sys
from pathlib import Path

TOKENS = Path(__file__).resolve().parents[2] / "design" / "tokens.json"

TEXT = 4.5
SURFACES = ["surface", "surface-container-lowest", "surface-container-low", "surface-container",
            "surface-container-high", "surface-container-highest"]
ISLAND = ["island", "island-container", "island-container-high"]

PAIRS = [(f"on-{r}", r, TEXT) for r in ["primary", "primary-container", "secondary", "secondary-container",
                                         "tertiary", "tertiary-container", "error", "error-container"]]
PAIRS += [(t, s, TEXT) for t in ["on-surface", "on-surface-variant"] for s in SURFACES]
PAIRS += [("inverse-on-surface", "inverse-surface", TEXT)]
# Accent text on cards (Clock's fastest and slowest laps; Notes' links, list marks and matches).
PAIRS += [(t, "surface-container-high", TEXT) for t in ["primary", "error"]]
PAIRS += [("primary", "surface-container", TEXT)]
PAIRS += [(t, s, TEXT) for t in ["on-island", "on-island-variant"] for s in ISLAND]
PAIRS += [("on-island-accent", "island-accent", TEXT), ("island-accent", "island", TEXT)]


def lum(hex_):
    h = hex_.lstrip("#")[:6]
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    c = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def main():
    t = json.loads(TOKENS.read_text())
    roles = {tok["name"]: tok["value"] for tok in t["color"]["tokens"]}
    themes = [th["id"] for th in t["color"]["themes"]]
    failures, worst = [], (99, "")
    for theme in themes:
        for fg, bg, minimum in PAIRS:
            a, b = roles[fg], roles[bg]
            a = a[theme] if isinstance(a, dict) else a
            b = b[theme] if isinstance(b, dict) else b
            r = ratio(a, b)
            if r < worst[0]:
                worst = (r, f"{theme}: {fg} on {bg}")
            if r < minimum:
                failures.append(f"{theme}: {fg} {a} on {bg} {b} = {r:.2f} (needs {minimum})")
    n = len(PAIRS) * len(themes)
    # Island colors with fixed values (Settings → Bar & Island); "@role" tones follow the
    # scheme. The accent is the reference scheme's primary of the tone's mode.
    for tone in t["color"].get("islandTones", []):
        acc = "dark" if tone["accent"] == "dark" else "light"
        vals = dict(tone, islandAccent=roles["primary"][acc], onIslandAccent=roles["on-primary"][acc])
        for fg, bg in [(f, b) for f in ("onIsland", "onIslandVariant") for b in ("island", "islandContainer", "islandContainerHigh")] + [("onIslandAccent", "islandAccent"), ("islandAccent", "island")]:
            if vals[fg].startswith("@") or vals[bg].startswith("@"):
                continue
            n += 1
            r = ratio(vals[fg], vals[bg])
            if r < worst[0]:
                worst = (r, f"island {tone['id']}: {fg} on {bg}")
            if r < TEXT:
                failures.append(f"island {tone['id']}: {fg} {vals[fg]} on {bg} {vals[bg]} = {r:.2f} (needs {TEXT})")
    # Dim lyric lines on the theme-colored widgets: on-surface at widget-lyric-dim over
    # surface-container-high (the art-tinted ones are checked by the tint's own math).
    dim = next(o["value"] for o in t["opacity"]["tokens"] if o["name"] == "widget-lyric-dim")
    for theme in themes:
        fg, bg = roles["on-surface"][theme], roles["surface-container-high"][theme]
        mixed = "#" + "".join(f"{round(dim * int(fg[i:i + 2], 16) + (1 - dim) * int(bg[i:i + 2], 16)):02x}" for i in (1, 3, 5))
        n += 1
        r = ratio(mixed, bg)
        if r < TEXT:
            failures.append(f"{theme}: dim lyric {mixed} on surface-container-high {bg} = {r:.2f} (needs {TEXT})")
    # Weather: text on cards over the sky (SURFACES.md → Weather). A card is its scene's shade
    # at weather-card opacity over the brightest of the sky's three stops (grayed by the
    # condition, a quarter as much at night, as the Sky does); on-weather and
    # on-weather-variant (white at an alpha) must keep 4.5:1 on it, for every keyframe and
    # condition.
    wx = t.get("weather")
    if wx:
        op = next(o["value"] for o in t["opacity"]["tokens"] if o["name"] == "weather-card")
        variant = float(wx["on-weather-variant"].split(",")[-1].rstrip(")"))
        rgb = lambda h: [int(h.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
        hexc = lambda c: "#" + "".join(f"{round(v):02x}" for v in c)
        over = lambda a, b, t: hexc([x * t + y * (1 - t) for x, y in zip(rgb(a), rgb(b))])
        night = lambda el: 1 - max(0.0, min(1.0, (el + 12) / 14))
        for key in wx["sky"]:
            for cond in wx["conditions"]:
                g = cond["gray"] * (1 - 0.75 * night(key["elevation"]))
                sky = [over(wx["gray"], c, g) for c in key["colors"]]
                brightest = max(sky, key=lum)
                card = over(cond.get("shade", key["shade"]), brightest, op)
                for name, fg in (("on-weather", wx["on-weather"]), ("on-weather-variant", over(wx["on-weather"], card, variant))):
                    n += 1
                    r = ratio(fg, card)
                    if r < worst[0]:
                        worst = (r, f"weather {key['name']} {cond['name']}: {name}")
                    if r < TEXT:
                        failures.append(f"weather {key['name']} {cond['name']}: {name} {fg} on card {card} = {r:.2f} (needs {TEXT})")
    print(f"{n} pairs, lowest {worst[0]:.2f} ({worst[1]})")
    for f in failures:
        print("FAIL", f)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
