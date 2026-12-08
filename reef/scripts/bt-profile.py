#!/usr/bin/env python3
"""Switches a Bluetooth audio device between music mode (A2DP: good sound, no microphone)
and headset mode (HFP: microphone on, phone-call sound). Picks the best available profile of
that kind by name, since the profile indexes differ from device to device.

Usage (from reef/services/Audio.qml):
    bt-profile.py <pipewire-device-id> headset|music

Uses pw-dump (PipeWire) and wpctl (WirePlumber). Exits 1 if the device has no such profile.
"""
import json
import subprocess
import sys


def main():
    dev, mode = int(sys.argv[1]), sys.argv[2]
    prefix = "headset-head-unit" if mode == "headset" else "a2dp-sink"
    objs = json.loads(subprocess.run(["pw-dump", str(dev)], capture_output=True, text=True).stdout or "[]")
    profiles = []
    for o in objs:
        if o.get("id") == dev:
            profiles = o.get("info", {}).get("params", {}).get("EnumProfile", [])
    ok = [p for p in profiles if str(p.get("name", "")).startswith(prefix) and p.get("available") != "no"]
    if not ok:
        sys.exit(1)
    best = max(ok, key=lambda p: p.get("priority", 0))
    sys.exit(subprocess.run(["wpctl", "set-profile", str(dev), str(best["index"])]).returncode)


if __name__ == "__main__":
    main()
