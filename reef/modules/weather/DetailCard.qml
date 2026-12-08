import QtQuick
import qs.theme
import qs.components

// A detail on the Weather sky (SURFACES.md → Weather → Details): a GlassCard with its label,
// the value large (app-numeral) with an optional unit beside it, an optional drawing
// (the default slot: a compass, a meter, an arc, the moon), and a note at the bottom.
GlassCard {
    id: root

    property string value: ""
    property string unit: ""
    property string note: ""
    default property alias drawing: art.data
    // The drawing area is the whole card body; these say where the value ends and the note
    // starts, so a drawing can sit beside the value or between the two.
    readonly property real valueBottom: valueRow.height
    readonly property real noteTop: noteText.visible ? noteText.y - Tokens.space1 : art.height

    Accessible.role: Accessible.StaticText
    Accessible.name: `${label}: ${value}${unit !== "" ? " " + unit : ""}${note !== "" ? ". " + note : ""}`

    Item {
        anchors.fill: parent

        Row {
            id: valueRow
            spacing: Tokens.space1
            StyledText {
                id: valueText
                style: "appNumeral"
                color: root.ink
                text: root.value
            }
            StyledText {
                visible: root.unit !== ""
                anchors.baseline: valueText.baseline
                style: "bodyLg"
                color: root.ink
                text: root.unit
            }
        }
        Item {
            id: art
            anchors.fill: parent
        }
        StyledText {
            id: noteText
            visible: root.note !== ""
            anchors.bottom: parent.bottom
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            style: "bodyMd"
            color: root.ink
            text: root.note
        }
    }
}
