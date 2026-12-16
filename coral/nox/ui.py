"""Visual language: monochrome ink greys, one pale-lavender accent, hairline bars."""
from __future__ import annotations

from rich.text import Text
from textual.theme import Theme

# ── nox palette ────────────────────────────────────────────────────────────
BG = "#09090b"        # night ink
SURFACE = "#0d0d10"
PANEL = "#121216"
LINE = "#1d1d23"      # hairlines
TRACK = "#1f1e26"     # empty bar track
DIM = "#43424e"
MUTED = "#75748a"
TEXT = "#d4d3dd"
BRIGHT = "#f3f1fb"
ACCENT = "#b9abf7"    # the only colour: wisteria mist
SOFT = "#9a90cc"      # accent, quieter
FAINT = "#5a5480"     # accent, distant
HAZE = "#1b1926"      # accent wash for selections

THEME = Theme(
    name="nox", primary=ACCENT, secondary=SOFT, accent=ACCENT, warning=SOFT, error=BRIGHT,
    success=ACCENT, foreground=TEXT, background=BG, surface=SURFACE, panel=PANEL, dark=True,
    luminosity_spread=0.08,
    variables={
        "border": LINE, "border-blurred": LINE, "footer-key-foreground": ACCENT,
        "footer-description-foreground": MUTED, "footer-background": BG,
        "block-cursor-background": HAZE, "block-cursor-foreground": BRIGHT, "block-cursor-text-style": "none",
        "input-selection-background": "#b9abf730", "input-cursor-background": ACCENT,
        "scrollbar": "#141418", "scrollbar-hover": "#26252e", "scrollbar-active": FAINT,
        "scrollbar-background": BG, "scrollbar-corner-color": BG,
    },
)

FIT_STYLE = {"GPU": (ACCENT, "● gpu"), "Hybrid": (SOFT, "◐ hybrid"), "Tight": (MUTED, "◔ tight"), "Disk": (DIM, "○ disk")}

LOGO = """
   ·            ˚                  ✧
   ╭─╮   ╭─╮   ╲ ╱        ·
   │ │   │ │    ╳
   ╵ ╵   ╰─╯   ╱ ╲    ˚          ·
"""


def _lerp(c1: str, c2: str, t: float) -> str:
    t = max(0.0, min(1.0, t))
    a = [int(c1[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(c2[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(a, b))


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
