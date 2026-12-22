"""What Coral remembers between conversations: short facts and preferences, one per line, in
~/.local/share/coral/memory: everywhere.md, and one file per folder. The person can read, add
and delete them (the Coral app's Memory page, `coral memory`, or the files themselves).

They're in the prompt from the start of a conversation; what's learned during one is there from
the next."""
from __future__ import annotations

import hashlib
import re
from pathlib import Path

from .config import DATA_DIR

DIR = DATA_DIR / "memory"
MAX_FACT, MAX_FACTS = 300, 60


def _file(cwd: Path | None) -> Path:
    if cwd is None:
        return DIR / "everywhere.md"
    cwd = cwd.resolve()
    return DIR / f"{cwd.name[:32]}-{hashlib.sha256(str(cwd).encode()).hexdigest()[:8]}.md"


def facts(cwd: Path | None = None) -> list[str]:
    """The facts about a folder, or (None) the ones that hold everywhere."""
    try:
        return [line[2:].strip() for line in _file(cwd).read_text(errors="replace").splitlines() if line.startswith("- ") and line[2:].strip()]
    except OSError:
        return []


def _save(cwd: Path | None, have: list[str]) -> None:
    f = _file(cwd)
    if not have:
        f.unlink(missing_ok=True)
        return
    f.parent.mkdir(parents=True, exist_ok=True)
    f.write_text(f"# {'Everywhere' if cwd is None else cwd.resolve()}\n\n" + "".join(f"- {x}\n" for x in have))


def _bare(t: str) -> str:
    return re.sub(r"\W+", " ", t.lower()).strip()


def add(fact: str, cwd: Path | None = None) -> bool:
    """Keep a fact; False when it's already there. The oldest goes past MAX_FACTS."""
    fact = " ".join(fact.split())[:MAX_FACT]
    have = facts(cwd)
    if not fact or _bare(fact) in (_bare(x) for x in have):
        return False
    _save(cwd, (have + [fact])[-MAX_FACTS:])
    return True


def forget(fact: str, cwd: Path | None = None) -> bool:
    have = facts(cwd)
    left = [x for x in have if _bare(x) != _bare(fact)]
    if len(left) == len(have):
        return False
    _save(cwd, left)
    return True
