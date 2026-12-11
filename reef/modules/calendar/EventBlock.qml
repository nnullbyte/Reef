import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// An event in the week view's hours (apps/Calendar): a radius-md block in its calendar's
// color with the title and the time. A Personal event can be dragged (15-minute steps,
// to another day too) and resized by its bottom edge; Calendar.move saves it on release.
// A click opens it.
Item {
    id: root

    property var block: null                    // { o, top, bottom, col, cols }
    property Item view: null                    // the WeekView
    property real columnWidth: 0
    property int dayIndex: 0

    readonly property var o: block.o
    readonly property var tone: Calendar.colorOf(o.calendar)
    readonly property bool movable: !o.readOnly

    // While dragging: minutes moved, days moved, minutes added to the end.
    property int shiftMin: 0
    property int shiftDays: 0
    property int growMin: 0
    readonly property bool active: shiftMin !== 0 || shiftDays !== 0 || growMin !== 0

    readonly property real slot: columnWidth / block.cols
    x: block.col * slot + Tokens.spaceHalf * 2 + shiftDays * columnWidth
    y: block.top + shiftMin / 60 * view.hour
    width: slot - Tokens.spaceHalf * 4
    // At least a line of text tall (a 15-minute event still shows its title).
    height: Math.max(Tokens.calendarAllDay, block.bottom - block.top + growMin / 60 * view.hour) - Tokens.spaceHalf
    z: active ? 7 : 1

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: o.title + ", " + Calendar.spanText(o) + (o.location ? ", " + o.location : "")
    Keys.onReturnPressed: view.openEvent(o, root)
    Keys.onSpacePressed: view.openEvent(o, root)

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusMd
        color: root.tone.fill
        border.width: root.activeFocus || root.active ? 2 : 0
        border.color: Colors.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.tone.ink
            opacity: moveArea.pressed ? Tokens.statePressedOpacity : moveArea.containsMouse ? Tokens.stateHoverOpacity : 0
        }
    }
    Column {
        x: Tokens.space2
        y: root.height < Tokens.calendarAllDay * 1.5 ? (root.height - Tokens.spaceHalf - implicitHeight) / 2 : Tokens.space1
        width: parent.width - Tokens.space2 * 2
        height: parent.height - y - Tokens.spaceHalf
        clip: true
        StyledText {
            width: parent.width
            elide: Text.ElideRight
            wrapMode: root.height > root.view.hour * 0.9 ? Text.WordWrap : Text.NoWrap
            maximumLineCount: 2
            style: "labelLg"
            weight: 600
            color: root.tone.ink
            text: root.o.title
        }
        StyledText {
            visible: root.height >= Tokens.calendarAllDay * 1.5
            width: parent.width
            elide: Text.ElideRight
            style: "labelMd"
            color: root.tone.ink
            text: {
                if (!root.active)
                    return Calendar.spanText(root.o);
                const s = new Date(root.o.start.getTime() + (root.shiftDays * 1440 + root.shiftMin) * 60000);
                const e = new Date(root.o.end.getTime() + (root.shiftDays * 1440 + root.shiftMin + root.growMin) * 60000);
                return Calendar.timeText(s) + " – " + Calendar.timeText(e);
            }
        }
    }

    MouseArea {
        id: moveArea
        anchors.fill: parent
        anchors.bottomMargin: root.movable ? Tokens.space2 : 0
        hoverEnabled: true
        cursorShape: root.movable && pressed ? Qt.ClosedHandCursor : Qt.PointingHandCursor
        property point start
        property bool moved: false
        onPressed: mouse => {
            start = mapToItem(root.view, mouse.x, mouse.y);
            moved = false;
        }
        onPositionChanged: mouse => {
            if (!pressed || !root.movable)
                return;
            const p = mapToItem(root.view, mouse.x, mouse.y);
            const dy = p.y - start.y, dx = p.x - start.x;
            if (!moved && Math.abs(dy) < root.view.hour / 8 && Math.abs(dx) < root.columnWidth / 3)
                return;
            moved = true;
            root.view.dragging = true;
            root.shiftMin = root.view.snap((p.y - start.y) / root.view.hour * 60);
            root.shiftDays = Math.max(-root.dayIndex, Math.min(6 - root.dayIndex, Math.round(dx / root.columnWidth)));
        }
        onReleased: root.finish(moved)
        onCanceled: root.reset()
    }
    // The bottom edge resizes.
    MouseArea {
        visible: root.movable
        anchors.bottom: parent.bottom
        width: parent.width
        height: Tokens.space2
        cursorShape: Qt.SizeVerCursor
        property real startY: 0
        onPressed: mouse => startY = mapToItem(root.view, mouse.x, mouse.y).y
        onPositionChanged: mouse => {
            if (!pressed)
                return;
            root.view.dragging = true;
            const len = (root.o.end - root.o.start) / 60000;
            root.growMin = Math.max(15 - len, root.view.snap((mapToItem(root.view, mouse.x, mouse.y).y - startY) / root.view.hour * 60));
        }
        onReleased: root.finish(true)
        onCanceled: root.reset()
    }

    function reset() {
        shiftMin = 0;
        shiftDays = 0;
        growMin = 0;
        view.dragging = false;
    }
    function finish(moved) {
        if (!moved) {
            reset();
            view.openEvent(o, root);
            return;
        }
        const d = (shiftDays * 1440 + shiftMin) * 60000;
        const s = new Date(o.start.getTime() + d), e = new Date(o.end.getTime() + d + growMin * 60000);
        const changed = active;
        const occ = o;
        reset();
        if (changed)
            Calendar.move(occ, s, e);
    }
}
