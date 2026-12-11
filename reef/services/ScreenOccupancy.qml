pragma Singleton
import QtQuick
import Quickshell

// What's on each screen where the Island might rest (Island placement, "Move out of the way"):
// parts of the shell report the rects they take, in screen coordinates, and the Island keeps
// clear of them. Each reporter owns one source per screen and replaces its whole list.
//   ScreenOccupancy.set("DP-1", "widgets", [{ x, y, w, h }, …])   ([] or clear() to forget)
// Top bars aren't here: they report their cays' spans to IslandState (topSpans), since the
// Island may sit in their line.
Singleton {
    id: root

    // { screen: { source: [rects] } }
    property var rects: ({})

    function set(screen, source, list) {
        if (!screen)
            return;
        const clean = (list ?? []).filter(r => r && r.w > 0 && r.h > 0).map(r => ({ x: Math.round(r.x), y: Math.round(r.y), w: Math.round(r.w), h: Math.round(r.h) }));
        const old = rects[screen]?.[source] ?? [];
        if (JSON.stringify(old) === JSON.stringify(clean))
            return;
        const all = Object.assign({}, rects);
        const mine = Object.assign({}, all[screen] ?? {});
        if (clean.length > 0)
            mine[source] = clean;
        else
            delete mine[source];
        all[screen] = mine;
        rects = all;
    }
    function clear(screen, source) {
        set(screen, source, []);
    }
    // Every rect on `screen`.
    function on(screen) {
        const mine = rects[screen] ?? {};
        let out = [];
        for (const k in mine)
            out = out.concat(mine[k]);
        return out;
    }
}
