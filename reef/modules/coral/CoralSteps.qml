import QtQuick
import qs.theme
import qs.services
import qs.components

// Several things Coral did in a row, folded into one line once they're done ("Read 3 files, edited
// 1 file, ran 2 commands"); a press opens them (coral.workspace.foldSteps).
Item {
    id: root

    property int from: 0
    property int to: 0                    // the last one
    property bool fold: true
    property bool open: false
    signal view(var paths, int at)
    readonly property bool folded: fold && !open && to > from
    implicitHeight: col.implicitHeight

    readonly property var steps: Coral.messages.slice(from, to + 1)
    readonly property string summary: {
        const n = { read: 0, search: 0, edit: 0, shell: 0, web: 0, page: 0, other: 0 };
        const files = new Set();
        for (const s of steps) {
            const t = ({ read_file: "read", list_dir: "read", glob: "search", grep: "search", edit_file: "edit", write_file: "edit", bash: "shell", verify: "shell", web_search: "web", fetch: "page" })[s.tool] ?? s.tool;
            if (t === "edit")
                files.add(s.args?.path);
            else
                n[n[t] === undefined ? "other" : t]++;
        }
        n.edit = files.size;
        return [n.read && I18n.trn("read %1 file", "read %1 files", n.read), n.search && I18n.trn("searched once", "searched %1 times", n.search),
            n.edit && I18n.trn("edited %1 file", "edited %1 files", n.edit), n.shell && I18n.trn("ran %1 command", "ran %1 commands", n.shell),
            n.web && I18n.trn("searched the web once", "searched the web %1 times", n.web), n.page && I18n.trn("read %1 web page", "read %1 web pages", n.page),
            n.other && I18n.trn("%1 other step", "%1 other steps", n.other)].filter(x => x).join(", ").replace(/^./, c => c.toUpperCase());
    }
    readonly property int added: steps.reduce((a, s) => a + (s.added ?? 0), 0)
    readonly property int removed: steps.reduce((a, s) => a + (s.removed ?? 0), 0)
    readonly property bool failed: steps.length > 0 && steps[steps.length - 1].state === "error"

    Column {
        id: col
        width: parent.width
        Item {
            id: head
            visible: root.fold && root.to > root.from
            width: parent.width
            height: Tokens.coralStep
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: root.summary
            Keys.onReturnPressed: root.open = !root.open
            Keys.onSpacePressed: root.open = !root.open
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -Tokens.space1
                radius: Tokens.radiusSm
                color: Qt.alpha(Colors.on.surface, mouse.containsMouse ? Tokens.stateHoverOpacity : 0)
                border.width: head.activeFocus ? 2 : 0
                border.color: Colors.primary
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.open ? "expand_more" : "chevron_right"
                    size: Tokens.iconXs
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, head.width - Tokens.iconXs * 2 - counts.width - Tokens.space2 * 3)
                    elide: Text.ElideRight
                    style: "rowLabel"
                    color: Colors.on.surfaceVariant
                    text: root.summary
                }
                StyledText {
                    id: counts
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.added + root.removed > 0
                    style: "monoSm"
                    color: Colors.on.surfaceVariant
                    text: "+" + root.added + " −" + root.removed
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.failed
                    name: "error"
                    size: Tokens.iconXs
                    color: Colors.error
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.open = !root.open
            }
        }
        Repeater {
            model: root.folded ? 0 : root.to - root.from + 1
            CoralStep {
                required property int modelData
                index: root.from + modelData
                x: head.visible ? Tokens.iconXs + Tokens.space2 : 0
                width: col.width - x
                onView: (paths, at) => root.view(paths, at)
            }
        }
    }
}
