import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Coral card: Coral's last reply and a field to ask it something (the Island's chat).
Column {
    id: root
    width: parent?.width ?? 0
    spacing: Tokens.space2

    readonly property var last: Coral.messages.length > 0 ? Coral.messages[Coral.messages.length - 1] : null

    StyledText {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        maximumLineCount: 6
        elide: Text.ElideRight
        style: "bodySm"
        color: root.last?.role === "assistant" ? Colors.on.surface : Colors.on.surfaceVariant
        text: Coral.status === "thinking" ? I18n.tr("Thinking…") : root.last?.role === "assistant" ? (root.last.error || root.last.text) : ""
    }

    Rectangle {
        width: parent.width
        height: Tokens.appTool
        radius: Tokens.pill(height)
        color: Colors.surfaceContainerLow
        border.width: field.activeFocus ? 2 : 0
        border.color: Colors.primary
        Icon {
            id: spark
            x: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            name: "auto_awesome"
            size: Tokens.iconSm
            color: Colors.tertiary
        }
        TextInput {
            TypingSounds {}
            id: field
            anchors.left: spark.right
            anchors.leftMargin: Tokens.space2
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            color: Colors.on.surface
            selectionColor: Colors.primaryContainer
            selectedTextColor: Colors.on.primaryContainer
            font: Type.font("bodyMd")
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.name: I18n.tr("Ask Coral")
            Keys.onReturnPressed: {
                if (text.trim() === "" || Coral.busy)
                    return;
                Coral.ask(text);
                text = "";
            }
            Keys.onEscapePressed: event => { focus = false; event.accepted = true; }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: field.text === ""
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: Coral.busy ? I18n.tr("Coral is replying…") : I18n.tr("Ask Coral")
            }
        }
    }
}
