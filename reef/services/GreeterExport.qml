pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "schemegen.js" as Gen

// The login screen's look (SURFACES.md → Login screen; sddm/). SDDM's greeter runs as its
// own user and can't read ~/.config/reef, so whenever something the login screen shows
// changes, Reef writes it to `dir`: theme.conf.user (`background`; `options`: base64 JSON
// { options, scheme, people }; `disk`: how full / is), the wallpaper and your picture. The theme in
// /usr/share/sddm/themes/reef reads theme.conf.user through a link. `reef install` makes
// `dir` (/var/lib/reef/greeter, yours, readable by everyone) and the link; without them
// nothing is written (`ready` stays false).
//
// What it writes (Settings → Lock screen → Login screen, greeter.*):
//   look "lock"  the lock screen's settings, the desktop's wallpaper and colors
//   look "own"   the same, with its own face, password style and wallpaper (colors made
//                from that wallpaper, as the desktop's are, when they come from it)
//
//   GreeterExport.exportNow()     `reef greeter sync`
Singleton {
    id: root

    readonly property string dir: Quickshell.env("REEF_GREETER_DIR") || "/var/lib/reef/greeter"
    // The folder is there and writable (checked on each write).
    property bool ready: false
    property string lastError: ""

    function exportNow() {
        debounce.stop();
        _write();
    }

    // ── what the login screen shows ─────────────────────────────
    readonly property var greeter: Config.options.greeter
    readonly property bool own: greeter.look === "own"
    readonly property string wallpaperSource: own && greeter.wallpaper !== "" ? greeter.wallpaper : Config.wallpaperImage
    // Its own wallpaper makes its own colors when the desktop's come from the wallpaper.
    readonly property bool ownColors: own && greeter.wallpaper !== "" && Config.options.look.palette === "wallpaper"
        && Config.options.look.staticColor === ""
    property var _ownScheme: null

    ColorQuantizer {
        source: root.ownColors ? "file://" + root.greeter.wallpaper : ""
        depth: 4
        rescaleSize: 96
        onColorsChanged: {
            if (!root.ownColors)
                return;
            try {
                const seeds = Gen.seeds(Array.from(colors ?? []));
                root._ownScheme = Gen.generate(seeds[0] ?? Tokens.seed, seeds[1] ?? "", Config.options.look.colorfulness);
            } catch (e) {
                root._ownScheme = null;
            }
        }
    }

    function _ext(path) {
        const m = /\.[A-Za-z0-9]+$/.exec(path.slice(path.lastIndexOf("/") + 1));
        return m ? m[0].toLowerCase() : "";
    }

    // The options the login screen needs, from the config file as written (the login
    // screen fills in the rest from Reef's defaults).
    function _payload(c) {
        const pick = (o, keys) => {
            const out = {};
            for (const k of keys)
                if (o && k in o)
                    out[k] = o[k];
            return out;
        };
        const lock = Object.assign({}, c.lock ?? {});
        if (own) {
            lock.face = greeter.face;
            lock.password = greeter.password;
        }
        const look = Object.assign({}, c.look ?? {});
        look.wallpaper = wallpaperSource !== "" ? dir + "/wallpaper" + _ext(wallpaperSource) : "";
        const avatar = Lock.avatar.replace(/^file:\/\//, "");
        const people = {};
        people[Lock.userName] = {
            name: Lock.displayName,
            avatar: avatar !== "" ? dir + "/avatar-" + Lock.userName + _ext(avatar) : ""
        };
        return {
            options: {
                look: look,
                scale: c.scale,
                motion: c.motion,
                performance: c.performance,
                user: pick(c.user, ["shape", "handle"]),
                lock: lock,
                home: pick(c.home, ["clock", "temperatureUnit"]),
                weather: pick(c.weather, ["cities", "home"]),
                island: pick(c.island, ["color"]),
                bar: pick(c.bar, ["unified", "clockFormat"]),
                battery: c.battery,
                notifications: c.notifications,
                sounds: pick(c.sounds, ["enabled", "volume", "typing"]),
                // The language in use, not "system": the greeter runs with SDDM's own $LANG.
                region: { language: I18n.language }
            },
            scheme: ownColors ? _ownScheme : Scheme.scheme,
            people: people
        };
    }

    function _write() {
        if (writer.running) {
            debounce.restart();
            return;
        }
        let c = {};
        try {
            c = JSON.parse(configFile.text());
        } catch (e) {
            return;
        }
        const avatar = Lock.avatar.replace(/^file:\/\//, "");
        writer.command = ["sh", "-c", writer.script, "reef-greeter", dir,
            wallpaperSource, wallpaperSource !== "" ? "wallpaper" + _ext(wallpaperSource) : "",
            avatar, avatar !== "" ? "avatar-" + Lock.userName + _ext(avatar) : "", "avatar-" + Lock.userName,
            JSON.stringify(_payload(c))];
        writer.running = true;
    }

    // Changes come in bursts (a slider, the scheme crossfading in): write once they settle.
    Timer {
        id: debounce
        interval: Tokens.greeterExportDelay
        onTriggered: root._write()
    }
    function _schedule() {
        if (Config.loaded)
            debounce.restart();
    }

    FileView {
        id: configFile
        path: Config.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._schedule()
    }
    Connections {
        target: Scheme
        function onSchemeChanged() { root._schedule(); }
    }
    Connections {
        target: Lock
        function onAvatarChanged() { root._schedule(); }
        function onDisplayNameChanged() { root._schedule(); }
    }
    on_OwnSchemeChanged: _schedule()

    // Copies the pictures when they changed, then swaps theme.conf.user in whole.
    // $1 dir  $2 wallpaper  $3 its name there  $4 picture  $5 its name there  $6 the old
    // pictures' prefix  $7 the JSON
    Process {
        id: writer
        readonly property string script: `
            d="$1"
            [ -d "$d" ] && [ -w "$d" ] || exit 3
            put() {   # put SRC NAME PREFIX
                [ -n "$1" ] && [ -r "$1" ] || { rm -f "$d/$3".*; return 0; }
                cmp -s "$1" "$d/$2" 2>/dev/null && return 0
                rm -f "$d/$3".* "$d/$3"
                cp -f "$1" "$d/.$2.tmp" && chmod 644 "$d/.$2.tmp" && mv -f "$d/.$2.tmp" "$d/$2"
            }
            put "$2" "$3" wallpaper
            put "$4" "$5" "$6"
            {
                echo "# Written by Reef (Settings → Lock screen → Login screen). Changes here are replaced."
                echo "[General]"
                [ -n "$3" ] && [ -r "$2" ] && echo "background=$d/$3" || echo "background="
                printf 'options=%s\\n' "$(printf '%s' "$7" | base64 -w0)"
                # How full the disk is (the greeter has no df): "used:size" in bytes.
                printf 'disk=%s\\n' "$(df -B1 --output=used,size / 2>/dev/null | awk 'NR==2 { print $1 ":" $2 }')"
            } > "$d/.theme.conf.user.tmp" && chmod 644 "$d/.theme.conf.user.tmp" && mv -f "$d/.theme.conf.user.tmp" "$d/theme.conf.user"
        `
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") root.lastError = text.trim()
        }
        onExited: code => {
            root.ready = code === 0;
            if (code === 0)
                root.lastError = "";
        }
    }
}
