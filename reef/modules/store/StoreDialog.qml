import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components

// A question before something is done (StoreApp): a mod says what it adds and may do, rating says
// that it's public. Cancel has the focus. The same card over a scrim as photos/NameDialog.
Item {
    id: root

    anchors.fill: parent
    visible: open || fade.value > 0.01
    z: 40

    // { icon, tint, title, note, lines: [{ icon, text, marked }], accept }, or null
    property var ask: null
    signal answered(bool yes)
    readonly property bool open: ask !== null
    property var shown: null         // stays while the card fades out
    property Item before: null       // had the focus, and gets it back
    onAskChanged: {
        if (!ask) {
            before?.forceActiveFocus();
            before = null;
            return;
        }
        if (!cancel.activeFocus && !accept.activeFocus)
            before = root.Window.activeFocusItem;
        const another = ask.title !== shown?.title || !(cancel.activeFocus || accept.activeFocus);
        shown = ask;
        if (another)
            Qt.callLater(cancel.forceActiveFocus);
    }

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.open ? 1 : 0
    }
    Spring {
        id: rise
        spec: Motion.spatialDefault
        target: root.open ? 1 : 0
    }

    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: fade.value
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.answered(false)
        }
    }
    FocusScope {
        width: Math.min(Tokens.storeDialogWidth, root.width - Tokens.space6 * 2)
        height: column.implicitHeight + Tokens.space6 * 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.height - height) / 2 + (1 - rise.value) * Tokens.space6
        opacity: fade.value
        Accessible.role: Accessible.Dialog
        Accessible.name: title.text
        Keys.onEscapePressed: root.answered(false)

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            offset.x: Colors.shadowDialog.x
            offset.y: Colors.shadowDialog.y
            blur: Colors.shadowDialog.blur
            color: Colors.shadowDialog.color
        }
        Rectangle {
            id: card
            anchors.fill: parent
            radius: Tokens.radiusXl
            color: Colors.surfaceContainerHigh
            MouseArea {
                anchors.fill: parent
            }
        }
        Column {
            id: column
            x: Tokens.space6
            y: Tokens.space6
            width: parent.width - Tokens.space6 * 2
            spacing: Tokens.space4
            Row {
                width: parent.width
                spacing: Tokens.space3_5
                Rectangle {
                    id: badge
                    width: Tokens.space12
                    height: width
                    radius: Tokens.pill(height)
                    color: root.shown?.tint === "primary" ? Colors.primaryContainer : Colors.tertiaryContainer
                    Icon {
                        anchors.centerIn: parent
                        name: root.shown?.icon ?? ""
                        size: Tokens.iconLg
                        color: root.shown?.tint === "primary" ? Colors.on.primaryContainer : Colors.on.tertiaryContainer
                    }
                }
                Column {
                    width: parent.width - badge.width - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        id: title
                        width: parent.width
                        wrapMode: Text.Wrap
                        style: "dialogTitle"
                        text: root.shown?.title ?? ""
                        Accessible.role: Accessible.Heading
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        text: root.shown?.note ?? ""
                    }
                }
            }
            Repeater {
                model: root.shown?.lines ?? []
                Row {
                    id: line
                    required property var modelData
                    width: column.width
                    spacing: Tokens.space3
                    Icon {
                        id: mark
                        name: line.modelData.icon
                        size: Tokens.iconMd
                        color: line.modelData.marked ? Colors.tertiary : Colors.on.surfaceVariant
                    }
                    StyledText {
                        width: parent.width - mark.width - parent.spacing
                        wrapMode: Text.Wrap
                        style: "bodyMd"
                        text: line.modelData.text
                    }
                }
            }
            Row {
                anchors.right: parent.right
                spacing: Tokens.space2
                ToneButton {
                    id: cancel
                    text: I18n.tr("Cancel")
                    neutralColor: Colors.surfaceContainerHighest
                    KeyNavigation.tab: accept
                    KeyNavigation.backtab: accept
                    onClicked: root.answered(false)
                }
                ToneButton {
                    id: accept
                    text: root.shown?.accept ?? ""
                    tone: "accent"
                    KeyNavigation.tab: cancel
                    KeyNavigation.backtab: cancel
                    onClicked: root.answered(true)
                }
            }
        }
    }
}
