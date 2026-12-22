import QtQuick
import qs.services

// A mod's cay (docs/SDK.md → ReefCay): the mod's face in one of the bar's own pills, which
// takes the click, the keyboard and the wheel for it.
MenuCay {
    id: root

    required property string cayId
    readonly property var piece: Mods.cays[cayId] ?? null
    label: face.item?.label || (piece?.label ?? "")
    onActivated: face.item?.activated()
    onScrolled: direction => face.item?.scrolled(direction)

    Loader {
        id: face
        Component.onCompleted: if (root.piece) setSource(root.piece.url, { mod: root.piece.mod })
        onStatusChanged: if (status === Loader.Error) Mods.fail(root.piece.mod.modId, sourceComponent?.errorString() ?? "")
        Binding {
            target: face.item
            when: face.item !== null
            property: "vertical"
            value: root.vertical
        }
        Binding {
            target: face.item
            when: face.item !== null
            property: "edge"
            value: root.edge
        }
    }
}
