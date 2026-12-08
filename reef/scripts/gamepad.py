#!/usr/bin/env python3
"""Reef's gamepad helper (Dive's controller): reads every connected gamepad and prints Dive's
buttons, one per line: up, down, left, right, a, b, y, lb, rb, and open (the open button
or chord). Python's standard library only.

It reads only the event devices udev marks as joysticks (ID_INPUT_JOYSTICK), which systemd's
uaccess rule lets the logged-in user read: no input group, and no keyboard is ever opened.
Plugging and unplugging are followed with inotify on /dev/input. The d-pad, its hat axes
and the left stick all move; holding one repeats.

It reads commands on stdin: "grab" keeps the pads' input from other apps (the game) while
Dive is open, "release" gives it back. When stdin closes (the shell quit or crashed) it
releases everything and exits.

Usage (from reef/services/Gamepad.qml):
    gamepad.py [--open select+start|guide|select|start] [--device PATH]
--device reads one device (or a pipe of input_event records) instead, for testing.
Status lines start with "#": "#pads <n>".
"""
import argparse
import ctypes
import ctypes.util
import errno
import fcntl
import glob
import os
import select
import struct
import sys
import time

EVENT = struct.Struct("llHHi")          # struct input_event on 64-bit Linux
ABSINFO = struct.Struct("iiiiii")       # value, minimum, maximum, fuzz, flat, resolution
EV_KEY, EV_ABS = 0x01, 0x03
ABS_X, ABS_Y, ABS_HAT0X, ABS_HAT0Y = 0x00, 0x01, 0x10, 0x11

KEYS = {
    0x130: "a",        # BTN_SOUTH
    0x131: "b",        # BTN_EAST
    0x133: "y",        # BTN_NORTH (the top face button)
    0x136: "lb",       # BTN_TL
    0x137: "rb",       # BTN_TR
    0x13a: "select",   # BTN_SELECT
    0x13b: "start",    # BTN_START
    0x13c: "guide",    # BTN_MODE
    0x220: "up",       # BTN_DPAD_*
    0x221: "down",
    0x222: "left",
    0x223: "right",
}
DIRECTIONS = ("up", "down", "left", "right")
REPEAT_DELAY, REPEAT_EVERY = 0.4, 0.12  # seconds, holding a direction
STICK_ON, STICK_OFF = 0.6, 0.3          # of the stick's half range


def ioc(direction, nr, size):
    return (direction << 30) | (size << 16) | (ord("E") << 8) | nr


EVIOCGRAB = ioc(1, 0x90, 4)


def eviocgabs(axis):
    return ioc(2, 0x40 + axis, ABSINFO.size)


def out(line):
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


def is_gamepad(event_name):
    """udev's verdict, from its database (the same that grants uaccess)."""
    try:
        with open(f"/sys/class/input/{event_name}/dev") as f:
            major, minor = f.read().strip().split(":")
        with open(f"/run/udev/data/c{major}:{minor}") as f:
            return any(line.strip() == "E:ID_INPUT_JOYSTICK=1" for line in f)
    except OSError:
        return False


class Pad:
    def __init__(self, path, fd):
        self.path, self.fd = path, fd
        self.ranges = {}
        for axis in (ABS_X, ABS_Y):
            try:
                info = ABSINFO.unpack(fcntl.ioctl(fd, eviocgabs(axis), bytes(ABSINFO.size)))
                self.ranges[axis] = (info[1], info[2])
            except OSError:
                self.ranges[axis] = (-32768, 32767)   # the usual range (and a pipe's, in tests)
        self.stick ={ABS_X: 0, ABS_Y: 0}   # -1, 0, 1 per axis, after the thresholds
        self.grabbed = False

    def grab(self, on):
        if on == self.grabbed:
            return
        try:
            fcntl.ioctl(self.fd, EVIOCGRAB, 1 if on else 0)
            self.grabbed = on
        except OSError:
            pass

    def close(self):
        self.grab(False)
        try:
            os.close(self.fd)
        except OSError:
            pass


class Helper:
    def __init__(self, chord, device):
        self.chord = set(chord.split("+"))
        self.device = device
        self.pads = {}
        self.held = set()          # buttons down, across pads (select, start, guide)
        self.chord_fired = False
        self.direction = None      # the direction being held, and when it repeats next
        self.repeat_at = 0.0
        self.grab = False
        self.rescan_at = 0.0
        self.inotify = None

    # ── devices ──
    def scan(self):
        if self.device:
            wanted = [self.device]
        else:
            wanted = [p for p in sorted(glob.glob("/dev/input/event*")) if is_gamepad(os.path.basename(p))]
        for path in list(self.pads):
            if path not in wanted:
                self.pads.pop(path).close()
        for path in wanted:
            if path in self.pads:
                continue
            try:
                fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
            except OSError:
                continue            # not ours to read (yet: the ACL comes a moment later)
            pad = Pad(path, fd)
            pad.grab(self.grab)
            self.pads[path] = pad
        out(f"#pads {len(self.pads)}")

    def watch(self):
        if self.device:
            return
        libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
        fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        if fd < 0:
            return
        IN_ATTRIB, IN_CREATE, IN_DELETE = 0x4, 0x100, 0x200
        if libc.inotify_add_watch(fd, b"/dev/input", IN_ATTRIB | IN_CREATE | IN_DELETE) < 0:
            os.close(fd)
            return
        self.inotify = fd

    # ── buttons ──
    def press(self, name):
        if name in ("select", "start", "guide"):
            self.held.add(name)
            if self.chord <= self.held and not self.chord_fired:
                self.chord_fired = True
                out("open")
            return
        if name in DIRECTIONS:
            self.direction = name
            self.repeat_at = time.monotonic() + REPEAT_DELAY
        out(name)

    def release(self, name):
        self.held.discard(name)
        if not (self.chord <= self.held):
            self.chord_fired = False
        if name == self.direction:
            self.direction = None

    def key(self, code, value):
        name = KEYS.get(code)
        if name is None:
            return
        if value == 1:
            self.press(name)
        elif value == 0:
            self.release(name)

    def axis(self, pad, code, value):
        if code in (ABS_HAT0X, ABS_HAT0Y):
            neg, pos = ("left", "right") if code == ABS_HAT0X else ("up", "down")
            for name in (neg, pos):
                self.release(name)
            if value:
                self.press(neg if value < 0 else pos)
            return
        if code not in pad.ranges:
            return
        lo, hi = pad.ranges[code]
        half = max(1, (hi - lo) / 2)
        x = (value - (lo + hi) / 2) / half
        state = pad.stick[code]
        neg, pos = ("left", "right") if code == ABS_X else ("up", "down")
        if state == 0 and abs(x) >= STICK_ON:
            pad.stick[code] = -1 if x < 0 else 1
            self.press(neg if x < 0 else pos)
        elif state != 0 and abs(x) <= STICK_OFF:
            self.release(neg if state < 0 else pos)
            pad.stick[code] = 0

    def read(self, pad):
        try:
            data = os.read(pad.fd, EVENT.size * 64)
        except BlockingIOError:
            return True
        except OSError as e:
            return e.errno not in (errno.ENODEV, errno.EBADF)
        if not data and self.device:
            return False
        for i in range(0, len(data) - EVENT.size + 1, EVENT.size):
            _, _, kind, code, value = EVENT.unpack_from(data, i)
            if kind == EV_KEY:
                self.key(code, value)
            elif kind == EV_ABS:
                self.axis(pad, code, value)
        return True

    def command(self, line):
        line = line.strip()
        if line in ("grab", "release"):
            self.grab = line == "grab"
            for pad in self.pads.values():
                pad.grab(self.grab)

    # ── loop ──
    def run(self):
        self.watch()
        self.scan()
        stdin = sys.stdin.fileno()
        while True:
            now = time.monotonic()
            waits = [t - now for t in (self.repeat_at if self.direction else 0, self.rescan_at) if t]
            timeout = max(0.0, min(waits)) if waits else None
            fds = [stdin] + [p.fd for p in self.pads.values()] + ([self.inotify] if self.inotify else [])
            try:
                ready, _, _ = select.select(fds, [], [], timeout)
            except InterruptedError:
                continue
            for fd in ready:
                if fd == stdin:
                    line = sys.stdin.readline()
                    if not line:
                        return 0        # the shell is gone
                    self.command(line)
                elif fd == self.inotify:
                    try:
                        os.read(fd, 4096)
                    except OSError:
                        pass
                    self.rescan_at = time.monotonic() + 0.5   # let udev set the device up
                else:
                    pad = next((p for p in self.pads.values() if p.fd == fd), None)
                    if pad and not self.read(pad):
                        self.pads.pop(pad.path).close()
                        if self.device:
                            return 0
                        out(f"#pads {len(self.pads)}")
            now = time.monotonic()
            if self.direction and now >= self.repeat_at:
                out(self.direction)
                self.repeat_at = now + REPEAT_EVERY
            if self.rescan_at and now >= self.rescan_at:
                self.rescan_at = 0.0
                self.scan()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--open", default="select+start")
    ap.add_argument("--device", default="")
    args = ap.parse_args()
    helper = Helper(args.open, args.device)
    try:
        return helper.run()
    except KeyboardInterrupt:
        return 0
    finally:
        for pad in helper.pads.values():
            pad.close()


if __name__ == "__main__":
    sys.exit(main())
