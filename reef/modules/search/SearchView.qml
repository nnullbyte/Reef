import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// The inside of the search panel (screens/Search): grouped results above, the field at
// the bottom where the Navigator cay was (or, in the center of the screen, the field on top). The Navigator cay grows around it.
// Up/Down move the selection, Enter opens it, Escape closes. Results come from Search.
// Right-click an app, or press the Menu key (Shift+F10), for its app menu (Menus.app, in
// the bar's surface).
Item {
    id: root

    property int selected: 0
    // Tallest it grows (the field and the results); longer results scroll.
    property real maxHeight: Tokens.searchMaxHeight
    // Rows are built only while this field is the one in use (open, or still closing):
    // every bar on every monitor has a search field, and only one shows at a time.
    property bool live: true
    // The field on top and the results below it (search in the center of the screen);
    // otherwise the field is at the bottom, where the Navigator cay was.
    property bool fieldOnTop: false
    readonly property var results: live ? Search.results : []

    // An app result's menu: { id, entry }, the row, and the pointer in it (null: the row).
    signal menuRequested(var app, Item row, var at)

    function requestMenu(index, row, at) {
        const result = Search.results[index];
        const entry = result?.entryId ? DesktopEntries.byId(result.entryId) : null;
        if (!entry || !row)
            return;
        selected = index;
        menuRequested({ id: entry.id, entry: entry }, row, at);
    }

    // The keyboard comes back here after the app menu closes.
    function refocus() {
        input.forceActiveFocus();
    }

    readonly property bool hasResults: results.length > 0
    readonly property real resultsHeight: Math.min(list.contentHeight, maxHeight - Tokens.searchFieldHeight - Tokens.space2 * 3)
    implicitHeight: (hasResults ? resultsHeight + Tokens.space2 : 0) + Tokens.searchFieldHeight

    // Start a new search: empty field, keyboard in it.
    function open() {
        input.text = PanelState.searchText;
        PanelState.searchText = "";
        // The query is shared by every search field (each bar has its own): set it even
        // when this field's text didn't change, or another field's last search shows.
        Search.query = input.text;
        selected = 0;
        input.forceActiveFocus();
    }

    function run(index) {
        const result = Search.results[index];
        if (!result)
            return;
        // Close first: a result may open a panel of its own (a quick menu).
        PanelState.closeAll();
        Search.activate(result);
    }

    function move(by) {
        const n = Search.results.length;
        if (n > 0)
            selected = (selected + by + n) % n;
    }

    Connections {
        target: Search
        function onResultsChanged() {
            root.selected = Math.min(root.selected, Math.max(0, Search.results.length - 1));
        }
    }

    // One list of every result, built lazily (only rows in view exist), with a section
    // header above the first row of each section.
    ListView {
        id: list
        y: root.fieldOnTop ? field.height + Tokens.space2 : field.y - Tokens.space2 - height
        width: parent.width
        height: root.resultsHeight
        visible: root.hasResults
        clip: true
        spacing: Tokens.spaceHalf
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        // Keyed, so a row that stays from one key to the next is kept, not rebuilt.
        model: ScriptModel {
            values: root.results
            objectProp: "key"
        }
        currentIndex: root.selected
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: Column {
            id: entry
            required property var modelData
            required property int index
            readonly property bool firstOfSection: index === 0 || root.results[index - 1]?.section !== modelData.section
            width: list.width
            spacing: Tokens.spaceHalf

            Loader {
                active: entry.firstOfSection
                visible: active
                sourceComponent: StyledText {
                    style: "searchSection"
                    font.capitalization: Font.AllUppercase
                    color: Colors.on.surfaceVariant
                    leftPadding: Tokens.space3
                    topPadding: Tokens.space2
                    bottomPadding: Tokens.spaceHalf
                    text: entry.modelData.section
                    Accessible.role: Accessible.Heading
                }
            }

            SearchRow {
                id: row
                width: list.width
                result: entry.modelData
                selected: entry.index === root.selected
                onActivated: root.run(entry.index)
                onMenuRequested: at => root.requestMenu(entry.index, row, at)
            }
        }
    }

    Rectangle {
        id: field
        y: root.fieldOnTop ? 0 : root.height - height
        width: parent.width
        height: Tokens.searchFieldHeight
        radius: Tokens.pill(height)
        color: Colors.surfaceContainerLowest
        border.width: 2
        border.color: Colors.primary

        Icon {
            id: glass
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.space4
            name: "search"
            size: Tokens.iconMd
            color: Colors.primary
        }

        TextInput {
            TypingSounds {}
            id: input
            anchors.verticalCenter: parent.verticalCenter
            x: glass.x + glass.width + Tokens.space2_5
            width: parent.width - x - Tokens.space4
            font: Type.font("searchField")
            color: Colors.on.surface
            selectionColor: Colors.primaryContainer
            selectedTextColor: Colors.on.primaryContainer
            clip: true
            selectByMouse: true

            Accessible.role: Accessible.EditableText
            Accessible.name: I18n.tr("Search")

            onTextChanged: {
                Search.query = text;
                root.selected = 0;
                list.positionViewAtBeginning();
            }
            Keys.onUpPressed: root.move(-1)
            Keys.onDownPressed: root.move(1)
            Keys.onTabPressed: root.move(1)
            Keys.onBacktabPressed: root.move(-1)
            Keys.onReturnPressed: root.run(root.selected)
            Keys.onEnterPressed: root.run(root.selected)
            Keys.onEscapePressed: PanelState.closeAll()
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                    const row = list.itemAtIndex(root.selected);
                    root.requestMenu(root.selected, row, null);
                    event.accepted = true;
                }
            }
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            x: input.x
            visible: input.text === ""
            style: "searchField"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Search")
        }
    }
}
