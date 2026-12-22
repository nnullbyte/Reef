"""Undo for what the agent does to a folder: git checkpoints, kept apart from the folder's own git.

Each folder has a repository of Coral's in ~/.local/share/coral/checkpoints, with the folder as
its work tree: the person's own repository, index and history are never touched, and folders
that aren't repositories have undo too. Before the first change of a turn the folder is
recorded; undo puts back what differs, and what was there just before is recorded first, so
undo can be undone.

What .gitignore leaves out isn't recorded, except files the agent edits. The home folder and
very large ones (MAX_FILES, MAX_BYTES) aren't recorded whole: only the files edited are
(`partial`), so what a command did there can't be undone.

    c = Checkpoints(folder, "conversation-id")
    n = c.take("Fix the icon")          # its number, or None
    c.changes()                          # [{path, status, added, removed}] since the first one
    c.diff("src/a.py"); c.revert("src/a.py"); c.undo(); c.redo()
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
import subprocess
import threading
import time
from pathlib import Path

from .config import DATA_DIR, HOME
from .tools import SKIP_DIRS

ROOT = DATA_DIR / "checkpoints"
MAX_FILES, MAX_BYTES = 20_000, 2 * 2**30
MAX_FILE = 20 * 2**20                 # bigger files aren't recorded
KEEP_DAYS = 14
_locks: dict[Path, threading.Lock] = {}


class Checkpoints:
    def __init__(self, cwd: Path, key: str):
        self.cwd = cwd.resolve()
        self.key = re.sub(r"[^\w.-]", "_", key)[:64] or "session"
        self.dir = ROOT / (self.cwd.name[:32] + "-" + hashlib.sha256(str(self.cwd).encode()).hexdigest()[:12])
        self.available = shutil.which("git") is not None
        self.partial = False
        self.touched: set[str] = set()        # files recorded though the folder isn't, or ignored
        self._sized = False
        self._redo: str | None = None
        self._lock = _locks.setdefault(self.dir, threading.Lock())

    # ── git ───────────────────────────────────────────────────────────
    def _git(self, *args: str, ok: bool = True, data: bytes | None = None, tree: bool = True) -> str:
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        env |= {"GIT_DIR": str(self.dir), "GIT_WORK_TREE": str(self.cwd), "GIT_INDEX_FILE": str(self.dir / f"index-{self.key}"),
                "GIT_AUTHOR_NAME": "Coral", "GIT_AUTHOR_EMAIL": "coral@localhost", "GIT_COMMITTER_NAME": "Coral",
                "GIT_COMMITTER_EMAIL": "coral@localhost", "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1", "LC_ALL": "C"}
        if not tree:
            del env["GIT_WORK_TREE"], env["GIT_DIR"]
        r = subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-c", "core.autocrlf=false", "-c", "core.quotePath=false",
                            "-c", "advice.addEmbeddedRepo=false", *args], cwd=self.cwd, env=env, input=data, capture_output=True, timeout=120)
        if ok and r.returncode:
            raise OSError(r.stderr.decode(errors="replace").strip()[:300] or f"git {args[0]} failed")
        return r.stdout.decode(errors="surrogateescape")

    def _init(self) -> None:
        if not (self.dir / "HEAD").exists():
            self.dir.mkdir(parents=True, exist_ok=True)
            self._git("init", "-q", "--bare", str(self.dir), tree=False)
            (self.dir / "info").mkdir(exist_ok=True)
            (self.dir / "folder").write_text(str(self.cwd))
        if not self._sized:
            self._sized = True
            self.partial = self._too_big()
            self._prune()

    def _too_big(self) -> bool:
        if self.cwd == HOME or self.cwd in HOME.parents:
            return True
        n = size = 0
        skip = [f"{d}/" for d in sorted(SKIP_DIRS - {"build", "dist"})]
        for dp, dns, fns in os.walk(self.cwd):
            dns[:] = [d for d in dns if d not in SKIP_DIRS]
            for f in fns:
                n += 1
                try:
                    one = os.lstat(os.path.join(dp, f)).st_size
                except OSError:
                    continue
                if one > MAX_FILE:
                    skip.append("/" + re.sub(r"([\\*?\[ ])", r"\\\1", os.path.relpath(os.path.join(dp, f), self.cwd)))
                else:
                    size += one
            if n > MAX_FILES or size > MAX_BYTES:
                return True
        (self.dir / "info/exclude").write_text("\n".join(skip) + "\n")
        return False

    def _prune(self) -> None:
        old = time.time() - KEEP_DAYS * 86400
        drop = [ref for ref, t in (row.split(" ") for row in self._git("for-each-ref", "--format=%(refname) %(creatordate:unix)", "refs/coral", "refs/coral-redo").splitlines())
                if int(t) < old]
        for ref in drop:
            self._git("update-ref", "-d", ref)
        if drop:
            self._git("gc", "--auto", "--quiet", ok=False)

    def _tree(self) -> str:
        """The folder as it is now, as a git tree."""
        if self.partial:
            self._git("read-tree", "--empty")
        else:
            self._git("add", "-A", "--ignore-errors", ".", ok=False)
        here = [p for p in sorted(self.touched) if (self.cwd / p).is_file()]
        if here:
            self._git("add", "-f", "--", *here, ok=False)
        return self._git("write-tree").strip()

    # ── recording ─────────────────────────────────────────────────────
    def list(self) -> list[dict]:
        """[{n, label, time, id}], the first one first."""
        if not self.available or not (self.dir / "HEAD").exists():
            return []
        out = []
        for row in self._git("for-each-ref", "--format=%(refname:lstrip=3)%09%(objectname)%09%(creatordate:unix)%09%(contents:subject)",
                             f"refs/coral/{self.key}").splitlines():
            n, oid, t, label = row.split("\t", 3)
            if n.isdigit():
                out.append({"n": int(n), "id": oid, "time": int(t), "label": label})
        return sorted(out, key=lambda c: c["n"])

    def _commit(self, tree: str, label: str) -> str:
        return self._git("commit-tree", tree, "-F", "-", data=(" ".join(label.split())[:200] or "Checkpoint").encode()).strip()

    def take(self, label: str) -> int | None:
        """Record the folder; the checkpoint's number (the last one's when nothing changed)."""
        if not self.available:
            return None
        with self._lock:
            self._init()
            tree, have = self._tree(), self.list()
            if have and self._git("rev-parse", f"{have[-1]['id']}^{{tree}}").strip() == tree:
                return have[-1]["n"]
            n = have[-1]["n"] + 1 if have else 1
            self._git("update-ref", f"refs/coral/{self.key}/{n}", self._commit(tree, label))
            self._redo = None
            return n

    def touch(self, p: Path) -> None:
        """A file about to be edited: recorded as it is now, even when the folder isn't or it's ignored."""
        if not self.available:
            return
        try:
            rel = str(p.resolve().relative_to(self.cwd))
        except ValueError:
            return
        if rel in self.touched or rel.startswith(".git/"):
            return
        with self._lock:
            self._init()
            have = self.list()
            known = have and self._git("ls-tree", "--name-only", have[-1]["id"], "--", rel).strip()
            if known or not p.is_file():
                self.touched.add(rel)
                return
            if not self.partial and subprocess.run(["git", "check-ignore", "-q", "--no-index", rel], cwd=self.cwd, capture_output=True,
                                                   env=os.environ | {"GIT_DIR": str(self.dir), "GIT_WORK_TREE": str(self.cwd)}).returncode:
                return                                        # not ignored: it's recorded with the rest
            self.touched.add(rel)
            if not have:
                return
            # Into every checkpoint there is: this is how it was at all of them.
            blob = self._git("hash-object", "-w", "--", rel).strip()
            mode = "100755" if os.access(p, os.X_OK) else "100644"
            for c in have:
                self._git("read-tree", c["id"])
                self._git("update-index", "--add", "--cacheinfo", f"{mode},{blob},{rel}")
                self._git("update-ref", f"refs/coral/{self.key}/{c['n']}", self._commit(self._git("write-tree").strip(), c["label"]))

    # ── looking ───────────────────────────────────────────────────────
    def _base(self, n: int | None = None) -> str | None:
        have = self.list()
        if not have:
            return None
        return have[0]["id"] if n is None else next((c["id"] for c in have if c["n"] == n), None)

    def changes(self, n: int | None = None) -> list[dict]:
        """What's different now from a checkpoint (the first one): [{path, status, added, removed}]."""
        with self._lock:
            base = self._base(n)
            return self._changes(base, self._now()) if base else []

    def _now(self) -> str:
        self._init()
        return self._tree()

    def _changes(self, a: str, b: str) -> list[dict]:
        out: dict[str, dict] = {}
        rows = self._git("diff-tree", "-r", "-z", "--no-renames", "--name-status", a, b).split("\0")
        for st, path in zip(rows[::2], rows[1::2]):
            out[path] = {"path": path, "status": {"A": "added", "D": "deleted"}.get(st[:1], "changed"), "added": 0, "removed": 0}
        for row in self._git("diff-tree", "-r", "-z", "--no-renames", "--numstat", a, b).split("\0"):
            f = row.split("\t", 2)
            if len(f) == 3 and f[2] in out and f[0] != "-":
                out[f[2]] |= {"added": int(f[0]), "removed": int(f[1])}
        return sorted(out.values(), key=lambda c: c["path"])

    def diff(self, path: str = "", n: int | None = None, limit: int = 200_000) -> str:
        with self._lock:
            base = self._base(n)
            if not base:
                return ""
            return self._git("diff-tree", "-r", "-p", "--no-renames", "--no-ext-diff", "--no-textconv", base, self._now(), *(["--", path] if path else []))[:limit]

    # ── going back ────────────────────────────────────────────────────
    def _restore(self, to: str, only: str | None = None) -> list[str]:
        now = self._now()
        rows = [c for c in self._changes(to, now) if only is None or c["path"] == only]
        back = [c["path"] for c in rows if c["status"] != "added"]
        for c in rows:
            if c["status"] == "added":
                p = self.cwd / c["path"]
                p.unlink(missing_ok=True)
                for d in p.parents:                      # folders it leaves empty
                    if d == self.cwd or self.cwd not in d.parents:
                        break
                    try:
                        d.rmdir()
                    except OSError:
                        break
        if back:
            self._git("checkout", to, "--pathspec-from-file=-", "--pathspec-file-nul", data="\0".join(":(literal)" + p for p in back).encode(errors="surrogateescape"))
        return [c["path"] for c in rows]

    def undo(self, n: int | None = None) -> dict:
        """Back to before the last turn that changed something, or to checkpoint `n`: {files, label}."""
        with self._lock:
            have = self.list()
            if not have:
                return {"files": [], "label": ""}
            now = self._now()
            to = next((c for c in reversed(have) if (c["n"] == n if n is not None else self._git("rev-parse", f"{c['id']}^{{tree}}").strip() != now)), None)
            if not to:
                return {"files": [], "label": ""}
            keep = self._commit(now, "Before undoing: " + to["label"])
            files = self._restore(to["id"])
            # Checkpoints after it are no longer ahead of the folder; the first stays, as what
            # changes are measured from.
            for c in have:
                if c["n"] > to["n"]:
                    self._git("update-ref", "-d", f"refs/coral/{self.key}/{c['n']}")
            self._git("update-ref", f"refs/coral-redo/{self.key}", keep)
            self._redo = keep
            return {"files": files, "label": to["label"]}

    @property
    def can_redo(self) -> bool:
        return self._redo is not None

    def redo(self) -> dict:
        with self._lock:
            if not self._redo:
                return {"files": [], "label": ""}
            files, self._redo = self._restore(self._redo), None
            return {"files": files, "label": ""}

    def revert(self, path: str) -> list[str]:
        """One file as it was at the first checkpoint."""
        with self._lock:
            base = self._base()
            return self._restore(base, path) if base else []
