import QtQuick
import qs.theme
import qs.components

// A diff, a line each (coral-diff-line): removed ones in error on error at coral-diff-tint, added ones
// on primary at it, where a piece starts in tertiary. As tall as it is up to `lines` of them, then
// it scrolls; a line that doesn't fit scrolls sideways with the rest.
//
//   CoralDiff { text: diff; lines: 14 }
Rectangle {
    id: root

    property string text: ""
    property int lines: 14
    readonly property var rows: text.split("\n").filter(l => !/^(---|\+\+\+|diff --git|index |new file|deleted file|old mode|new mode|\\ No newline)/.test(l))
        .filter((l, i, a) => !(l === "" && i === a.length - 1))

    height: Math.min(rows.length, lines) * Tokens.coralDiffLine + Tokens.space1 * 2
    radius: Tokens.radiusSm
    color: Colors.surfaceContainerLow
    clip: true
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    FontMetrics {
        id: metrics
        font: Type.font("monoSm")
    }
    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: Tokens.space1
        anchors.bottomMargin: Tokens.space1
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.AutoFlickIfNeeded
        contentWidth: Math.max(width, root.rows.reduce((a, l) => Math.max(a, l.length), 0) * metrics.averageCharacterWidth + Tokens.space3 * 2)
        // A short one leaves the wheel to what holds it.
        interactive: contentHeight > height + 1 || contentWidth > width + 1
        model: root.rows.length
        delegate: Rectangle {
            required property int index
            readonly property string line: root.rows[index] ?? ""
            readonly property string mark: line.charAt(0)
            width: list.contentWidth
            height: Tokens.coralDiffLine
            color: mark === "-" ? Qt.alpha(Colors.error, Tokens.coralDiffTintOpacity) : mark === "+" ? Qt.alpha(Colors.primary, Tokens.coralDiffTintOpacity) : Qt.alpha(Colors.primary, 0)
            StyledText {
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                style: "monoSm"
                textFormat: Text.PlainText
                color: parent.mark === "-" ? Colors.error : parent.mark === "+" ? Colors.on.surface : parent.mark === "@" ? Colors.tertiary : Colors.on.surfaceVariant
                text: parent.line.replace(/\t/g, "    ")
            }
        }
    }
}
