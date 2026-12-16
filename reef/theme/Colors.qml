pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.components

// Live M3 color roles: Colors.primary, Colors.surfaceContainer, Colors.island, …
// (role properties come from the generated ColorRoles base type).
//
// Source: the generated scheme from services/Scheme for the current light/dark mode,
// or the reference scheme in tokens.json when there is none. The Island's body and grays
// are always the token values (pure black); its accent follows the scheme's dark primary
// (the Island is dark in every theme), and the heavy scrim is the scheme's surface at the
// token's alpha. Any change crossfades with effects-slow.
ColorRoles {
    id: root

    // "dark" or "light" after resolving Auto.
    readonly property string mode: {
        const t = Config.options.look.theme;
        if (t !== "auto")
            return t;
        const now = clock.hours * 60 + clock.minutes;
        const toMin = s => { const p = s.split(":"); return (+p[0]) * 60 + (+p[1] || 0); };
        const light = toMin(Config.options.look.autoLightAt), dark = toMin(Config.options.look.autoDarkAt);
        const isLight = light <= dark ? (now >= light && now < dark) : (now >= light || now < dark);
        return isLight ? "light" : "dark";
    }
    readonly property bool dark: mode === "dark"
    // Reference theme id (tokens.json) for the fallback, island roles and shadows.
    readonly property string themeId: mode + (Config.options.look.palette === "wallpaper" && ["neutral", "monochrome"].includes(Config.options.look.colorfulness) ? "-neutral" : "")
    readonly property bool fromWallpaper: Scheme.scheme !== null

    readonly property var shadowIsland: Tokens.shadows.shadowIsland[themeId]
    readonly property var shadowFloat: Tokens.shadows.shadowFloat[themeId]
    readonly property var shadowToast: Tokens.shadows.shadowToast[themeId]
    readonly property var shadowMenu: Tokens.shadows.shadowMenu[themeId]
    readonly property var shadowDialog: Tokens.shadows.shadowDialog[themeId]

    // ── frosted transparency (Settings → Look → Transparency; DESIGN.md) ──
    // The shell's chrome (the bar's cays and backdrop, Tide panels, edge OSDs, menus, toasts,
    // the switcher, the lock screen's pills) lets the compositor's blur of what's behind
    // show through: its container color at `frosted` opacity (chrome()), a `frosted-edge`
    // hairline (frostEdge) instead of a shadow, which would show through the glass. Each
    // surface's window blurs exactly its shape (FrostRegion, FilletRegion). Cards on a panel
    // stay solid, the Island is never frosted, and Performance → Blur off makes it solid.
    readonly property bool frosted: Config.options.look.transparency === "frosted" && Performance.blur
    // 1 solid … `frosted`; eases on effects-default when the setting changes.
    property real frost: frosted ? Tokens.frostedOpacity : 1
    Behavior on frost {
        MotionAnimation { spec: Motion.effectsDefault }
    }
    function chrome(c) {
        const q = Qt.color(c);
        return Qt.rgba(q.r, q.g, q.b, q.a * frost);
    }
    // The unified bar's backdrop: a lighter frost (`frosted-backdrop`), the cays on it solid.
    property real backdropFrost: frosted ? Tokens.frostedBackdropOpacity : 1
    Behavior on backdropFrost {
        MotionAnimation { spec: Motion.effectsDefault }
    }
    function chromeBackdrop(c) {
        const q = Qt.color(c);
        return Qt.rgba(q.r, q.g, q.b, q.a * backdropFrost);
    }
    readonly property color frostEdge: Qt.alpha(on.surface, (1 - frost) / (1 - Tokens.frostedOpacity) * Tokens.frostedEdgeOpacity)

    // Pick a role by token name at runtime (dev window, settings previews).
    function role(name) {
        return roles[name] ?? "transparent";
    }

    // The scheme we're heading to: reference first, then generated roles over it.
    readonly property var _target: {
        const ref = Tokens.referenceSchemes[themeId];
        const gen = Scheme.scheme ? Scheme.scheme[mode] : null;
        const out = {};
        for (const k of Object.keys(ref))
            out[k] = (gen && gen[k] && !Tokens.fixedRoles.includes(k)) ? gen[k] : ref[k];
        // The Island's accent: the dark scheme's primary, whatever the theme.
        const darkRef = Tokens.referenceSchemes[themeId.replace(/^light/, "dark")];
        const genDark = Scheme.scheme ? Scheme.scheme.dark : null;
        out.islandAccent = genDark?.primary ?? darkRef.primary;
        out.onIslandAccent = genDark?.onPrimary ?? darkRef.onPrimary;
        // Stop on the Island (Coral in control): the dark scheme's error, the same way.
        out.islandStop = genDark?.error ?? darkRef.error;
        out.onIslandStop = genDark?.onError ?? darkRef.onError;
        // The Island's color (Settings → Bar & Island → Island color): black unless a
        // lighter one is picked for visibility. "@role" comes from the dark scheme; a light
        // Island takes the light scheme's primary as its accent so it keeps its contrast.
        const tone = Tokens.islandTones[Config.options.island.color] ?? Tokens.islandTones.black;
        for (const k of Object.keys(tone)) {
            if (k === "name" || k === "accent")
                continue;
            const v = tone[k];
            out[k] = v.startsWith("@") ? (genDark?.[v.slice(1)] ?? darkRef[v.slice(1)]) : v;
        }
        if (tone.accent === "light") {
            const lightRef = Tokens.referenceSchemes[themeId.replace(/^dark/, "light")];
            const genLight = Scheme.scheme ? Scheme.scheme.light : null;
            out.islandAccent = genLight?.primary ?? lightRef.primary;
            out.onIslandAccent = genLight?.onPrimary ?? lightRef.onPrimary;
            out.islandStop = genLight?.error ?? lightRef.error;
            out.onIslandStop = genLight?.onError ?? lightRef.onError;
        }
        // The heavy scrim (power actions): the scheme's surface at the token's alpha.
        const heavy = Qt.color(ref.scrimHeavy), base = Qt.color(out.surfaceContainer);
        out.scrimHeavy = Qt.rgba(base.r, base.g, base.b, heavy.a);
        return out;
    }

    property var _from: ({})
    property var _to: ({})
    property bool _ready: false

    roles: {
        const t = progress.value, from = _from, to = _to;
        if (t >= 1)
            return to;
        const out = {};
        for (const k of Object.keys(to)) {
            const a = Qt.color(from[k] ?? to[k]), b = Qt.color(to[k]);
            out[k] = Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
        }
        return out;
    }

    on_TargetChanged: {
        if (!_ready)
            return;
        _from = roles;          // whatever is on screen now, even mid-crossfade
        _to = _target;
        progress.snap(0);
        progress.target = 1;
    }

    Component.onCompleted: {
        _to = _target;
        _from = _target;
        progress.snap(1);
        _ready = true;
    }

    property Spring _progress: Spring {
        id: progress
        spec: Motion.effectsSlow
    }

    property SystemClock _clock: SystemClock {
        id: clock
        precision: SystemClock.Minutes
        enabled: Config.options.look.theme === "auto"
    }
}
