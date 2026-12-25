"""The sandbox commands run in: bubblewrap (bwrap).

Inside it the disk can be read but only the working folder (and /tmp, which is private and
thrown away) can be written; there's no network unless Settings.sandbox_network says so; keys,
browsers' profiles and the desktop's sockets (D-Bus, Wayland, Docker) aren't there; and
nothing outlives the command. `.git/hooks` and `.git/config` stay read-only, so a command
can't leave something behind that runs later outside.

The home folder itself is never writable in here: a conversation without a folder works from
home, and a command that changes things there has to ask (`outside`).

    ok()              (it works here, why not)
    command(…)        ["bwrap", …, "bash", "-lc", cmd]
"""
from __future__ import annotations

import os
import re
import shutil
import subprocess
from functools import lru_cache
from pathlib import Path

from .config import CONFIG_DIR, HOME

# Hidden from commands: keys, tokens and browsers.
HIDDEN = [HOME / p for p in (
    ".ssh", ".gnupg", ".aws", ".azure", ".kube", ".password-store", ".netrc", ".git-credentials", ".npmrc", ".pypirc",
    ".docker/config.json", ".config/gh", ".config/gcloud", ".config/reef/keys", ".config/git/credentials", ".cargo/credentials.toml",
    ".local/share/keyrings", ".mozilla", ".thunderbird", ".config/mozilla", ".config/google-chrome", ".config/chromium", ".config/BraveSoftware",
    ".config/Claude", ".claude")] + [CONFIG_DIR]
# Environment variables a command doesn't get.
SECRET_ENV = re.compile(r"(KEY|TOKEN|SECRET|PASSW|CREDENTIAL|AUTH)", re.I)
SESSION_ENV = re.compile(r"^(DBUS_|WAYLAND_|HYPRLAND_|DISPLAY$|XAUTHORITY$|SSH_|GPG_|XDG_RUNTIME_DIR$|SWAYSOCK$|DOCKER_HOST$|I3SOCK$)")
READONLY_IN_FOLDER = (".git/hooks", ".git/config", ".coral", ".mcp.json")


@lru_cache(maxsize=1)
def ok() -> tuple[bool, str]:
    b = shutil.which("bwrap")
    if not b:
        return False, "bubblewrap isn't installed"
    try:
        r = subprocess.run([b, "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--unshare-pid", "--unshare-net", "true"],
                           capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError) as e:
        return False, str(e)
    return (True, "") if r.returncode == 0 else (False, (r.stderr.strip().splitlines() or ["bwrap doesn't work here"])[-1][:200])


def env(inside: bool = True) -> dict:
    """A command's environment. Without Python's cached bytecode: it goes by the second and the size,
    so a fix made right after a failing run could be passed over."""
    e = os.environ | {"TERM": "dumb", "NO_COLOR": "1", "PAGER": "cat", "GIT_PAGER": "cat", "GIT_TERMINAL_PROMPT": "0", "PYTHONDONTWRITEBYTECODE": "1"}
    if not inside:
        return e
    return {k: v for k, v in e.items() if not SECRET_ENV.search(k) and not SESSION_ENV.search(k)}


def _within(p: Path, top: Path) -> bool:
    return p == top or top in p.parents


def command(cmd: str, cwd: Path, *, write: bool = True, network: bool = False, extra: list[str] | None = None) -> list[str]:
    """The command line that runs `cmd` with bash in the sandbox. `write`: the folder can be
    changed; `extra`: other folders that can (Settings.sandbox_write)."""
    a = ["bwrap", "--die-with-parent", "--new-session", "--unshare-pid", "--unshare-ipc", "--unshare-uts", "--unshare-cgroup-try"]
    if not network:
        a.append("--unshare-net")
    a += ["--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--tmpfs", "/tmp"]
    if Path("/run").is_dir():
        a += ["--tmpfs", "/run", "--ro-bind-try", "/run/current-system", "/run/current-system"]
        if network:                      # resolv.conf usually points in here
            a += ["--ro-bind-try", "/run/systemd/resolve", "/run/systemd/resolve", "--ro-bind-try", "/run/NetworkManager", "/run/NetworkManager"]
    for raw in extra or []:
        p = Path(os.path.expanduser(raw)).resolve()
        if write and p.exists() and not _within(HOME, p):
            a += ["--bind", str(p), str(p)]
    folder = write and not _within(HOME, cwd)      # never home itself, nor what holds it
    a += ["--bind" if folder else "--ro-bind", str(cwd), str(cwd)] if cwd != HOME and not _within(HOME, cwd) else []
    if folder:
        for n in READONLY_IN_FOLDER:
            if (cwd / n).exists():
                a += ["--ro-bind", str(cwd / n), str(cwd / n)]
    for p in HIDDEN:                     # after the folder, which may hold some of them
        if _within(cwd, p):
            continue
        if p.is_dir() and not p.is_symlink():
            a += ["--tmpfs", str(p), "--remount-ro", str(p)]      # a write fails instead of being thrown away
        elif p.is_file():
            a += ["--ro-bind", "/dev/null", str(p.resolve())]
    return a + ["--chdir", str(cwd), "bash", "-lc", cmd]
