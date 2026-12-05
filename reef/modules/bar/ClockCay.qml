import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// The Clock cay on its own (SURFACES.md → Bar → Clock; parts/Cays-New): the time, and the
// date with bar.clockDate. Docked (just before Status in its zone) the Status cay draws it
// instead and this one folds away. A click opens the calendar (in the control center: the
// quick menus' home away from the Status cay). On a side edge it's 09 over 41 in narrowed
// numerals; as a buoy (Buoys) the same stack in a circle.
Cay {
    id: root

    required property string screenName
    property bool docked: false
    property bool buoy: false

    folded: docked
    readonly property bool stacked: vertical || buoy
    leftPadding: folded ? 0 : stacked ? Tokens.space2 : Tokens.cayPadding
    rightPadding: folded ? 0 : stacked ? Tokens.space2 : Tokens.cayPadding
    contentWidth: folded ? 0 : Math.ceil(stacked ? column.implicitWidth : row.implicitWidth)
    contentHeight: folded ? 0 : Math.ceil(stacked ? column.implicitHeight : row.implicitHeight)
    targetWidth: folded ? 0 : vertical || buoy ? Tokens.cayHeight : contentWidth + leftPadding + rightPadding
    targetHeight: folded ? (vertical ? 0 : Tokens.cayHeight) : buoy ? Tokens.cayHeight : vertical ? contentHeight + leftPadding + rightPadding : Tokens.cayHeight
    visible: !folded || width > 0.5
    color: hover.hovered ? Colors.surfaceContainerHigh : Colors.surfaceContainer

    activeFocusOnTab: !folded
    Accessible.role: Accessible.Button
    Accessible.name: `${Time.time}${Config.options.bar.clockDate ? ", " + Time.date : ""}. Calendar`
    Keys.onReturnPressed: PanelState.toggle("calendar", screenName)
    Keys.onSpacePressed: PanelState.toggle("calendar", screenName)

    Row {
        id: row
        visible: !root.stacked
        y: (parent.height - height) / 2
        spacing: Tokens.space2
        StyledText {
            visible: Config.options.bar.clockDate
            anchors.verticalCenter: parent.verticalCenter
            style: "barSubtitle"
            color: Colors.on.surfaceVariant
            text: Qt.formatDate(Time.now, "ddd d MMM")
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "barTitle"
            text: Time.time
        }
    }
    // 09 over 41
    Column {
        id: column
        visible: root.stacked
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        Repeater {
            model: root.stacked ? Time.time.split(/[:.\s]/).slice(0, 2) : []
            StyledText {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                style: root.buoy ? "barTitle" : "barClockVertical"
                wdth: 75
                text: modelData
            }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        onTapped: PanelState.toggle("calendar", root.screenName)
    }
}
