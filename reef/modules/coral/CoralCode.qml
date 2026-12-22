import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// A block of code in one of Coral's answers: mono on surface-container-low, as wide as the column
// (longer lines scroll), with its language and Copy at the top right on hover. A diff is tinted
// (CoralDiff).
Item {
    id: root

    property string text: ""
    property string language: ""
    implicitHeight: language === "diff" ? diff.height : box.height

    HoverHandler {
        id: hover
    }
    CoralDiff {
        id: diff
        visible: root.language === "diff"
        width: parent.width
        text: visible ? root.text : ""
        lines: 40
    }
    Rectangle {
        id: box
        visible: root.language !== "diff"
        width: parent.width
        height: code.implicitHeight + Tokens.space2 * 2
        radius: Tokens.radiusSm
        color: Colors.surfaceContainerLow
        clip: true
        Flickable {
            anchors.fill: parent
            contentWidth: Math.max(width, code.implicitWidth + Tokens.space3 * 2)
            contentHeight: height
            interactive: contentWidth > width
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: code
                x: Tokens.space3
                y: Tokens.space2
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                font: Type.font("monoMd")
                color: Colors.on.surface
                selectionColor: Colors.primaryContainer
                selectedTextColor: Colors.on.primaryContainer
                text: root.text
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
    }
    Row {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.space1
        opacity: hover.hovered || copyButton.activeFocus ? 1 : 0
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: Tokens.space1
            style: "monoSm"
            color: Colors.on.surfaceVariant
            text: root.language
        }
        CoralToolButton {
            id: copyButton
            size: Tokens.coralAppTool - Tokens.spaceHalf
            iconSize: Tokens.iconXs
            fill: Colors.surfaceContainerHigh
            icon: "content_copy"
            label: I18n.tr("Copy the code")
            onClicked: Quickshell.clipboardText = root.text
        }
    }
}
