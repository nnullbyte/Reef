#!/usr/bin/env python3
"""Reef's file picker: asks the desktop portal (org.freedesktop.portal.FileChooser) for files
and prints each chosen path on its own line. With xdg-desktop-portal-gnome the portal shows
Nautilus's picker (Reef's portals config prefers it; GTK's otherwise), themed like every
libadwaita app, and hypr/reef.lua floats it small and centered.

Usage (from reef/services/FilePicker.qml):
    pick-file.py --title "Choose a wallpaper" [--images | --wallpapers] [--multiple] [--directory] [--folder DIR]

Exits 1 when cancelled or when there's no portal.
"""
import argparse
import os
import signal
import sys
import urllib.parse

from gi.repository import Gio, GLib

BUS = "org.freedesktop.portal.Desktop"
PATH = "/org/freedesktop/portal/desktop"
IFACE = "org.freedesktop.portal.FileChooser"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--title", default="Choose a file")
    ap.add_argument("--images", action="store_true")
    ap.add_argument("--wallpapers", action="store_true")   # pictures and videos (moving wallpapers)
    ap.add_argument("--multiple", action="store_true")
    ap.add_argument("--directory", action="store_true")
    ap.add_argument("--folder", default="")
    args = ap.parse_args()

    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    except GLib.Error as e:
        print(f"pick-file: no session bus: {e.message}", file=sys.stderr)
        return 1

    # The portal answers on a request object named after us and a token we pick, so listen
    # there before asking (the answer can't arrive before we're listening).
    token = f"reef{os.getpid()}"
    sender = bus.get_unique_name()[1:].replace(".", "_")
    request = f"{PATH}/request/{sender}/{token}"

    loop = GLib.MainLoop()
    result = {"code": 2, "uris": []}

    def on_response(_bus, _sender, _path, _iface, _signal, params):
        code, results = params.unpack()
        result["code"] = code
        result["uris"] = results.get("uris", [])
        loop.quit()

    # Matched by the request's path alone: the answer comes from the portal's unique bus
    # name, which a well-known sender filter may not recognise.
    bus.signal_subscribe(None, "org.freedesktop.portal.Request", "Response", request, None,
                         Gio.DBusSignalFlags.NONE, on_response)

    options = {
        "handle_token": GLib.Variant("s", token),
        "modal": GLib.Variant("b", True),
        "multiple": GLib.Variant("b", args.multiple),
        "directory": GLib.Variant("b", args.directory),
    }
    if args.images:
        images = ("Images", [(1, "image/*")])
        options["filters"] = GLib.Variant("a(sa(us))", [images])
        options["current_filter"] = GLib.Variant("(sa(us))", images)
    elif args.wallpapers:
        both = ("Pictures and videos", [(1, "image/*"), (1, "video/*")])
        options["filters"] = GLib.Variant("a(sa(us))", [both])
        options["current_filter"] = GLib.Variant("(sa(us))", both)
    if args.folder and os.path.isdir(args.folder):
        options["current_folder"] = GLib.Variant("ay", os.fsencode(args.folder) + b"\0")

    try:
        reply = bus.call_sync(BUS, PATH, IFACE, "OpenFile",
                              GLib.Variant("(ssa{sv})", ("", args.title, options)),
                              GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, -1, None)
        # An older portal may answer on a path of its own choosing.
        handle = reply.unpack()[0]
        if handle != request:
            bus.signal_subscribe(None, "org.freedesktop.portal.Request", "Response", handle, None,
                                 Gio.DBusSignalFlags.NONE, on_response)
    except GLib.Error as e:
        print(f"pick-file: the portal didn't answer: {e.message}", file=sys.stderr)
        return 1

    # Asked to stop (Reef opening a new picker): close this one's dialog first.
    def stop():
        try:
            bus.call_sync(BUS, handle, "org.freedesktop.portal.Request", "Close", None, None,
                          Gio.DBusCallFlags.NONE, 2000, None)
        except GLib.Error:
            pass
        loop.quit()
        return GLib.SOURCE_REMOVE
    try:
        from gi.repository import GLibUnix
        GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, stop)
    except ImportError:
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, stop)

    loop.run()
    if result["code"] != 0:
        return 1
    for uri in result["uris"]:
        print(urllib.parse.unquote(urllib.parse.urlparse(uri).path) if uri.startswith("file://") else uri)
    return 0


if __name__ == "__main__":
    sys.exit(main())
