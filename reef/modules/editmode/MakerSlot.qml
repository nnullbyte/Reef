import QtQuick
import qs.theme
import qs.services
import qs.components

// Where the widget being made shows (screens/Maker): a dashed outline around its place on the
// desktop, and in it the version running, at the size chosen, scaled as the desktop will.
Item {
    id: root

    readonly property var piece: Mods.widgets[Mods.previewId] ?? null
    readonly property var footprint: Home.footprint(Mods.previewId, Maker.size)
    // What the desktop's outline follows (HomeWidget).
    readonly property real factor: Math.min(width / (face.item?.implicitWidth || width), height / (face.item?.implicitHeight || height))
    readonly property real corner: (face.item?.outlineRadius ?? Tokens.radius2xl) * (face.item ? factor : 1)

    width: fw.value
    height: fh.value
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

    onPieceChanged: load()
    Component.onCompleted: load()
    function load() {
        if (piece)
            face.setSource(piece.url, { mod: piece.mod });
        else
            face.source = "";
    }

    Rectangle {
        anchors.fill: parent
        visible: face.item === null
        radius: root.corner
        color: Colors.surfaceContainer
        opacity: Tokens.disabledOpacity
    }
    Icon {
        anchors.centerIn: parent
        visible: face.item === null
        name: Maker.busy ? "auto_awesome" : "widgets"
        filled: Maker.busy
        size: Tokens.settingsOptionGlyph
        color: Maker.busy ? Colors.primary : Colors.on.surfaceVariant
    }
    Loader {
        id: face
        transformOrigin: Item.TopLeft
        scale: root.factor
        width: root.width / root.factor
        height: root.height / root.factor
        Binding {
            target: face.item
            when: face.item !== null
            property: "size"
            value: Maker.size
        }
        Binding {
            target: face.item
            when: face.item !== null
            property: "options"
            value: Home.optionsOf({ kind: Mods.previewId })
        }
    }
    BarEditor.DashedRect {
        anchors.fill: parent
        anchors.margins: -Tokens.editOutlineGap
        corner: root.corner + Tokens.editOutlineGap
        solid: face.item !== null
    }
}
