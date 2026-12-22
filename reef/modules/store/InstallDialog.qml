import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components

// What a mod adds and may do, before it's installed, and again when an update may do more
// (Store.asking). Cancel has the focus. The same card over a scrim as photos/NameDialog.
Item {
    id: root

    anchors.fill: parent
    visible: open || fade.value > 0.01
    z: 40

    readonly property bool open: Store.asking.length > 0
    readonly property bool update: item !== null && Store.installed[item.id] !== undefined
    property var item: null          // stays while the card fades out
    property Item before: null       // had the focus, and gets it back
    Connections {
        target: Store
        function onAskingChanged() {
            if (Store.asking.length === 0) {
                root.before?.forceActiveFocus();
                return;
            }
            if (!cancel.activeFocus && !accept.activeFocus)
                root.before = root.Window.activeFocusItem;
            root.item = Store.byId(Store.asking[0]);
            Qt.callLater(cancel.forceActiveFocus);
        }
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
            onClicked: Store.answer(false)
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
        Keys.onEscapePressed: Store.answer(false)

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
                    color: Colors.tertiaryContainer
                    Icon {
                        anchors.centerIn: parent
                        name: root.item?.icon ?? "extension"
                        size: Tokens.iconLg
                        color: Colors.on.tertiaryContainer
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
                        text: root.update ? I18n.tr("Update %1?", root.item?.name ?? "") : I18n.tr("Install %1?", root.item?.name ?? "")
                        Accessible.role: Accessible.Heading
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        text: [root.item?.version, root.item?.author, I18n.tr("signed by the Store")].join(" · ")
                    }
                }
            }
            Repeater {
                model: !root.item ? [] : [{ icon: "widgets", text: I18n.tr("Adds %1", Mods.adds(root.item)) }].concat(Mods.permissions(root.item))
                Row {
                    id: line
                    required property var modelData
                    readonly property bool added: root.update && Store.newPermissions(root.item.id).some(p => p.text === modelData.text)
                    width: column.width
                    spacing: Tokens.space3
                    Icon {
                        id: mark
                        name: line.modelData.icon
                        size: Tokens.iconMd
                        color: line.added ? Colors.tertiary : Colors.on.surfaceVariant
                    }
                    StyledText {
                        width: parent.width - mark.width - parent.spacing
                        wrapMode: Text.Wrap
                        style: "bodyMd"
                        text: line.added ? I18n.tr("New: %1", line.modelData.text) : line.modelData.text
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
                    onClicked: Store.answer(false)
                }
                ToneButton {
                    id: accept
                    text: root.update ? I18n.tr("Update") : I18n.tr("Install")
                    tone: "accent"
                    KeyNavigation.tab: cancel
                    KeyNavigation.backtab: cancel
                    onClicked: Store.answer(true)
                }
            }
        }
    }
}
