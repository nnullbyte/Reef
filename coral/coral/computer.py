"""Computer use: the agent sees the screen and moves the pointer and types (Hyprland).

Off unless the session asks for it (Reef: coral.computerUse; POST /coral/agent {computer: true}).
Every tool here asks first, even in "yolo" mode, unless the person chose "always" for it or the
session is in "all" mode; the client shows what will happen (the preview) before it does.

    screenshot       grim, the focused monitor (or one named), with the pointer, scaled so its long
                     side is at most SHOT_MAX px; the picture goes to the model as an image, and its
                     size and where it sits are kept so the coordinates the model gives back land right
    watch            a few screenshots over a few seconds (loading, animations, video), sent together
    pointer          move, click, double_click, right_click, middle_click, drag, scroll, at
                     x, y in the last screenshot's pixels: Hyprland moves it (hl.dsp.cursor.move with
                     a Lua config, movecursor without), ydotool presses (ydotoold is started on
                     demand: systemctl --user start ydotool)
    keyboard         text (wtype) or keys ("ctrl+c", "super+1", "enter")
    windows          what's open (hyprctl clients and monitors), for models that can't see
    focus_window     raise one of them by its address

With `look` in the display (Reef: coral.computerLook, on by default), every pointer, keyboard and
focus step ends with a fresh screenshot (after LOOK_SETTLE), so the model sees what its step did
without asking for one: the nearest thing to a live view a model can take.

A client that shows a sign while Coral is in control (Reef) sets `sign` in the display it passes:
before a screenshot the session asks it to hide the sign and waits until it says it's gone
(Computer.hide / Computer.show, at most SIGN_WAIT seconds), so the picture never shows it.

Nothing runs without a Wayland session: the client passes WAYLAND_DISPLAY and
HYPRLAND_INSTANCE_SIGNATURE when it creates the session (they go stale after Hyprland restarts).
"""
from __future__ import annotations

import asyncio
import base64
import json
import os
import re
import shutil

SHOT_MAX = 1280
SIGN_WAIT = 1.0         # seconds a screenshot waits for the client to hide its sign
LOOK_SETTLE = 0.35      # seconds after a step before its screenshot (menus open, pages react)
ACTS = {"pointer", "keyboard", "focus_window"}

S, I = {"type": "string"}, {"type": "integer"}


def _fn(name, desc, props, required=()):
    return {"type": "function", "function": {"name": name, "description": desc, "parameters": {
        "type": "object", "properties": props, "required": list(required)}}}


SCHEMAS = [
    _fn("screenshot", "Take a picture of the screen (the focused monitor unless one is named), with the pointer. "
        "Coordinates for pointer are in this picture's pixels.",
        {"monitor": S}),
    _fn("watch", "Watch the screen for a few seconds: several screenshots in a row (while something loads, "
        "plays or animates), sent together, oldest first.",
        {"seconds": {"type": "number", "minimum": 0.5, "maximum": 10}, "frames": {"type": "integer", "minimum": 2, "maximum": 4}}),
    _fn("pointer", "Use the mouse at x, y (pixels of the last screenshot). Actions: move, click, double_click, "
        "right_click, middle_click, drag (from x, y to to_x, to_y), scroll (direction up/down/left/right, amount in notches).",
        {"action": {"type": "string", "enum": ["move", "click", "double_click", "right_click", "middle_click", "drag", "scroll"]},
         "x": I, "y": I, "to_x": I, "to_y": I,
         "direction": {"type": "string", "enum": ["up", "down", "left", "right"]}, "amount": I}, ["action"]),
    _fn("keyboard", "Type text into the focused window, or press keys: \"ctrl+c\", \"super+1\", \"enter\", \"alt+tab\". "
        "Give text or keys, not both.", {"text": S, "keys": S}),
    _fn("windows", "List the open windows (title, app, workspace, position, size, address) and the monitors.", {}),
    _fn("focus_window", "Focus a window by its address from windows.", {"address": S}, ["address"]),
]
NAMES = {s["function"]["name"] for s in SCHEMAS}

PROMPT = """
# Using the computer
You can use this computer: you can see the screen (screenshot) and use the mouse and keyboard (pointer,
keyboard), on the user's real desktop (Hyprland on Linux), and list and focus windows (windows,
focus_window). When the user asks you to do something on the computer (open or use an app, a web page,
a setting), do it with these tools instead of explaining how; the user approves each step. Take a
screenshot first; after that every pointer, keyboard and focus step comes back with a fresh screenshot
of what it did (when "Screen after:" is in its result), so you don't need to ask for one. Use watch to
wait for something that takes time. A small orb at the top center of the screen, if you see one, is
you (Coral): leave it alone, and never press Escape to close it. Coordinates are pixels of the latest screenshot. Prefer the
keyboard and the bash tool when they do the job. Never type passwords, card numbers or other secrets, never buy, send or delete
anything, and stop and ask when a page asks for any of that."""

# wtype key names for what models tend to write
KEYS = {"enter": "Return", "return": "Return", "esc": "Escape", "escape": "Escape", "tab": "Tab",
        "backspace": "BackSpace", "delete": "Delete", "del": "Delete", "space": "space", "up": "Up",
        "down": "Down", "left": "Left", "right": "Right", "home": "Home", "end": "End",
        "pageup": "Prior", "page_up": "Prior", "pagedown": "Next", "page_down": "Next", "insert": "Insert",
        "print": "Print", "menu": "Menu", "capslock": "Caps_Lock"}
MODS = {"ctrl": "ctrl", "control": "ctrl", "shift": "shift", "alt": "alt", "super": "logo", "win": "logo",
        "meta": "logo", "logo": "logo", "cmd": "logo", "altgr": "altgr"}
BUTTONS = {"click": "0xC0", "right_click": "0xC1", "middle_click": "0xC2"}


class Computer:
    def __init__(self):
        self.env: dict[str, str] = {}
        self.shot: dict | None = None      # {monitor, x, y, factor, width, height}
        self.hide = None                   # async (): the client's sign is hidden when it returns
        self.show = None                   # async (): it may show again
        self.look = True                   # a fresh screenshot after every step (ACTS)
        self.lua: bool | None = None       # Hyprland takes Lua dispatchers (found on the first one)

    def set_display(self, d: dict | None) -> None:
        for k in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            if d and isinstance(d.get(k), str) and d[k]:
                self.env[k] = d[k]
                self.lua = None            # a new Hyprland may take another syntax
        if d and isinstance(d.get("look"), bool):
            self.look = d["look"]

    # ── what the person is asked ───────────────────────────────────────
    def preview(self, name: str, a: dict) -> str:
        if name == "screenshot":
            return f"Take a picture of {a.get('monitor') or 'the focused monitor'} and show it to the model"
        if name == "watch":
            return f"Watch the screen for {a.get('seconds') or 2} s and show the model {a.get('frames') or 3} pictures"
        if name == "pointer":
            act = str(a.get("action", "")).replace("_", " ")
            if act == "drag":
                return f"drag from {a.get('x')}, {a.get('y')} to {a.get('to_x')}, {a.get('to_y')}"
            if act == "scroll":
                where = f" at {a.get('x')}, {a.get('y')}" if a.get("x") is not None else ""
                return f"scroll {a.get('direction', 'down')} {a.get('amount') or 3}{where}"
            return f"{act} at {a.get('x')}, {a.get('y')}"
        if name == "keyboard":
            return f"type: {a['text']}" if a.get("text") else f"press {a.get('keys', '')}"
        if name == "focus_window":
            return f"focus {a.get('address', '')}"
        return "list the open windows"

    # ── running ────────────────────────────────────────────────────────
    async def run(self, name: str, a: dict):
        try:
            out = await getattr(self, "t_" + name)(**a)
            if name in ACTS and self.look and isinstance(out, str):
                # What the step did, at once: the screen a moment later.
                await asyncio.sleep(LOOK_SETTLE)
                try:
                    shot = await self.t_screenshot(self.shot["monitor"] if self.shot else None)
                    out = {"text": f"{out} Screen after: {shot['text']}", "image": shot["image"]}
                except (ToolError, OSError) as e:
                    out = f"{out} (no screenshot after it: {e})"
            return out
        except TypeError as e:
            return f"ERROR: bad arguments: {e}"
        except ToolError as e:
            return f"ERROR: {e}"
        except Exception as e:
            return f"ERROR: {type(e).__name__}: {e}"

    async def _exec(self, *cmd: str, stdin: bytes | None = None) -> bytes:
        if not shutil.which(cmd[0]):
            raise ToolError(f"{cmd[0]} isn't installed")
        p = await asyncio.create_subprocess_exec(
            *cmd, stdin=asyncio.subprocess.PIPE if stdin is not None else asyncio.subprocess.DEVNULL,
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE, env=os.environ | self.env)
        try:
            out, err = await asyncio.wait_for(p.communicate(stdin), timeout=20)
        except BaseException:
            # Stopped (or too slow): what it was doing stops too.
            if p.returncode is None:
                p.kill()
            raise
        if p.returncode != 0:
            raise ToolError(f"{cmd[0]}: {(err or out).decode(errors='replace').strip()[:300] or p.returncode}")
        return out

    async def _hypr(self, what: str):
        return json.loads(await self._exec("hyprctl", what, "-j"))

    async def _dispatch(self, lua: str, *legacy: str) -> None:
        """A Hyprland dispatcher: the Lua form with a Lua config (0.57+), the old one without
        (found on the first call). Hyprland answers problems as text, sometimes with exit 0, so
        anything but "ok" fails."""
        def check(out: bytes) -> None:
            text = out.decode(errors="replace").strip()
            if text and text != "ok":
                raise ToolError(re.sub(r"^(warning|error):?\s*(=?\[[^]]*\]:-?\d+:\s*)?", "", text, flags=re.I)[:300])
        if self.lua is not False:
            try:
                check(await self._exec("hyprctl", "dispatch", lua))
                self.lua = True
                return
            except ToolError as e:
                if self.lua:
                    raise
                try:                     # first call: maybe a Hyprland without Lua
                    check(await self._exec("hyprctl", "dispatch", *legacy))
                except ToolError:
                    raise e
                self.lua = False
                return
        check(await self._exec("hyprctl", "dispatch", *legacy))

    async def _monitor(self, name: str | None) -> dict:
        mons = await self._hypr("monitors")
        for m in mons:
            if (name and m["name"] == name) or (not name and m.get("focused")):
                return m
        if name:
            raise ToolError(f"no monitor {name} (there's {', '.join(m['name'] for m in mons)})")
        return mons[0]

    async def t_screenshot(self, monitor=None):
        m = await self._monitor(monitor)
        rotated = m.get("transform", 0) % 2 == 1
        lw = (m["height"] if rotated else m["width"]) / m["scale"]
        lh = (m["width"] if rotated else m["height"]) / m["scale"]
        factor = min(1.0, SHOT_MAX / max(lw, lh))
        if self.hide:
            await self.hide()
        try:
            png = await self._exec("grim", "-c", "-s", f"{factor:.4f}", "-l", "3", "-o", m["name"], "-")
        finally:
            if self.show:
                await self.show()
        w, h = round(lw * factor), round(lh * factor)
        self.shot = {"monitor": m["name"], "x": m["x"], "y": m["y"], "factor": factor, "width": w, "height": h}
        return {"text": f"Screenshot of {m['name']}: {w}x{h} px (attached).",
                "image": "data:image/png;base64," + base64.b64encode(png).decode()}

    async def t_watch(self, seconds=2, frames=3):
        seconds = max(0.5, min(10.0, float(seconds or 2)))
        frames = max(2, min(4, int(frames or 3)))
        mon = self.shot["monitor"] if self.shot else None
        pics = []
        for i in range(frames):
            if i:
                await asyncio.sleep(seconds / (frames - 1))
            pics.append((await self.t_screenshot(mon))["image"])
        return {"text": f"{frames} screenshots over {seconds:g} s (attached, oldest first).", "images": pics}

    def _at(self, x, y) -> tuple[int, int]:
        if x is None or y is None:
            raise ToolError("give x and y")
        if not self.shot:
            raise ToolError("take a screenshot first: x and y are in its pixels")
        s = self.shot
        if not (0 <= int(x) <= s["width"] and 0 <= int(y) <= s["height"]):
            raise ToolError(f"{x}, {y} is outside the screenshot ({s['width']}x{s['height']})")
        px, py = min(int(x), s["width"] - 1), min(int(y), s["height"] - 1)
        return round(s["x"] + px / s["factor"]), round(s["y"] + py / s["factor"])

    async def _ydotool(self, *args: str) -> None:
        sock = os.environ.get("YDOTOOL_SOCKET") or os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), ".ydotool_socket")
        if not os.path.exists(sock):
            try:
                await self._exec("systemctl", "--user", "start", "ydotool.service")
            except ToolError:
                pass
            for _ in range(20):
                if os.path.exists(sock):
                    break
                await asyncio.sleep(0.1)
            else:
                raise ToolError("clicking needs ydotoold: systemctl --user enable --now ydotool")
        await self._exec("ydotool", *args)

    async def _move(self, x, y) -> None:
        gx, gy = self._at(x, y)
        await self._dispatch(f"hl.dsp.cursor.move({{ x = {gx}, y = {gy} }})", "movecursor", str(gx), str(gy))

    async def t_pointer(self, action, x=None, y=None, to_x=None, to_y=None, direction="down", amount=3):
        if action == "move":
            await self._move(x, y)
            return f"Moved to {x}, {y}."
        if action in BUTTONS or action == "double_click":
            await self._move(x, y)
            await asyncio.sleep(0.05)
            if action == "double_click":
                await self._ydotool("click", "-r", "2", "-D", "80", "0xC0")
            else:
                await self._ydotool("click", BUTTONS[action])
            return f"{action.replace('_', ' ').capitalize()} at {x}, {y}."
        if action == "drag":
            self._at(to_x, to_y)
            await self._move(x, y)
            await self._ydotool("click", "0x40")
            try:
                await asyncio.sleep(0.1)
                await self._move(to_x, to_y)
                await asyncio.sleep(0.1)
            finally:
                await self._ydotool("click", "0x80")
            return f"Dragged from {x}, {y} to {to_x}, {to_y}."
        if action == "scroll":
            if x is not None and y is not None:
                await self._move(x, y)
            n = max(1, min(30, int(amount or 3)))
            # evdev's wheel: positive is up (and right)
            dx = {"left": -n, "right": n}.get(direction, 0)
            dy = {"up": n, "down": -n}.get(direction, 0)
            await self._ydotool("mousemove", "-w", "-x", str(dx), "-y", str(dy))
            return f"Scrolled {direction} {n}."
        raise ToolError(f"unknown action {action}")

    async def t_keyboard(self, text=None, keys=None):
        if text and keys:
            raise ToolError("give text or keys, not both")
        if text:
            await self._exec("wtype", "--", str(text))
            return f"Typed {len(str(text))} characters."
        if not keys:
            raise ToolError("give text or keys")
        args: list[str] = []
        for combo in str(keys).split():
            parts = [p for p in combo.split("+") if p]
            mods = [MODS[p.lower()] for p in parts[:-1] if p.lower() in MODS]
            unknown = [p for p in parts[:-1] if p.lower() not in MODS]
            if unknown:
                raise ToolError(f"not a modifier: {', '.join(unknown)}")
            last = parts[-1] if parts else ""
            if last.lower() in MODS and not mods:
                args += ["-M", MODS[last.lower()], "-m", MODS[last.lower()]]
                continue
            key = KEYS.get(last.lower(), last)
            for md in mods:
                args += ["-M", md]
            args += ["-k", key]
            for md in reversed(mods):
                args += ["-m", md]
        await self._exec("wtype", *args)
        return f"Pressed {keys}."

    async def t_windows(self):
        clients = await self._hypr("clients")
        mons = await self._hypr("monitors")
        active = (await self._hypr("activewindow")) or {}
        rows = [f"Monitors: " + "; ".join(f"{m['name']} {m['width']}x{m['height']} at {m['x']},{m['y']}"
                                          f" scale {m['scale']}{' (focused)' if m.get('focused') else ''}" for m in mons)]
        for c in sorted(clients, key=lambda c: (c.get("workspace", {}).get("id", 0), c.get("focusHistoryID", 0))):
            if not c.get("mapped", True):
                continue
            mark = " (focused)" if c.get("address") == active.get("address") else ""
            rows.append(f"{c['address']}  [{c.get('class', '')}] {c.get('title', '')[:80]}  workspace "
                        f"{c.get('workspace', {}).get('name', '?')}  at {c['at'][0]},{c['at'][1]} size "
                        f"{c['size'][0]}x{c['size'][1]}{mark}")
        return "\n".join(rows)

    async def t_focus_window(self, address):
        if not str(address).startswith("0x"):
            raise ToolError("an address from windows, like 0x55d1c2a0")
        await self._dispatch(f"hl.dsp.focus({{ window = 'address:{address}' }})", "focuswindow", f"address:{address}")
        return f"Focused {address}."


class ToolError(Exception):
    pass
