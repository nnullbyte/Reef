import QtQuick
import qs.theme
import qs.services
import qs.components

// A small text field of the Coral app's pages, with a button at its end (Add, Look…): Enter or the
// button accept it.
Rectangle {
    id: root

    property string placeholder: ""
    property string icon: "add"
    property string label: placeholder
    property string action: I18n.tr("Add")
    property bool mono: false
    property bool button: true
    property bool secret: false
    property alias text: input.text
    signal accepted(string value)
    function accept() {
        const v = input.text.trim();
        if (v !== "")
            accepted(v);
    }

    width: parent?.width ?? 0
    height: Tokens.coralControl + Tokens.space1
    radius: Tokens.radiusSm
    color: Colors.surfaceContainer
    border.width: input.activeFocus ? 2 : 0
    border.color: Colors.primary

    TextInput {
        TypingSounds {}
        id: input
        anchors.left: parent.left
        anchors.leftMargin: Tokens.space3
        anchors.right: go.left
        anchors.verticalCenter: parent.verticalCenter
        clip: true
        activeFocusOnTab: true
        font: Type.font(root.mono ? "monoSm" : "rowLabel")
        color: Colors.on.surface
        selectionColor: Colors.primaryContainer
        selectedTextColor: Colors.on.primaryContainer
        echoMode: root.secret ? TextInput.Password : TextInput.Normal
        Accessible.role: Accessible.EditableText
        Accessible.name: root.label
        onAccepted: root.accept()
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            width: input.width
            elide: Text.ElideRight
            style: "rowLabel"
            color: Colors.on.surfaceVariant
            text: root.placeholder
        }
    }
    CoralToolButton {
        id: go
        visible: root.button
        width: visible ? size : Tokens.space3
        anchors.right: parent.right
        anchors.rightMargin: Tokens.spaceHalf
        anchors.verticalCenter: parent.verticalCenter
        size: Tokens.coralControl
        iconSize: Tokens.iconXs
        icon: root.icon
        label: root.action
        enabledState: input.text.trim() !== ""
        onClicked: root.accept()
    }
}
