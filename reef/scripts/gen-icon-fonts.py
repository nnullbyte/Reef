#!/usr/bin/env python3
"""Cut static instances of Material Symbols Rounded → design/fonts/symbols/*.ttf.

Qt builds a separate font instance for every set of variable axes a text asks for, and for
Material Symbols each one costs about 30 MB (its variation data is copied per instance).
Reef's icons only ever use the defaults (wght 400, GRAD 0), outlined or filled, at
Material's four optical sizes, so the shell loads these eight static fonts instead; a
static face costs about 2 MB. They draw exactly what the variable font draws at those axes.
Icon (reef/components/Icon.qml) falls back to the variable font for any other weight or
grade. The optical sizes here must match Type.iconOpticalSizes.

TTF, not WOFF2: Qt keeps a decompressed copy of every WOFF2 face it opens.
Each font gets its own family name ("Reef Symbols Filled 24"), so they don't collide with
the variable font or with each other in Qt's font database.

Needs fontTools and brotli (to read the .woff2):  pip install fonttools brotli
Run after updating design/fonts/material-symbols-rounded.woff2:
    python3 reef/scripts/gen-icon-fonts.py
"""
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "design" / "fonts" / "material-symbols-rounded.woff2"
OUT = ROOT / "design" / "fonts" / "symbols"

OPTICAL_SIZES = [20, 24, 40, 48]   # Material's optical sizes (Type.iconOpticalSizes)
FILLS = {0: "Outlined", 1: "Filled"}
# Name records that carry the family or the full name; they're all replaced.
NAME_IDS = (1, 2, 3, 4, 6, 16, 17, 21, 22, 25)


def family(fill: int, opsz: int) -> str:
    return f"Reef Symbols {FILLS[fill]} {opsz}"


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for fill in FILLS:
        for opsz in OPTICAL_SIZES:
            font = TTFont(SOURCE)
            static = instancer.instantiateVariableFont(font, {"FILL": fill, "GRAD": 0, "opsz": opsz, "wght": 400})
            name = static["name"]
            for rec in list(name.names):
                if rec.nameID in NAME_IDS:
                    name.removeNames(nameID=rec.nameID)
            fam = family(fill, opsz)
            for name_id, value in ((1, fam), (2, "Regular"), (3, fam), (4, fam), (6, fam.replace(" ", "") + "-Regular")):
                name.setName(value, name_id, 3, 1, 0x409)
            static.flavor = None
            path = OUT / f"reef-symbols-{FILLS[fill].lower()}-{opsz}.ttf"
            static.save(path)
            print(f"{path.relative_to(ROOT)}  {fam}")


if __name__ == "__main__":
    main()
