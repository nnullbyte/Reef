import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Photos → Edit (SURFACES.md → Photos): the picture with its changes previewed, and the
// crop rectangle over it (corner handles, drag inside to move it, a rule-of-thirds grid
// while dragging). Under it: Rotate (90°), Flip, the crop's shape (Free, Original, Square,
// 16:9, 4:3, 3:2, the screen's), Straighten (±45°), Reset, then Cancel, Save a copy and
// Save over (the default one filled; Settings → Apps → Photos). Nothing touches the
// original until a save; Save over puts a copy of it in the trash first.
// The same steps, in the same order, run in ffmpeg (scripts/photos.py edit): rotate by
// quarter turns, flip, straighten (same size, corners left empty), crop.
Item {
    id: root

    required property var file
    signal finished(string saved)

    property int turns: 0
    property bool flip: false
    property real angle: 0
    property var crop: [0, 0, 1, 1]              // of the turned canvas, 0..1
    property var ratio: null                     // null: free
    property string ratioName: "free"
    property bool busy: false
    property bool dragging: false

    readonly property real iw: file?.w || pic.implicitWidth || 1
    readonly property real ih: file?.h || pic.implicitHeight || 1
    readonly property real cw: turns % 2 ? ih : iw      // the canvas after quarter turns
    readonly property real ch: turns % 2 ? iw : ih

    function cancel() {
        if (!busy)
            finished("");
    }
    function reset() {
        turns = 0;
        flip = false;
        angle = 0;
        ratio = null;
        ratioName = "free";
        crop = [0, 0, 1, 1];
    }
    function save(over) {
        if (busy)
            return;
        busy = true;
        Photos.edit(file.path, { turns: turns, flip: flip, angle: angle, crop: crop }, over, saved => {
            busy = false;
            if (saved !== "")
                finished(saved);
        });
    }
    // The largest centered crop of that shape (portrait canvases get it turned).
    function setRatio(name, r) {
        ratioName = name;
        if (r && ch > cw && r > 1 && name !== "original")
            r = 1 / r;
        ratio = r;
        if (!r) {
            crop = [0, 0, 1, 1];
            return;
        }
        let w = cw, h = cw / r;
        if (h > ch) {
            h = ch;
            w = ch * r;
        }
        crop = [(1 - w / cw) / 2, (1 - h / ch) / 2, w / cw, h / ch];
    }
    onTurnsChanged: setRatio(ratioName, ratioName === "original" ? cw / ch : ratio ? (ratio < 1 ? 1 / ratio : ratio) : null)

    Keys.onEscapePressed: cancel()
    Keys.onReturnPressed: save(!Config.options.photos.editCopy)

    Rectangle {
        anchors.fill: parent
        color: Colors.surfaceContainerLowest
        MouseArea {
            anchors.fill: parent        // nothing reaches the viewer under it
        }
    }

    // ── the picture ──
    Item {
        id: area
        anchors.top: parent.top
        anchors.topMargin: Tokens.space6
        anchors.bottom: controls.top
        anchors.bottomMargin: Tokens.space4
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Tokens.space6
        anchors.rightMargin: Tokens.space6

        readonly property real s: Math.min(width / root.cw, height / root.ch)

        Item {
            id: canvas
            anchors.centerIn: parent
            width: root.cw * area.s
            height: root.ch * area.s
            clip: true

            Image {
                id: pic
                anchors.centerIn: parent
                width: root.iw * area.s
                height: root.ih * area.s
                source: root.file ? "file://" + root.file.path : ""
                // Fixed, so a resize doesn't reload it (and blank it meanwhile).
                sourceSize: Qt.size(Math.min(root.iw, 2560), Math.min(root.ih, 2560))
                fillMode: Image.PreserveAspectFit
                autoTransform: true
                asynchronous: true
                cache: false
                smooth: true
                transform: [
                    Rotation {
                        origin.x: pic.width / 2
                        origin.y: pic.height / 2
                        angle: root.turns * 90
                    },
                    Scale {
                        origin.x: pic.width / 2
                        origin.y: pic.height / 2
                        xScale: root.flip ? -1 : 1
                    },
                    Rotation {
                        origin.x: pic.width / 2
                        origin.y: pic.height / 2
                        angle: root.angle
                    }
                ]
            }

            // Outside the crop, dimmed.
            Rectangle {
                x: 0
                y: 0
                width: parent.width
                height: cropBox.y
                color: Colors.scrim
            }
            Rectangle {
                y: cropBox.y + cropBox.height
                width: parent.width
                height: parent.height - y
                color: Colors.scrim
            }
            Rectangle {
                y: cropBox.y
                width: cropBox.x
                height: cropBox.height
                color: Colors.scrim
            }
            Rectangle {
                x: cropBox.x + cropBox.width
                y: cropBox.y
                width: parent.width - x
                height: cropBox.height
                color: Colors.scrim
            }

            Item {
                id: cropBox
                x: root.crop[0] * canvas.width
                y: root.crop[1] * canvas.height
                width: root.crop[2] * canvas.width
                height: root.crop[3] * canvas.height

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 2
                    border.color: Colors.on.island
                }
                // Rule of thirds while dragging
                Repeater {
                    model: root.dragging ? 4 : 0
                    Rectangle {
                        required property int index
                        readonly property bool vertical: index < 2
                        x: vertical ? cropBox.width * (index + 1) / 3 : 0
                        y: vertical ? 0 : cropBox.height * (index - 1) / 3
                        width: vertical ? 1 : cropBox.width
                        height: vertical ? cropBox.height : 1
                        color: Qt.alpha(Colors.on.island, 0.6)
                    }
                }
                // Move
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    property point start
                    property var from
                    onPressed: mouse => {
                        start = mapToItem(canvas, mouse.x, mouse.y);
                        from = root.crop.slice();
                        root.dragging = true;
                    }
                    onPositionChanged: mouse => {
                        const p = mapToItem(canvas, mouse.x, mouse.y);
                        const dx = (p.x - start.x) / canvas.width, dy = (p.y - start.y) / canvas.height;
                        root.crop = [Math.max(0, Math.min(1 - from[2], from[0] + dx)), Math.max(0, Math.min(1 - from[3], from[1] + dy)), from[2], from[3]];
                    }
                    onReleased: root.dragging = false
                }
                // Corners: 0 top-left, 1 top-right, 2 bottom-left, 3 bottom-right
                Repeater {
                    model: 4
                    Rectangle {
                        id: handle
                        required property int index
                        readonly property bool atRight: index % 2 === 1
                        readonly property bool atBottom: index > 1
                        x: (atRight ? cropBox.width : 0) - width / 2
                        y: (atBottom ? cropBox.height : 0) - height / 2
                        width: Tokens.photosCropHandle
                        height: width
                        radius: Tokens.pill(width)
                        color: Colors.on.island
                        border.width: 2
                        border.color: Colors.island
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Grip
                        Accessible.name: atBottom ? (atRight ? I18n.tr("Bottom right corner of the crop") : I18n.tr("Bottom left corner of the crop")) : (atRight ? I18n.tr("Top right corner of the crop") : I18n.tr("Top left corner of the crop"))
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -Tokens.space2
                            cursorShape: handle.atRight === handle.atBottom ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                            onPressed: root.dragging = true
                            onReleased: root.dragging = false
                            onPositionChanged: mouse => {
                                const p = mapToItem(canvas, mouse.x, mouse.y);
                                root.dragCorner(handle.atRight, handle.atBottom, p.x / canvas.width, p.y / canvas.height);
                            }
                        }
                    }
                }
            }
        }
    }

    // Moves one corner to (nx, ny), the opposite one staying put; keeps the shape when fixed.
    function dragCorner(right, bottom, nx, ny) {
        const [x, y, w, h] = crop;
        const ax = right ? x : x + w, ay = bottom ? y : y + h;        // the fixed corner
        const min = 0.05;
        let px = Math.max(0, Math.min(1, nx)), py = Math.max(0, Math.min(1, ny));
        let nw = Math.max(min, right ? px - ax : ax - px), nh = Math.max(min, bottom ? py - ay : ay - py);
        if (ratio) {
            // In pixels the crop keeps `ratio`; follow whichever side moved more.
            const rN = ratio * ch / cw;                 // the ratio in normalized units
            if (nw / nh > rN)
                nw = nh * rN;
            else
                nh = nw / rN;
            const maxW = right ? 1 - ax : ax, maxH = bottom ? 1 - ay : ay;
            if (nw > maxW) {
                nw = maxW;
                nh = nw / rN;
            }
            if (nh > maxH) {
                nh = maxH;
                nw = nh * rN;
            }
        } else {
            nw = Math.min(nw, right ? 1 - ax : ax);
            nh = Math.min(nh, bottom ? 1 - ay : ay);
        }
        crop = [right ? ax : ax - nw, bottom ? ay : ay - nh, nw, nh];
    }

    // ── controls ──
    Rectangle {
        id: controls
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space4
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Tokens.space4 * 2, controlColumn.implicitWidth + Tokens.space4 * 2)
        height: controlColumn.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Column {
            id: controlColumn
            x: Tokens.space4
            y: Tokens.space3
            width: parent.width - Tokens.space4 * 2
            spacing: Tokens.space3

            Flow {
                width: parent.width
                spacing: Tokens.space2
                ToneButton {
                    icon: "rotate_right"
                    label: I18n.tr("Rotate 90°")
                    onClicked: root.turns = (root.turns + 1) % 4
                }
                ToneButton {
                    icon: "flip"
                    label: I18n.tr("Flip")
                    tone: root.flip ? "primary" : "neutral"
                    onClicked: root.flip = !root.flip
                }
                Repeater {
                    model: [
                        { id: "free", label: I18n.tr("Free"), r: 0 },
                        { id: "original", label: I18n.tr("Original"), r: -1 },
                        { id: "square", label: I18n.tr("Square"), r: 1 },
                        { id: "16:9", label: "16:9", r: 16 / 9 },
                        { id: "4:3", label: "4:3", r: 4 / 3 },
                        { id: "3:2", label: "3:2", r: 3 / 2 },
                        { id: "screen", label: I18n.tr("Screen"), r: -2 }
                    ]
                    ToneButton {
                        required property var modelData
                        text: modelData.label
                        tone: root.ratioName === modelData.id ? "primary" : "neutral"
                        Accessible.name: I18n.tr("Crop: %1", modelData.label)
                        onClicked: {
                            const scr = QsWindow.window?.screen ?? Quickshell.screens[0];
                            const r = modelData.r === 0 ? null : modelData.r === -1 ? root.cw / root.ch : modelData.r === -2 ? scr.width / scr.height : modelData.r;
                            root.setRatio(modelData.id, r);
                        }
                    }
                }
                ToneButton {
                    icon: "restart_alt"
                    label: I18n.tr("Reset")
                    onClicked: root.reset()
                }
            }
            SliderRow {
                width: parent.width
                text: I18n.tr("Straighten")
                icon: "straighten"
                from: -45
                to: 45
                stepSize: 0.5
                value: root.angle
                format: v => (v > 0 ? "+" : "") + v.toFixed(1) + "°"
                onMoved: v => root.angle = v
            }
            Row {
                anchors.right: parent.right
                spacing: Tokens.space2
                StyledText {
                    visible: root.busy
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Saving…")
                }
                ToneButton {
                    text: I18n.tr("Cancel")
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: root.cancel()
                }
                ToneButton {
                    text: I18n.tr("Save over")
                    tone: Config.options.photos.editCopy ? "neutral" : "accent"
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: root.save(true)
                }
                ToneButton {
                    text: I18n.tr("Save a copy")
                    tone: Config.options.photos.editCopy ? "accent" : "neutral"
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: root.save(false)
                }
            }
        }
    }

    Component.onCompleted: forceActiveFocus()
}
