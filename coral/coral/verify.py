"""Checking the agent's work: the folder's tests or build, run after a turn that changed files.
What fails goes back to the model, which fixes it (at most Settings.verify_rounds times).

The command is the one in the folder's .coral/config.json ({"verify": "npm test"}, once the
folder is trusted), else the first that fits what the folder is.
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
from functools import lru_cache
from pathlib import Path

NO_TEST = re.compile(r"no test specified", re.I)


@lru_cache(maxsize=1)
def _pytest() -> bool:
    try:
        return subprocess.run(["python3", "-c", "import pytest"], capture_output=True, timeout=10).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def _read(p: Path) -> str:
    try:
        return p.read_text(errors="replace")
    except OSError:
        return ""


def detect(cwd: Path) -> str:
    """The command that checks this folder, or ""."""
    if (cwd / "package.json").is_file():
        try:
            scripts = json.loads(_read(cwd / "package.json")).get("scripts") or {}
        except (ValueError, AttributeError):
            scripts = {}
        pm = "pnpm" if (cwd / "pnpm-lock.yaml").exists() else "yarn" if (cwd / "yarn.lock").exists() else "bun" if (cwd / "bun.lock").exists() else "npm"
        if shutil.which(pm):
            for s in ("test", "typecheck", "check", "build", "lint"):
                if isinstance(scripts.get(s), str) and not NO_TEST.search(scripts[s]):
                    return f"{pm} run {s}"
    if (cwd / "Cargo.toml").is_file() and shutil.which("cargo"):
        return "cargo test --quiet --offline"
    if (cwd / "go.mod").is_file() and shutil.which("go"):
        return "go build ./... && go test ./..."
    tests = [p for d in (cwd, cwd / "tests", cwd / "test") if d.is_dir() for p in [*d.glob("test_*.py"), *d.glob("*_test.py")]]
    if tests:
        if _pytest():
            return "python3 -m pytest -q -x"
        where = tests[0].parent.name if tests[0].parent != cwd else "."
        return f"python3 -m unittest discover -q -s {where} -t . -p '*test*.py'" if where == "." or (cwd / where / "__init__.py").exists() \
            else f"PYTHONPATH=. python3 -m unittest discover -q -s {where} -p '*test*.py'"
    for name in ("Makefile", "makefile", "justfile"):
        if m := re.search(r"^(test|check)\s*:", _read(cwd / name), re.M):
            tool = "just" if name == "justfile" else "make"
            if shutil.which(tool):
                return f"{tool} {m[1]}"
    return ""


_CHECKS = re.compile(r"\b(pytest|unittest|tests?|check|build|tsc|vet|clippy|typecheck|ctest|jest|vitest)\b")


def counts(command: str) -> bool:
    """Whether a command the agent ran by itself is a check of its work, so it needn't run again."""
    return bool(_CHECKS.search(command))


def failed(command: str, code: int | None, output: str) -> str:
    """What the model is told."""
    how = "didn't finish in time" if code is None else f"failed (exit {code})"
    return f"[Automatic check] `{command}` {how} after your changes:\n{output}\nFix the cause. If it was already failing before you, say so and stop."
