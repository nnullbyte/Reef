import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.components

// One home widget on the desktop, with its edit-mode chrome (screens/EditMode): a dashed
// primary outline edit-outline-gap outside its shape, a remove badge on the outline's
// top-left, and a slight wiggle (off with Reduce motion or home.wiggle). While editing,
// drag it anywhere: it follows the pointer, a tinted outline shows the home-grid cell it
// will land in, and when let go it springs there (spatial-default) and is saved. A click
// (or Enter) selects it: its outline turns solid and edit mode's Widget card sets its size
// and options. Its size is a footprint of whole widget cells (Home.footprint), the same for
// every kind of its shape: the drawing is scaled to fit it and given the rest of the room
// (Home.scaleOf; music, lyrics and the visualizer lay out per size instead), and it springs
// between sizes; widgets also read `size` to show more or less.
Item {
    id: root

    required property string widgetId
    required property var entry          // { id, kind, x, y }
    required property string screenName
    required property int index
    property bool editing: false
    property real wigglePhase: 0
    property real wiggleAmount: 0        // 0..1, eases in and out with edit mode
    // Bounds the widget is kept inside (the free desktop, not pushed by the panel).
    property real boundsWidth: 0
    property real boundsHeight: 0
    // Where the desktop window sits on its screen and the screen's size: a clock "Behind the
    // subject" (any widget; the clock by default) draws the wallpaper's subject (Depth.cutout) over itself, in line with the
    // wallpaper (filled and cropped the same way). Not while editing or moving.
    property point screenOffset: Qt.point(0, 0)
    property size screenSize: Qt.size(0, 0)
    readonly property bool wantsDepth: options?.depth === true
    onWantsDepthChanged: Depth.users += wantsDepth ? 1 : -1
    Component.onCompleted: if (wantsDepth) Depth.users++
    Component.onDestruction: if (wantsDepth) Depth.users--

    readonly property Item content: loader.item
    readonly property string size: entry?.size ?? "medium"
    readonly property var options: Home.optionsOf(entry)
    readonly property bool selected: editing && Home.selectedScreen === screenName && Home.selectedId === widgetId
    readonly property string kind: entry?.kind ?? ""
    readonly property bool layoutKind: Home.layoutKinds.includes(kind)
    readonly property bool fillKind: Home.fillKinds.includes(kind)
    readonly property bool freeKind: Home.freeKinds.includes(kind)
    // While the corner handle is dragged, the size under the pointer (home-grid steps).
    readonly property bool resizing: resizeDrag.active
    property real _rw: 0
    property real _rh: 0
    readonly property var footprint: resizing ? { width: _rw, height: _rh } : Home.footprintOf(entry)
    // The footprint springs between sizes; the drawing's scale follows it.
    Spring {
        id: fw
        spec: Motion.spatialDefault
        target: root.footprint.width
    }
    Spring {
        id: fh
        spec: Motion.spatialDefault
        target: root.footprint.height
    }
    // A mod's widget is designed at its own implicit size.
    readonly property var modPiece: Mods.widgets[kind] ?? null
    readonly property real factor: layoutKind || fillKind ? 1
        : modPiece ? Math.min(fw.value / (content?.implicitWidth || fw.value), fh.value / (content?.implicitHeight || fh.value))
        : Home.fitScale(kind, fw.value, fh.value)
    readonly property real outlineRadius: (content?.outlineRadius ?? Tokens.radiusXl) * factor
    readonly property bool dragging: drag.active
    // Just added from the edit island: it rides on the pointer (centered on it) until a click
    // puts it down (Desktop.qml calls putDown()).
    property bool carried: false
    property point carryAt: Qt.point(0, 0)
    readonly property bool moving: dragging || carried
    function putDown() {
        const fx = freeX, fy = freeY;
        px.restartFrom(fx);
        py.restartFrom(fy);
        Home.move(screenName, widgetId, snapX(fx), snapY(fy));
    }

    implicitWidth: layoutKind ? (content?.implicitWidth ?? 0) : resizing ? _rw : fw.value
    implicitHeight: layoutKind ? (content?.implicitHeight ?? 0) : resizing ? _rh : fh.value
    width: implicitWidth
    height: implicitHeight

    activeFocusOnTab: editing
    Accessible.role: Accessible.Button
    Accessible.name: (Home.labels[entry?.kind] ?? I18n.tr("Widget")) + ", " + (Home.sizeLabels[size] ?? "")
    Keys.onReturnPressed: if (editing) Home.select(screenName, widgetId)
    Keys.onSpacePressed: if (editing) Home.select(screenName, widgetId)
    Keys.onDeletePressed: if (editing) Home.remove(screenName, widgetId)
    // Shift+arrows resize a free widget a home-grid step at a time.
    Keys.onPressed: event => {
        if (!editing || !freeKind || !(event.modifiers & Qt.ShiftModifier))
            return;
        const g = Tokens.homeGrid, dw = event.key === Qt.Key_Right ? g : event.key === Qt.Key_Left ? -g : 0, dh = event.key === Qt.Key_Down ? g : event.key === Qt.Key_Up ? -g : 0;
        if (dw === 0 && dh === 0)
            return;
        Home.resize(screenName, widgetId, Math.min(boundsWidth - x, width + dw), Math.min(boundsHeight - y, height + dh));
        Sounds.tick();
        event.accepted = true;
    }

    // Kept inside the free desktop; every widget snaps to the same home-grid, and since every
    // footprint is whole home-grid steps, all their edges land on it (the last cell may be
    // short so a widget can still reach the edge).
    function clampX(v) { return Math.max(0, Math.min(boundsWidth - width, v)); }
    function clampY(v) { return Math.max(0, Math.min(boundsHeight - height, v)); }
    function snapX(v) { return clampX(Math.round(v / Tokens.homeGrid) * Tokens.homeGrid); }
    function snapY(v) { return clampY(Math.round(v / Tokens.homeGrid) * Tokens.homeGrid); }

    // Where the pointer has it, and the cell it would land in.
    // The drag's offset, kept here: DragHandler resets activeTranslation as it lets go,
    // before onActiveChanged runs.
    property real dx: 0
    property real dy: 0
    readonly property real freeX: carried ? clampX(carryAt.x - width / 2) : clampX((entry?.x ?? 0) + dx)
    readonly property real freeY: carried ? clampY(carryAt.y - height / 2) : clampY((entry?.y ?? 0) + dy)
    readonly property real landX: snapX(freeX)
    readonly property real landY: snapY(freeY)

    // Saved places snap to the grid too (layouts saved before the widget grid land on it).
    Spring { id: px; spec: Motion.spatialDefault; target: root.snapX(root.entry?.x ?? 0) }
    Spring { id: py; spec: Motion.spatialDefault; target: root.snapY(root.entry?.y ?? 0) }
    // Carried, it follows the pointer with the spatial spring so it swings in from where it
    // was added; dragged, it sticks to the pointer.
    Spring { id: cx; spec: Motion.spatialDefault; target: root.freeX }
    Spring { id: cy; spec: Motion.spatialDefault; target: root.freeY }
    onCarriedChanged: if (carried) { cx.restartFrom(px.value); cy.restartFrom(py.value); }
    x: dragging ? freeX : carried ? cx.value : px.value
    y: dragging ? freeY : carried ? cy.value : py.value
    z: moving ? 1 : 0
    rotation: moving ? 0 : Tokens.editWiggle * wiggleAmount * Math.sin(wigglePhase * 2 * Math.PI + index * 1.7)
    scale: moving && !Motion.reduceMotion ? 1.02 : 1

    Loader {
        id: loader
        transformOrigin: Item.TopLeft
        scale: root.factor
        source: Home.files[root.entry?.kind] ?? ""
        // A mod's needs its ModContext from the start.
        Component.onCompleted: if (root.modPiece) setSource(root.modPiece.url, { mod: root.modPiece.mod })
        onStatusChanged: if (status === Loader.Error && root.modPiece) Mods.fail(root.modPiece.mod.modId, sourceComponent?.errorString() ?? "")
        // Drawn upright into a texture while it wiggles: a rotated clip needs a stencil
        // buffer, which the windows don't have (shell.qml).
        layer.enabled: root.rotation !== 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * scale * Screen.devicePixelRatio), Math.ceil(height * scale * Screen.devicePixelRatio))
    }
    Item {
        id: depthLayer
        width: root.width
        height: root.height
        clip: true
        visible: opacity > 0.01
        opacity: depthFade.value
        Spring {
            id: depthFade
            spec: Motion.effectsDefault
            target: root.wantsDepth && Depth.cutout !== "" && !root.editing && !root.moving ? 1 : 0
        }
        Image {
            x: -root.x - root.screenOffset.x
            y: -root.y - root.screenOffset.y
            width: root.screenSize.width
            height: root.screenSize.height
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width
            sourceSize.height: height
            source: root.wantsDepth && Depth.cutout !== "" && width > 0 ? "file://" + Depth.cutout : ""
        }
    }
    // Fills the footprint: the drawing gets the footprint over its scale.
    Binding {
        when: !root.layoutKind
        target: loader
        property: "width"
        value: fw.value / root.factor
    }
    Binding {
        when: !root.layoutKind
        target: loader
        property: "height"
        value: fh.value / root.factor
    }
    // Widgets don't take clicks while they're being arranged.
    Binding {
        when: loader.item !== null
        target: loader.item
        property: "interactive"
        value: !root.editing
    }
    Binding {
        when: loader.item !== null
        target: loader.item
        property: "options"
        value: root.options
    }
    Binding {
        when: loader.item !== null
        target: loader.item
        property: "size"
        value: root.size
    }
    // Widgets that save something of their own (a note's text) do it through this.
    Connections {
        target: loader.item
        ignoreUnknownSignals: true
        function onSaveOption(key, value) { Home.setOption(root.screenName, root.widgetId, key, value); }
    }

    // ── edit chrome ─────────────────────────────────────────────
    // While dragging: the cell it will land in, tinted primary with a dashed edge.
    Rectangle {
        x: root.landX - root.x
        y: root.landY - root.y
        width: root.width
        height: root.height
        z: -1
        visible: root.moving
        radius: Math.min(root.outlineRadius, width / 2, height / 2)
        color: Qt.alpha(Colors.primary, Tokens.dropTargetOpacity)
        border.width: Tokens.editOutline
        border.color: Qt.alpha(Colors.primary, Tokens.homeGridDotsOpacity)
    }

    Spring {
        id: chrome
        spec: Motion.effectsDefault
        target: root.editing ? 1 : 0
    }

    readonly property real _gap: Tokens.editOutlineGap
    // The outline and the remove badge exist only while they show (edit mode).
    Loader {
        x: -root._gap
        y: -root._gap
        width: root.width + root._gap * 2
        height: root.height + root._gap * 2
        opacity: chrome.value
        visible: opacity > 0.01
        active: visible
        sourceComponent: outline
    }
    Component {
        id: outline
        Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: "transparent"
                strokeColor: Colors.primary
                strokeWidth: root.selected ? Tokens.editOutlineSelected : Tokens.editOutline
                strokeStyle: root.selected ? ShapePath.SolidLine : ShapePath.DashLine
                dashPattern: [Tokens.editDash / Tokens.editOutline, Tokens.editDash / Tokens.editOutline]
                PathRectangle {
                    x: Tokens.editOutline / 2
                    y: Tokens.editOutline / 2
                    width: root.width + root._gap * 2 - Tokens.editOutline
                    height: root.height + root._gap * 2 - Tokens.editOutline
                    radius: Math.min(root.outlineRadius + root._gap, Math.min(width, height) / 2)
                }
            }
        }
    }

    // Resizing (freeKinds): a handle on the outline's bottom-right corner. It snaps the size to
    // home-grid steps under the pointer and saves it when let go.
    Rectangle {
        id: resizeHandle
        visible: root.freeKind && root.editing
        opacity: chrome.value
        z: 2
        x: root.width + root._gap - width / 2
        y: root.height + root._gap - height / 2
        width: Tokens.editBadge
        height: width
        radius: Tokens.pill(width)
        color: Colors.primary
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Resize %1", Home.labels[root.kind] ?? I18n.tr("widget"))
        Icon {
            anchors.centerIn: parent
            name: "open_in_full"
            size: Tokens.iconSm
            color: Colors.on.primary
            rotation: 90
        }
        HoverHandler {
            cursorShape: Qt.SizeFDiagCursor
        }
        DragHandler {
            id: resizeDrag
            target: null
            property real w0: 0
            property real h0: 0
            onActiveChanged: {
                if (active) {
                    w0 = root.width;
                    h0 = root.height;
                    root._rw = w0;
                    root._rh = h0;
                    return;
                }
                fw.restartFrom(root._rw);
                fh.restartFrom(root._rh);
                Home.resize(root.screenName, root.widgetId, root._rw, root._rh);
            }
            onActiveTranslationChanged: {
                if (!active || !root.parent)
                    return;
                const now = root.parent.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y);
                const start = root.parent.mapFromItem(null, centroid.scenePressPosition.x, centroid.scenePressPosition.y);
                const g = Tokens.homeGrid;
                const w = Math.max(Home.minFree, Math.min(root.boundsWidth - root.x, Math.round((w0 + now.x - start.x) / g) * g));
                const h = Math.max(Home.minFree, Math.min(root.boundsHeight - root.y, Math.round((h0 + now.y - start.y) / g) * g));
                if (w !== root._rw || h !== root._rh)
                    Sounds.tick();
                root._rw = w;
                root._rh = h;
            }
        }
    }

    // Moving: the whole widget is the handle while editing.
    DragHandler {
        id: drag
        enabled: root.editing
        target: null
        cursorShape: Qt.ClosedHandCursor
        // In the layer's own units: in edit mode the desktop is scaled down beside the
        // panel, so the offset is measured there and the widget stays under the pointer.
        onActiveTranslationChanged: {
            if (active && root.parent) {
                const now = root.parent.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y);
                const start = root.parent.mapFromItem(null, centroid.scenePressPosition.x, centroid.scenePressPosition.y);
                root.dx = now.x - start.x;
                root.dy = now.y - start.y;
            }
        }
        onActiveChanged: {
            if (active) {
                root.dx = 0;
                root.dy = 0;
                return;
            }
            // Spring from where it was let go into its cell.
            const fx = root.freeX, fy = root.freeY;
            px.restartFrom(fx);
            py.restartFrom(fy);
            Home.move(root.screenName, root.widgetId, root.snapX(fx), root.snapY(fy));
            root.dx = 0;
            root.dy = 0;
        }
    }
    HoverHandler {
        enabled: root.editing
        cursorShape: Qt.OpenHandCursor
    }
    // A click (not a drag) selects it for the Widget card.
    TapHandler {
        enabled: root.editing
        onTapped: Home.select(root.screenName, root.widgetId)
    }
    // Out of edit mode a click opens what the widget is about (Home.activate), and a
    // right-click (or the Menu key) its menu: size, Customize, Remove (Desktop.widgetMenu, ContextMenus).
    readonly property bool activatable: !editing && Home.activatable.includes(entry?.kind ?? "")
    signal menuRequested(point at)
    TapHandler {
        enabled: root.activatable
        onTapped: Home.activate(root.entry)
    }
    HoverHandler {
        enabled: root.activatable
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        enabled: !root.editing
        acceptedButtons: Qt.RightButton
        onTapped: eventPoint => root.menuRequested(eventPoint.scenePosition)
    }
    Keys.onMenuPressed: if (!editing) menuRequested(mapToItem(null, width / 2, height / 2))

    // Remove badge
    Loader {
        x: -root._gap - Tokens.editBadge / 2 + Tokens.editOutline
        y: x
        width: Tokens.editBadge
        height: Tokens.editBadge
        opacity: chrome.value
        scale: 0.6 + 0.4 * chrome.value
        visible: opacity > 0.01
        active: visible
        enabled: root.editing
        sourceComponent: badge
    }
    Component {
        id: badge
        Item {
            activeFocusOnTab: root.editing
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Remove %1", Home.labels[root.entry?.kind] ?? I18n.tr("widget"))
            Keys.onReturnPressed: Home.remove(root.screenName, root.widgetId)
            Keys.onSpacePressed: Home.remove(root.screenName, root.widgetId)

            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(width)
                color: badgeMouse.containsMouse ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
                border.width: Tokens.editOutline
                border.color: Colors.primary
            }
            Icon {
                anchors.centerIn: parent
                name: "remove"
                size: Tokens.editBadgeIcon
                color: Colors.primary
            }
            MouseArea {
                id: badgeMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Home.remove(root.screenName, root.widgetId)
            }
        }
    }
}
