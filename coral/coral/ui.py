"""Visual language: ink greys, one accent (Reef's primary when Reef is there), hairline bars."""
from __future__ import annotations

import json
import os
from pathlib import Path

from rich.text import Text
from textual.theme import Theme

# ── coral palette ──────────────────────────────────────────────────────────
# Reef's live color scheme when Reef is installed (~/.cache/reef/scheme.json, light or dark as
# Reef's Look is set), else Coral's own ink and wisteria.
DEFAULT = {
    "bg": "#09090b", "surface": "#0d0d10", "panel": "#121216", "line": "#1d1d23", "track": "#1f1e26",
    "dim": "#43424e", "muted": "#75748a", "text": "#d4d3dd", "bright": "#f3f1fb",
    "accent": "#b9abf7", "soft": "#9a90cc", "faint": "#5a5480", "haze": "#1b1926",
    "line_strong": "#26252e", "line_faint": "#2a2838", "fence": "#0f0f13", "track_dim": "#15151a",
}


def _mix(c1: str, c2: str, t: float) -> str:
    a = [int(c1[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(c2[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(a, b))


def reef_palette() -> tuple[dict, bool] | None:
    """Coral's colors from Reef's scheme, and whether it's dark; None without Reef."""
    home = Path.home()
    cache = Path(os.environ.get("XDG_CACHE_HOME", home / ".cache")) / "reef" / "scheme.json"
    conf = Path(os.environ.get("XDG_CONFIG_HOME", home / ".config")) / "reef" / "config.json"
    try:
        schemes = json.loads(cache.read_text())
    except (OSError, ValueError):
        return None
    try:
        dark = json.loads(conf.read_text()).get("look", {}).get("theme", "dark") != "light"
    except (OSError, ValueError):
        dark = True
    r = schemes.get("dark" if dark else "light") or {}
    try:
        bg, fg, primary = r["surface"], r["onSurface"], r["primary"]
        return {
            "bg": bg, "surface": r["surfaceContainerLowest"], "panel": r["surfaceContainerLow"],
            "line": r["outlineVariant"], "track": r["surfaceContainerHigh"], "dim": r["outline"],
            "muted": r["onSurfaceVariant"], "text": fg, "bright": _mix(fg, "#ffffff" if dark else "#000000", 0.5),
            "accent": primary, "soft": _mix(primary, bg, 0.25), "faint": _mix(primary, bg, 0.55),
            "haze": _mix(primary, bg, 0.85), "line_strong": _mix(r["outlineVariant"], fg, 0.15),
            "line_faint": _mix(r["outlineVariant"], bg, 0.4), "fence": r["surfaceContainerLow"],
            "track_dim": r["surfaceContainer"],
        }, dark
    except (KeyError, TypeError, ValueError):
        return None


_reef = None if os.environ.get("CORAL_THEME") == "coral" else reef_palette()
P, DARK = _reef if _reef else (DEFAULT, True)
BG, SURFACE, PANEL, LINE, TRACK = P["bg"], P["surface"], P["panel"], P["line"], P["track"]
DIM, MUTED, TEXT, BRIGHT = P["dim"], P["muted"], P["text"], P["bright"]
ACCENT, SOFT, FAINT, HAZE = P["accent"], P["soft"], P["faint"], P["haze"]

THEME = Theme(
    name="coral", primary=ACCENT, secondary=SOFT, accent=ACCENT, warning=SOFT, error=BRIGHT,
    success=ACCENT, foreground=TEXT, background=BG, surface=SURFACE, panel=PANEL, dark=DARK,
    luminosity_spread=0.08,
    variables={
        "border": LINE, "border-blurred": LINE, "footer-key-foreground": ACCENT,
        "footer-description-foreground": MUTED, "footer-background": BG,
        "block-cursor-background": HAZE, "block-cursor-foreground": BRIGHT, "block-cursor-text-style": "none",
        "input-selection-background": ACCENT + "30", "input-cursor-background": ACCENT,
        "scrollbar": SURFACE, "scrollbar-hover": P["line_strong"], "scrollbar-active": FAINT,
        "scrollbar-background": BG, "scrollbar-corner-color": BG,
        # app.tcss's own colors
        "ink-dim": DIM, "ink-muted": MUTED, "ink-bright": BRIGHT, "soft": SOFT, "haze": HAZE,
        "line": LINE, "line-strong": P["line_strong"], "line-faint": P["line_faint"],
        "fence": P["fence"], "track-dim": P["track_dim"],
    },
)

FIT_STYLE = {"GPU": (ACCENT, "● gpu"), "Hybrid": (SOFT, "◐ hybrid"), "Tight": (MUTED, "◔ tight"), "Disk": (DIM, "○ disk")}

LOGO = """
   ·              ˚                ✧
   ╭─╴ ╭─╮ ┬─╮ ╭─╮ ┬
   │   │ │ ├┬╯ ├─┤ │      ·
   ╰─╴ ╰─╯ ┴╰─ ┴ ┴ ┴─╴         ˚
"""


def _lerp(c1: str, c2: str, t: float) -> str:
    return _mix(c1, c2, max(0.0, min(1.0, t)))


def heat(frac: float) -> str:
    """Load intensity in a single hue: distant → accent → near-white."""
    return _lerp(FAINT, ACCENT, frac / 0.8) if frac < 0.8 else _lerp(ACCENT, BRIGHT, (frac - 0.8) / 0.2)


def bar(frac: float, width: int = 20, color: str | None = None, gradient: tuple[str, str] | None = None,
        empty: str = TRACK) -> Text:
    """Hairline bar ━━━━╸────  with a soft fade along its length."""
    frac = max(0.0, min(1.0, frac))
    halves = round(frac * width * 2)
    full, half = divmod(halves, 2)
    lo, hi = gradient or (FAINT, color or heat(frac))
    t = Text()
    for i in range(full):
        t.append("━", style=_lerp(lo, hi, (i + 1) / max(full, 1)))
    if half and full < width:
        t.append("╸", style=hi)
        full += 1
    t.append("─" * (width - full), style=empty)
    return t


def score_bar(v: int, width: int = 10, **_) -> Text:
    t = bar(v / 100, width, gradient=(FAINT, ACCENT))
    t.append(f" {v:>3}", style=TEXT)
    return t


def kv(label: str, value, style: str = TEXT, lw: int = 10) -> Text:
    t = Text(f"{label.lower():<{lw}}", style=MUTED)
    t.append_text(value if isinstance(value, Text) else Text(str(value), style=style))
    return t


def chip(tag: str) -> Text:
    return Text(f"{tag}", style=ACCENT if tag == "new" else MUTED)


def spaced(s: str) -> str:
    """'gpu' → 'g p u' for airy section titles."""
    return " ".join(s)


def fmt_ctx(n: int) -> str:
    return f"{n // 1048576}M" if n >= 1048576 else f"{n // 1024}K"


def fmt_gb(x: float) -> str:
    return f"{x:.1f} GB" if x < 100 else f"{x:.0f} GB"
