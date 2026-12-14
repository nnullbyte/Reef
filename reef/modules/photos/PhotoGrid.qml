import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Photos grid (apps/Photos): pictures grouped under date headers ("Today", "Yesterday",
// "Saturday 28 November", then months), each group in justified rows `rowHeight` tall
// (the zoom tool), space-1 apart. A ListView of rows, so only rows near the screen are made
// (and only their thumbnails asked for).
Item {
    id: root

    property var files: []
    property real rowHeight: Tokens.photosRow
    signal opened(var file, Item from)

    readonly property real gap: Tokens.space1
    readonly property real usable: list.width
    // [{ header, title, sub } | { items: [{ f, w }], h }]
    readonly property var rows: {
        const out = [];
        const W = usable;
        if (W <= 0)
            return out;
        let group = null, cur = [], sum = 0;
        const flush = last => {
            if (cur.length === 0)
                return;
            const n = cur.length;
            let h = (W - gap * (n - 1)) / sum;
            if (last && h > rowHeight * 1.2)
                h = rowHeight;                 // a group's last row isn't stretched
            out.push({ items: cur.map(c => ({ f: c.f, w: c.a * h })), h: h });
            cur = [];
            sum = 0;
        };
        for (const f of files) {
            const g = Photos.groupOf(f.date);
            if (!group || g.key !== group) {
                flush(true);
                group = g.key;
                out.push({ header: true, title: g.title, sub: g.sub });
            }
            const a = Math.max(0.4, Math.min(3, f.w > 0 && f.h > 0 ? f.w / f.h : 1.5));
            cur.push({ f: f, a: a });
            sum += a;
            if (sum * rowHeight + gap * (cur.length - 1) >= W)
                flush(false);
        }
        flush(true);
        return out;
    }
    // Flat, in the grid's order (the viewer's Left/Right).
    readonly property var ordered: files

    function positionAt(path) {
        const i = rows.findIndex(r => !r.header && r.items.some(x => x.f.path === path));
        if (i >= 0)
            list.positionViewAtIndex(i, ListView.Contain);
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding
        anchors.rightMargin: Tokens.appPagePadding
        bottomMargin: Tokens.appPagePadding
        clip: true
        spacing: root.gap
        cacheBuffer: root.rowHeight * 4
        boundsBehavior: Flickable.StopAtBounds
        model: root.rows
        reuseItems: false
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Pictures")

        delegate: Item {
            id: rowItem
            required property var modelData
            required property int index
            width: list.width
            height: modelData.header ? headerRow.implicitHeight + (index > 0 ? Tokens.space3 : 0) + Tokens.space1 : modelData.h

            Row {
                id: headerRow
                visible: rowItem.modelData.header === true
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space1
                spacing: Tokens.space2
                StyledText {
                    anchors.baseline: parent.children[1].baseline
                    style: "titleMdEmphasized"
                    text: rowItem.modelData.title ?? ""
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: rowItem.modelData.sub ?? ""
                }
            }
            Row {
                visible: !rowItem.modelData.header
                spacing: root.gap
                Repeater {
                    model: rowItem.modelData.header ? [] : rowItem.modelData.items
                    Thumb {
                        required property var modelData
                        file: modelData.f
                        width: modelData.w
                        height: rowItem.modelData.h
                        onOpened: from => root.opened(file, from)
                    }
                }
            }
        }
    }

    EmptyState {
        visible: root.files.length === 0 && Photos.loaded
        anchors.centerIn: parent
        icon: Photos.query !== "" ? "search_off" : "photo_library"
        tint: "primary"
        text: Photos.query !== "" ? I18n.tr("No pictures match") : I18n.tr("No pictures here")
    }
}
