import QtQuick
import QtQuick.Effects
import Quickshell
import qs.theme
import qs.services
import qs.components

// A name for an album (New album, Rename): a surface-container-high radius-xl card with
// shadow-dialog over a scrim on the content, one field, Cancel and the action.
//
//   dialog.ask("New album", "Create", "", name => …)
Item {
    id: root

    anchors.fill: parent
    visible: open || fade.value > 0.01
    z: 40

    property bool open: false
    property string title: ""
    property string actionText: ""
    property var done: null

    function ask(t, action, value, callback) {
        title = t;
        actionText = action;
        field.text = value;
        done = callback;
        open = true;
        fade.restartFrom(0);
        Qt.callLater(() => {
            field.forceActiveFocus();
            field.selectAll();
        });
    }
    function close() {
        open = false;
    }
    function accept() {
        const v = field.text.trim();
        if (v === "" || v.startsWith(".") || v.includes("/"))
            return;
        open = false;
        done?.(v);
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
            onClicked: root.close()
        }
    }
    Item {
        width: Math.min(Tokens.photosDialogWidth, root.width - Tokens.space6 * 2)
        height: column.implicitHeight + Tokens.space6 * 2
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.height - height) / 2 + (1 - rise.value) * Tokens.space6
        opacity: fade.value
        Accessible.role: Accessible.Dialog
        Accessible.name: root.title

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
            StyledText {
                style: "dialogTitle"
                text: root.title
                Accessible.role: Accessible.Heading
            }
            Rectangle {
                width: parent.width
                height: Tokens.settingsButtonHeight
                radius: Tokens.radiusMd
                color: Colors.surfaceContainerHighest
                border.width: field.activeFocus ? 2 : 0
                border.color: Colors.primary
                TextInput {
                    TypingSounds {}
                    id: field
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.space3_5
                    anchors.rightMargin: Tokens.space3_5
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
                    color: Colors.on.surface
                    selectionColor: Colors.primary
                    selectedTextColor: Colors.on.primary
                    activeFocusOnTab: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Album name")
                    Keys.onReturnPressed: root.accept()
                    Keys.onEscapePressed: root.close()
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text === ""
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Album name")
                    }
                }
            }
            Row {
                anchors.right: parent.right
                spacing: Tokens.space2
                ToneButton {
                    text: I18n.tr("Cancel")
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: root.close()
                }
                ToneButton {
                    text: root.actionText
                    tone: "accent"
                    onClicked: root.accept()
                }
            }
        }
    }
}
