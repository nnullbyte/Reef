"""Plugins: one folder with skills, commands, agents, rules, hooks and MCP servers, installed at once.

    my-plugin/
      plugin.json          {"name": "my-plugin", "description": "…", "version": "1.0"}
      skills/ commands/ agents/ rules/   hooks.json   mcp.json

`.claude-plugin/plugin.json`, `hooks/hooks.json` and `.mcp.json` are read too. They're installed
to ~/.local/share/coral/plugins from a folder, an archive or a git address (`coral plugin add`,
the Coral app's Plugins page). A plugin's hooks and MCP servers run on this computer as the person,
so what one brings is listed before it's installed (look()).
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import tarfile
import tempfile
import zipfile
from dataclasses import dataclass
from pathlib import Path

from .config import DATA_DIR

DIR = DATA_DIR / "plugins"
OFF = DIR / "off.json"
GIT = re.compile(r"^(https://|git@|ssh://)[\w.@:/~+-]+$")


class PluginError(Exception):
    pass


@dataclass
class Plugin:
    name: str
    path: Path
    description: str = ""
    version: str = ""
    on: bool = True

    def file(self, *names: str) -> Path | None:
        return next((self.path / n for n in names if (self.path / n).is_file()), None)

    def has(self) -> dict:
        """What it brings, by kind."""
        d = self.path
        out = {"skills": [p.parent.name for p in sorted(d.glob("skills/*/SKILL.md"))]}
        for k in ("commands", "agents", "rules"):
            out[k] = [p.stem for p in sorted((d / k).rglob("*.md"))] if (d / k).is_dir() else []
        from . import hooks
        out["hooks"] = [f"{e}: {h.command}" for e, hs in hooks.read(self.file("hooks.json", "hooks/hooks.json"), self.name, d).items() for h in hs]
        out["mcp"] = list(servers(self))
        return {k: v for k, v in out.items() if v}

    def public(self) -> dict:
        return {"name": self.name, "description": self.description, "version": self.version, "on": self.on, "path": str(self.path), "has": self.has()}


def _load(d: Path) -> Plugin | None:
    info: dict = {}
    for n in ("plugin.json", ".claude-plugin/plugin.json"):
        try:
            info = json.loads((d / n).read_text())
            break
        except (OSError, ValueError):
            continue
    if not isinstance(info, dict) or not info:
        return None
    name = re.sub(r"[^\w.-]+", "-", str(info.get("name") or d.name)).strip("-.")[:64]
    return Plugin(name, d, str(info.get("description") or "")[:300], str(info.get("version") or "")) if name else None


def servers(p: Plugin) -> dict:
    f = p.file("mcp.json", ".mcp.json")
    try:
        d = json.loads(f.read_text().replace("${CLAUDE_PLUGIN_ROOT}", str(p.path)).replace("${PLUGIN}", str(p.path))) if f else {}
        s = d.get("mcpServers", d)
        return s if isinstance(s, dict) else {}
    except (OSError, ValueError, AttributeError):
        return {}


def _off() -> list[str]:
    try:
        d = json.loads(OFF.read_text())
        return d if isinstance(d, list) else []
    except (OSError, ValueError):
        return []


def installed() -> list[Plugin]:
    if not DIR.is_dir():
        return []
    off, out = _off(), []
    for d in sorted(DIR.iterdir()):
        if d.is_dir() and not d.name.startswith(".") and (p := _load(d)):
            p.on = p.name not in off
            out.append(p)
    return out


def get(name: str) -> Plugin:
    p = next((p for p in installed() if p.name == name), None)
    if not p:
        raise PluginError(f"there's no plugin called {name}")
    return p


def _fetch(source: str, to: Path) -> Path:
    """The plugin's folder inside `to`."""
    if GIT.match(source):
        r = subprocess.run(["git", "clone", "--depth", "1", "--", source, str(to / "p")], capture_output=True, text=True, timeout=300)
        if r.returncode:
            raise PluginError(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else "git couldn't fetch it")
        shutil.rmtree(to / "p/.git", ignore_errors=True)
    else:
        src = Path(source).expanduser()
        if src.is_dir():
            shutil.copytree(src, to / "p", symlinks=True, ignore=shutil.ignore_patterns(".git", "node_modules", "__pycache__"))
        elif src.is_file():
            (to / "p").mkdir()
            try:
                if zipfile.is_zipfile(src):
                    with zipfile.ZipFile(src) as z:
                        z.extractall(to / "p")               # drops ".." and leading slashes itself
                else:
                    with tarfile.open(src) as t:
                        t.extractall(to / "p", filter="data")
            except (OSError, tarfile.TarError, zipfile.BadZipFile) as e:
                raise PluginError(f"that archive can't be read: {e}")
        else:
            raise PluginError(f"{source} isn't a folder, an archive or a git address")
    d = to / "p"
    if not _load(d):
        d = next((x for x in sorted(d.iterdir()) if x.is_dir() and _load(x)), d)
    p = _load(d)
    if not p:
        raise PluginError("there's no plugin.json in it")
    for x in d.rglob("*"):
        if x.is_symlink() and d.resolve() not in x.resolve().parents:
            raise PluginError(f"{x.relative_to(d)} links outside the plugin")
    return d


def look(source: str) -> dict:
    """What a plugin brings, without installing it."""
    with tempfile.TemporaryDirectory(prefix="coral-plugin-") as t:
        return _load(_fetch(source, Path(t))).public() | {"path": ""}


def add(source: str) -> Plugin:
    """Install (or update) one."""
    DIR.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".new-", dir=DIR) as t:
        d = _fetch(source, Path(t))
        name = _load(d).name
        to = DIR / name
        if to.exists():
            shutil.move(to, Path(t) / "old")
        shutil.move(d, to)
    return get(name)


def remove(name: str) -> None:
    shutil.rmtree(get(name).path)
    turn(name, True)


def turn(name: str, on: bool) -> None:
    off = [n for n in _off() if n != name] + ([] if on else [get(name).name])
    DIR.mkdir(parents=True, exist_ok=True)
    OFF.write_text(json.dumps(off))
