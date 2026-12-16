import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Notes app (SURFACES.md → Notes; apps/Notes) on the window Reef's apps share. The
// sidebar: Search notes (titles and text), New note, then All notes and Pinned, and the
// folder's first-level folders under "Folders" (secondary tint), each with a count. The
// content: the view's title over the list of notes (newest change first; the current one
// secondary-container), and the editor (NoteEditor) beside it. Before a folder is chosen,
// one button: Choose a folder.
AppWindow {
    id: root

    title: I18n.tr("Notes")
    closeLabel: I18n.tr("Close Notes")
    searchPlaceholder: I18n.tr("Search notes")
    actionText: I18n.tr("New note")
    actionIcon: "edit_square"

    onClosed: Notes.close()
    onCloseRequested: Notes.close()
    onActionTriggered: Notes.newNote()
    onSearchTextChanged: Notes.query = searchText
    onEscapePressed: {
        if (searchText !== "")
            searchText = "";
        else
            Notes.close();
    }
    onPageRequested: index => {
        const views = ["all", "pinned"].concat(Notes.folders.map(f => "folder/" + f));
        if (index < views.length)
            Notes.view = views[index];
    }
    Component.onCompleted: searchText = Notes.query
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: Notes.newNote()
    }

    function chooseFolder() {
        FilePicker.open({ title: I18n.tr("Choose a folder for your notes"), directory: true, folder: Notes.home + "/Documents" }, paths => {
            if (paths.length > 0)
                Config.options.notes.folder = paths[0];
        });
    }

    // ── sidebar ──
    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Notes")
            Repeater {
                model: [
                    { view: "all", icon: "notes", text: I18n.tr("All notes"), count: Notes.notes.length },
                    { view: "pinned", icon: "push_pin", text: I18n.tr("Pinned"), count: Notes.pins.length }
                ]
                AppNavRow {
                    id: viewRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    tint: "secondary"
                    first: index === 0
                    last: index === 1
                    current: Notes.query === "" && Notes.view === modelData.view
                    onClicked: {
                        root.searchText = "";
                        Notes.view = modelData.view;
                    }
                    StyledText {
                        visible: viewRow.showLabel && Notes.hasFolder
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: viewRow.modelData.count
                    }
                }
            }
        },
        StyledText {
            visible: !root.folded && Notes.folders.length > 0
            topPadding: Tokens.space3
            bottomPadding: Tokens.space1
            leftPadding: Tokens.space3
            style: "settingsSection"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Folders")
            Accessible.role: Accessible.Heading
        },
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Folders")
            Repeater {
                model: Notes.folders
                AppNavRow {
                    id: folderRow
                    required property string modelData
                    required property int index
                    width: parent.width
                    icon: "folder"
                    text: modelData
                    tint: "secondary"
                    first: index === 0
                    last: index === Notes.folders.length - 1
                    current: Notes.query === "" && Notes.view === "folder/" + modelData
                    onClicked: {
                        root.searchText = "";
                        Notes.view = "folder/" + modelData;
                    }
                    StyledText {
                        visible: folderRow.showLabel
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: Notes.count(folderRow.modelData)
                    }
                }
            }
        }
    ]

    // ── no folder yet ──
    EmptyState {
        visible: !Notes.hasFolder
        anchors.centerIn: parent
        icon: "folder_open"
        tint: "secondary"
        text: I18n.tr("Pick a folder for your notes")
        buttonText: I18n.tr("Choose a folder")
        onClicked: root.chooseFolder()
    }

    // ── the list ──
    Item {
        id: listPane
        visible: Notes.hasFolder
        x: Tokens.appPagePadding - Tokens.space4
        width: Tokens.notesListWidth
        height: parent.height

        StyledText {
            id: viewTitle
            x: Tokens.space4
            y: Tokens.space4
            width: parent.width - Tokens.space4
            height: Tokens.settingsNavRow
            elide: Text.ElideRight
            style: "settingsTitle"
            text: Notes.query !== "" ? I18n.tr("Search") : Notes.viewTitle
            Accessible.role: Accessible.Heading
        }

        ListView {
            id: list
            anchors.top: viewTitle.bottom
            anchors.topMargin: Tokens.space4
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            spacing: Tokens.space1 + Tokens.spaceHalf
            boundsBehavior: Flickable.StopAtBounds
            model: Notes.shown
            activeFocusOnTab: true
            keyNavigationEnabled: true
            currentIndex: Notes.shown.findIndex(n => n.path === Notes.current)
            Keys.onUpPressed: if (currentIndex > 0) Notes.select(Notes.shown[currentIndex - 1].path)
            Keys.onDownPressed: if (currentIndex < count - 1) Notes.select(Notes.shown[currentIndex + 1].path)
            Accessible.role: Accessible.List
            Accessible.name: I18n.tr("Notes")

            delegate: Item {
                id: card
                required property var modelData
                required property int index
                readonly property bool isCurrent: modelData.path === Notes.current
                readonly property string hit: Notes.hits[modelData.path] ?? ""
                width: list.width
                height: cardColumn.implicitHeight + Tokens.space3 * 2
                Accessible.role: Accessible.ListItem
                Accessible.name: modelData.name + ", " + Notes.ago(modelData.mtime)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusLg
                    color: card.isCurrent ? Colors.secondaryContainer : Colors.surfaceContainer
                    border.width: card.isCurrent && list.activeFocus ? 2 : 0
                    border.color: Colors.primary
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colors.on.surface
                        opacity: cardMouse.containsMouse && !card.isCurrent ? Tokens.stateHoverOpacity : 0
                    }
                }
                Column {
                    id: cardColumn
                    x: Tokens.space4
                    y: Tokens.space3
                    width: parent.width - Tokens.space4 * 2
                    spacing: Tokens.spaceHalf
                    readonly property color ink: card.isCurrent ? Colors.on.secondaryContainer : Colors.on.surface
                    readonly property color inkVariant: card.isCurrent ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                    Row {
                        width: parent.width
                        spacing: Tokens.space1
                        Icon {
                            visible: Notes.isPinned(card.modelData.path)
                            anchors.verticalCenter: parent.verticalCenter
                            name: "push_pin"
                            filled: true
                            size: Tokens.iconXs
                            color: Colors.primary
                        }
                        StyledText {
                            width: parent.width - (Notes.isPinned(card.modelData.path) ? Tokens.iconXs + parent.spacing : 0)
                            elide: Text.ElideRight
                            style: "titleMdEmphasized"
                            color: cardColumn.ink
                            textFormat: Text.StyledText
                            text: root.highlight(card.modelData.name)
                        }
                    }
                    StyledText {
                        readonly property string line: card.hit !== "" ? card.hit : Config.options.notes.firstLine ? card.modelData.line : ""
                        visible: line !== ""
                        width: parent.width
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        style: "bodyMd"
                        color: cardColumn.inkVariant
                        textFormat: Text.StyledText
                        text: root.highlight(line)
                    }
                    StyledText {
                        style: "labelMd"
                        color: cardColumn.inkVariant
                        text: {
                            Time.now;
                            return Notes.ago(card.modelData.mtime);
                        }
                    }
                }
                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notes.select(card.modelData.path)
                }
            }

            StyledText {
                visible: list.count === 0 && !Notes.loading
                x: Tokens.space4
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: Notes.query !== "" ? I18n.tr("No notes match") : Notes.view === "pinned" ? I18n.tr("No pinned notes") : I18n.tr("No notes yet")
            }
        }
    }

    // The search's matches, highlighted (Text.StyledText).
    function highlight(text) {
        const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        const q = Notes.query.trim();
        if (q === "")
            return esc(text);
        const lower = text.toLowerCase(), k = q.toLowerCase();
        let out = "", i = 0, j;
        while ((j = lower.indexOf(k, i)) >= 0) {
            out += esc(text.slice(i, j)) + `<font color="${Colors.primary}"><b>` + esc(text.slice(j, j + k.length)) + "</b></font>";  // i18n: keep
            i = j + k.length;
        }
        return out + esc(text.slice(i));
    }

    // ── the editor ──
    Item {
        id: editorPane
        visible: Notes.hasFolder
        anchors.left: listPane.right
        anchors.leftMargin: Tokens.space5
        anchors.right: parent.right
        height: parent.height

        Repeater {
            // A fresh editor for each note (the last one saves as it goes).
            model: Notes.current !== "" ? [Notes.current] : []
            NoteEditor {
                required property string modelData
                width: editorPane.width
                height: editorPane.height
                path: modelData
            }
        }
        EmptyState {
            visible: Notes.current === ""
            anchors.centerIn: parent
            icon: "description"
            tint: "secondary"
            text: I18n.tr("No note open")
        }
    }
}
