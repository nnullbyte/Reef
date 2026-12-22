import QtQuick
import qs.theme
import qs.services
import qs.components

// The Settings app (SURFACES.md → Settings app; screens/Settings), on the window Reef's apps
// share (components/AppWindow): the search field, then the pages in Pixel-style groups
// (SettingsState.categories) as AppNavRows, each icon on a circle in the group's tint; the
// current page turns into a secondary-container pill. The page sits on
// surface-container-low with its title in settings-title. Typing in the search field lists
// the matching settings across pages; picking one opens its page. The close button, or
// closing the window, leaves; it remembers the page.
AppWindow {
    id: root

    title: I18n.tr("Settings")
    designWidth: Tokens.settingsWidth
    designHeight: Tokens.settingsHeight
    navWidth: Tokens.settingsNavWidth
    navRow: Tokens.settingsNavRow
    searchPlaceholder: I18n.tr("Search settings")
    closeLabel: I18n.tr("Close settings")
    searchText: SettingsState.query
    onSearchTextChanged: SettingsState.query = searchText
    onSearchAccepted: if (results.length > 0) pick(results[0].page)
    onCloseRequested: SettingsState.close()
    onClosed: SettingsState.close()
    onEscapePressed: {
        if (searching)
            SettingsState.query = "";
        else
            SettingsState.close();
    }
    // Ctrl+1…9: the pages in sidebar order.
    onPageRequested: index => {
        const order = SettingsState.categories.flatMap(c => c.pages);
        if (index < order.length)
            pick(order[index]);
    }

    readonly property var results: {
        const q = SettingsState.query.trim().toLowerCase();
        if (q === "")
            return [];
        return SettingsState.index
            .filter(e => e[1].toLowerCase().includes(q) || e[2].includes(q) || SettingsState.title(e[0]).toLowerCase().includes(q))
            .map(e => ({ page: e[0], label: e[1] }));
    }
    readonly property bool searching: SettingsState.query.trim() !== ""

    // Pixel-style groups: a card of rows per category, the outer corners round and the
    // inner ones tight, space-2 between the cards.
    navItems: Repeater {
        model: SettingsState.categories

        Column {
            id: group
            required property var modelData
            required property int index
            width: parent.width
            spacing: Tokens.spaceHalf
            topPadding: index > 0 ? Tokens.space2 : 0

            Accessible.role: Accessible.Grouping
            Accessible.name: modelData.title

            Repeater {
                model: group.modelData.pages

                AppNavRow {
                    required property string modelData
                    required property int index
                    icon: SettingsState.pageById(modelData)?.icon ?? ""
                    text: SettingsState.pageById(modelData)?.title ?? modelData
                    tint: group.modelData.tint
                    first: index === 0
                    last: index === group.modelData.pages.length - 1
                    current: !root.searching && SettingsState.page === modelData
                    dimmed: root.searching && !root.results.some(r => r.page === modelData)
                    onClicked: root.pick(modelData)
                }
            }
        }
    }

    // ── page ──
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: page.implicitHeight + Tokens.space6 * 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: page
            x: Tokens.settingsPagePadding
            y: Tokens.space6
            width: flick.width - Tokens.settingsPagePadding * 2
            spacing: Tokens.settingsGap

            StyledText {
                width: parent.width - Tokens.settingsClose - Tokens.space2
                style: "settingsTitle"
                elide: Text.ElideRight
                text: root.searching ? I18n.tr("Search") : SettingsState.title(SettingsState.page)
                Accessible.role: Accessible.Heading
            }

            // Search results
            Column {
                width: parent.width
                visible: root.searching
                spacing: Tokens.spaceHalf

                StyledText {
                    visible: root.results.length === 0
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("No settings match")
                }
                Repeater {
                    model: root.searching ? root.results : []
                    ListRow {
                        required property var modelData
                        width: page.width
                        icon: SettingsState.pages.find(p => p.id === modelData.page)?.icon ?? ""
                        title: modelData.label
                        subtitle: SettingsState.title(modelData.page)
                        onClicked: root.pick(modelData.page)
                    }
                }
            }

            Loader {
                id: pageLoader
                width: parent.width
                visible: !root.searching
                source: ({
                    look: "LookPage.qml",
                    apps: "AppsPage.qml",
                    widgets: "WidgetsPage.qml",
                    lock: "LockPage.qml",
                    user: "UserPage.qml",
                    displays: "DisplaysPage.qml",
                    bar: "BarIslandPage.qml",
                    island: "IslandPage.qml",
                    notifications: "NotificationsPage.qml",
                    search: "SearchPage.qml",
                    reefapps: "ReefAppsPage.qml",
                    presets: "PresetsPage.qml",
                    mods: "ModsPage.qml",
                    sound: "SoundPage.qml",
                    network: "NetworkPage.qml",
                    bluetooth: "BluetoothPage.qml",
                    coral: "CoralPage.qml",
                    keyboard: "KeyboardPage.qml",
                    power: "PowerPage.qml",
                    accessibility: "AccessibilityPage.qml",
                    language: "LanguagePage.qml",
                    about: "AboutPage.qml"
                })[SettingsState.page] ?? ""
                opacity: pageFade.value
                Spring {
                    id: pageFade
                    spec: Motion.effectsDefault
                    target: 1
                }
                onSourceChanged: {
                    pageFade.restartFrom(0);
                    flick.contentY = 0;
                }
            }
        }
    }

    function pick(id) {
        SettingsState.query = "";
        SettingsState.page = id;
    }
}
