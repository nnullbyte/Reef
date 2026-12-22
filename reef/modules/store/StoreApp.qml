import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// The Store (apps/Store) on the window Reef's apps share: Presets, Wallpapers and Mods as cards,
// each item's own page, and Installed with its updates. A search looks through everything.
// What it shows and does is services/Store.
AppWindow {
    id: root

    title: I18n.tr("Store")
    closeLabel: I18n.tr("Close the Store")
    searchPlaceholder: I18n.tr("Search the Store")

    readonly property string query: searchText.trim().toLowerCase()
    readonly property var item: Store.shown !== "" ? Store.byId(Store.shown) : null
    readonly property var pages: [
        { page: "preset", icon: "bookmarks", text: I18n.tr("Presets") },
        { page: "wallpaper", icon: "wallpaper", text: I18n.tr("Wallpapers") },
        { page: "mod", icon: "extension", text: I18n.tr("Mods") }
    ]

    onClosed: Store.close()
    onCloseRequested: Store.close()
    onSearchTextChanged: Store.shown = ""
    onEscapePressed: {
        if (Store.shown !== "")
            Store.shown = "";
        else if (searchText !== "")
            searchText = "";
        else
            Store.close();
    }
    onPageRequested: index => show(["preset", "wallpaper", "mod", "installed"][index] ?? Store.page)
    function show(page) {
        searchText = "";
        Store.shown = "";
        Store.page = page;
    }

    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: root.pages
                AppNavRow {
                    id: pageRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    first: index === 0
                    last: index === root.pages.length - 1
                    current: root.query === "" && Store.page === modelData.page
                    onClicked: root.show(modelData.page)
                    StyledText {
                        visible: pageRow.showLabel && Store.items.length > 0
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: Store.items.filter(i => i.kind === pageRow.modelData.page).length
                    }
                }
            }
        },
        Item {
            width: 1
            height: Tokens.space2
        },
        AppNavRow {
            id: installedRow
            width: parent.width
            icon: "download_done"
            text: I18n.tr("Installed")
            tint: "tertiary"
            first: true
            last: true
            current: root.query === "" && Store.page === "installed"
            onClicked: root.show("installed")
            StyledText {
                visible: installedRow.showLabel && Store.updates.length > 0
                style: "labelMd"
                color: Colors.on.surfaceVariant
                text: I18n.trn("%1 update", "%1 updates", Store.updates.length)
            }
        }
    ]

    // ── header ──
    Item {
        id: header
        width: parent.width
        height: Tokens.space3 * 2 + Tokens.settingsClose + Tokens.space3
        readonly property real line: Tokens.space3 + Tokens.settingsClose / 2

        Row {
            x: Tokens.appPagePadding
            y: header.line - height / 2
            width: tools.x - x - Tokens.space3
            spacing: Tokens.space3
            ToneButton {
                id: back
                visible: root.item !== null
                anchors.verticalCenter: parent.verticalCenter
                icon: "arrow_back"
                label: I18n.tr("Back")
                onClicked: Store.shown = ""
            }
            StyledText {
                width: parent.width - (back.visible ? back.width + parent.spacing : 0)
                elide: Text.ElideRight
                style: "settingsTitle"
                text: root.item?.name ?? (root.query !== "" ? I18n.tr("Search")
                    : Store.page === "installed" ? I18n.tr("Installed") : root.pages.find(p => p.page === Store.page).text)
                Accessible.role: Accessible.Heading
            }
        }
        Row {
            id: tools
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.line - height / 2
            spacing: Tokens.space2
            Row {
                visible: Store.offline && root.item === null && Store.items.length > 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1
                Icon {
                    name: "cloud_off"
                    size: Tokens.iconSm
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    style: "labelMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Offline · from %1", Store.fetched.toLocaleDateString(I18n.locale, Locale.ShortFormat))
                }
            }
            ToneButton {
                visible: root.item === null && root.query === "" && Store.page === "installed" && Store.updates.length > 1
                text: I18n.tr("Update all")
                tone: "accent"
                onClicked: Store.updates.forEach(i => Store.get(i.id))
            }
            ToneButton {
                visible: root.item?.kind === "preset" && Store.trying === ""
                icon: "visibility"
                text: I18n.tr("Try it")
                enabled: !Store.busy(root.item?.id ?? "")
                onClicked: Store.tryPreset(root.item.id)
            }
            // With no Island to ask, the page does.
            ToneButton {
                visible: root.item !== null && Store.trying === root.item.id
                text: I18n.tr("Go back")
                onClicked: Store.goBack()
            }
            ToneButton {
                visible: root.item !== null && Store.trying === root.item.id
                text: I18n.tr("Keep")
                tone: "accent"
                onClicked: Store.keep()
            }
            ItemButton {
                visible: root.item !== null && Store.trying === ""
                item: root.item
                accent: true
            }
        }
    }

    // What an item's button does now: Get, Update, Set (a wallpaper) or Use (a preset); while
    // it downloads, how far along it is and Cancel.
    component ItemButton: Item {
        id: button
        property var item: null
        property bool accent: false
        readonly property string itemId: item?.id ?? ""
        readonly property var mine: Store.installed[itemId]
        readonly property bool busy: Store.busy(itemId)
        readonly property bool update: !!mine && Store.updates.some(i => i.id === itemId)
        implicitWidth: busy ? progress.width + cancel.width + Tokens.space2 : press.implicitWidth
        implicitHeight: Tokens.appTool

        Rectangle {
            id: progress
            visible: button.busy
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.space12
            height: Tokens.space2
            radius: Tokens.pill(height)
            color: Colors.surfaceContainerHighest
            Accessible.role: Accessible.ProgressBar
            Accessible.name: I18n.tr("Downloading %1", button.item?.name ?? "")
            Rectangle {
                width: parent.width * done.value
                height: parent.height
                radius: parent.radius
                color: Colors.primary
                Spring {
                    id: done
                    spec: Motion.effectsDefault
                    target: button.busy && Store.downloading === button.itemId ? Store.progress : 0
                }
            }
        }
        ToneButton {
            id: cancel
            visible: button.busy
            anchors.right: parent.right
            icon: "close"
            label: I18n.tr("Cancel")
            onClicked: Store.cancel(button.itemId)
        }
        ToneButton {
            id: press
            visible: !button.busy
            tone: button.accent ? "accent" : "neutral"
            neutralColor: Colors.surfaceContainerHighest
            icon: button.accent && !button.mine ? "download" : ""
            text: !button.mine ? I18n.tr("Get") : button.update ? (Store.asks(button.itemId) ? I18n.tr("Review") : I18n.tr("Update"))
                : button.mine.kind === "mod" ? (Mods.enabled.includes(button.itemId) ? I18n.tr("Turn off") : I18n.tr("Turn on"))
                : Store.inUse(button.itemId) ? I18n.tr("In use") : button.item?.kind === "wallpaper" ? I18n.tr("Set") : I18n.tr("Use")
            label: text + " " + (button.item?.name ?? "")
            enabled: !Store.inUse(button.itemId) || button.update
            onClicked: !button.mine || button.update ? Store.get(button.itemId) : Store.use(button.itemId)
        }
    }

    component Picture: ClippingRectangle {
        id: frame
        property string itemId: ""
        color: Colors.surfaceContainerHighest
        Image {
            anchors.fill: parent
            source: Store.previews[frame.itemId] ? "file://" + Store.previews[frame.itemId] : ""
            sourceSize.width: width
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    component Tag: Rectangle {
        property alias text: words.text
        property alias textColor: words.color
        width: words.implicitWidth + Tokens.space2_5 * 2
        height: words.implicitHeight + Tokens.space1
        radius: Tokens.pill(height)
        color: Colors.surfaceContainer
        StyledText {
            id: words
            anchors.centerIn: parent
            style: "labelSm"
        }
    }

    // What a mod adds and may do, before it's installed, and again when an update may do more.
    StoreDialog {
        ask: {
            const item = Store.byId(Store.asking[0] ?? "");
            if (!item)
                return null;
            const update = Store.installed[item.id] !== undefined;
            const added = update ? Store.newPermissions(item.id).map(p => p.text) : [];
            return {
                icon: item.icon ?? "extension",
                title: update ? I18n.tr("Update %1?", item.name) : I18n.tr("Install %1?", item.name),
                note: [item.version, item.author, I18n.tr("signed by the Store")].join(" · "),
                lines: [{ icon: "widgets", text: I18n.tr("Adds %1", Mods.adds(item)) }].concat(Mods.permissions(item).map(p =>
                    added.includes(p.text) ? { icon: p.icon, text: I18n.tr("New: %1", p.text), marked: true } : p)),
                accept: update ? I18n.tr("Update") : I18n.tr("Install")
            };
        }
        onAnswered: yes => Store.answer(yes)
    }
    StoreDialog {
        ask: !Store.rating ? null : {
            icon: "thumb_up", tint: "primary", title: I18n.tr("Rate on GitHub?"), note: I18n.tr("as %1", Store.login),
            lines: [{ icon: "public", text: I18n.tr("Anyone can see that you rated this") }], accept: I18n.tr("Rate")
        }
        onAnswered: yes => Store.answerRating(yes)
    }

    StyledText {
        id: problem
        visible: Store.error !== ""
        anchors.top: header.bottom
        x: Tokens.appPagePadding
        width: parent.width - x * 2
        bottomPadding: Tokens.space3
        wrapMode: Text.Wrap
        style: "bodySm"
        color: Colors.error
        text: Store.error
    }

    // ── the cards ──
    GridView {
        id: grid
        visible: root.item === null && (root.query !== "" || Store.page !== "installed")
        anchors.top: problem.visible ? problem.bottom : header.bottom
        anchors.bottom: parent.bottom
        x: Tokens.appPagePadding
        width: parent.width - x * 2 + Tokens.space4
        readonly property int columns: Math.max(1, Math.round(width / (Tokens.storeCardImage * 1.7)))
        cellWidth: width / columns
        cellHeight: Tokens.storeCardImage + Tokens.space2 * 2 + Tokens.space2_5 * 2 + Tokens.appTool + Tokens.space4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel {
            values: Store.items.filter(i => root.query !== "" ? [i.name, i.author, i.description].join(" ").toLowerCase().includes(root.query) : i.kind === Store.page)
                .sort((a, b) => Store.likes(b.id) - Store.likes(a.id) || a.name.localeCompare(b.name))
            objectProp: "id"
        }
        delegate: Item {
            id: cell
            required property var modelData
            readonly property int likes: Store.likes(modelData.id)
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle {
                width: parent.width - Tokens.space4
                height: parent.height - Tokens.space4
                radius: Tokens.radiusXl
                color: Colors.surfaceContainerHigh
                border.width: activeFocus ? 2 : 0
                border.color: Colors.primary
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: [cell.modelData.name, cell.modelData.author].concat(cell.likes > 0 ? [I18n.trn("%1 likes it", "%1 like it", cell.likes)] : []).join(", ")
                Keys.onReturnPressed: Store.shown = cell.modelData.id
                Keys.onSpacePressed: Store.shown = cell.modelData.id
                onActiveFocusChanged: if (activeFocus) grid.positionViewAtIndex(cell.GridView.view.indexAt(cell.x + 1, cell.y + 1), GridView.Contain)
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Store.shown = cell.modelData.id
                }

                Picture {
                    id: picture
                    x: Tokens.space2
                    y: Tokens.space2
                    width: parent.width - x * 2
                    height: Tokens.storeCardImage
                    radius: parent.radius - x
                    itemId: cell.modelData.id
                    Tag {
                        visible: cell.modelData.moving === true
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: Tokens.space2
                        text: I18n.tr("Animated")
                    }
                }
                Column {
                    x: Tokens.space4
                    anchors.verticalCenter: action.verticalCenter
                    width: action.x - x - Tokens.space2
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "rowLabel"
                        text: cell.modelData.name
                    }
                    Row {
                        width: parent.width
                        StyledText {
                            width: Math.min(implicitWidth, parent.width - (liked.visible ? liked.width : 0))
                            elide: Text.ElideRight
                            style: "bodySm"
                            color: Colors.on.surfaceVariant
                            text: cell.modelData.author
                        }
                        Row {
                            id: liked
                            visible: cell.likes > 0
                            spacing: Tokens.space1
                            StyledText {
                                style: "bodySm"
                                color: Colors.on.surfaceVariant
                                text: " ·"
                            }
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "thumb_up"
                                size: Tokens.iconXs
                                color: Colors.on.surfaceVariant
                            }
                            StyledText {
                                style: "bodySm"
                                color: Colors.on.surfaceVariant
                                text: cell.likes
                            }
                        }
                    }
                }
                ItemButton {
                    id: action
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space3
                    y: picture.y + picture.height + Tokens.space2_5
                    item: cell.modelData
                }
            }
        }
    }
    EmptyState {
        visible: grid.visible && grid.count === 0 && !Store.loading
        anchors.centerIn: parent
        icon: Store.items.length === 0 ? "cloud_off" : "search_off"
        text: Store.items.length === 0 ? I18n.tr("The Store can't be reached") : I18n.tr("Nothing found")
        buttonText: Store.items.length === 0 ? I18n.tr("Try again") : ""
        onClicked: Store.refresh()
    }

    // ── an item's own page ──
    Flickable {
        visible: root.item !== null
        anchors.top: problem.visible ? problem.bottom : header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: page.height + Tokens.appPagePadding
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: page
            x: Tokens.appPagePadding
            width: parent.width - x * 2
            spacing: Tokens.space4
            Picture {
                width: parent.width
                height: Math.min(width / 1.6, Math.max(Tokens.storePageImage, parent.parent.parent.height * 0.6))
                radius: Tokens.radiusXl
                itemId: root.item?.id ?? ""
            }
            StyledText {
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: root.item?.description ?? ""
            }
            Rows {
                readonly property var rated: Store.ratings[root.item?.id ?? ""]
                rows: root.item ? (!rated ? [] : [
                    { title: I18n.tr("Rating"), rates: Store.installed[root.item.id] ? root.item.id : undefined,
                        note: rated.up + rated.down === 0 ? I18n.tr("Nobody has rated it yet")
                            : I18n.trn("%1 likes it", "%1 like it", rated.up) + ", " + I18n.trn("%1 doesn't", "%1 don't", rated.down) }
                ]).concat(root.item.kind !== "mod" ? [] : [
                    { title: I18n.tr("Adds"), value: Mods.adds(root.item) },
                    { title: I18n.tr("Permissions"), value: Mods.permissions(root.item).map(p => p.text).join(" · ") || I18n.tr("None") }
                ]).concat([
                    { title: I18n.tr("By"), value: root.item.author },
                    { title: I18n.tr("Version"), value: root.item.version },
                    { title: I18n.tr("License"), value: root.item.license },
                    { title: I18n.tr("Download"), value: I18n.locale.formattedDataSize(root.item.size, 1, Locale.DataSizeSIFormat) }
                ]) : []
            }
        }
    }

    // A card of rows, a hairline of space apart: a title and its value, or an item (id) with
    // its picture and buttons.
    component Rows: Column {
        id: list
        property var rows: []
        width: parent.width
        spacing: Tokens.spaceHalf
        Repeater {
            model: list.rows
            Rectangle {
                id: line
                required property var modelData
                required property int index
                readonly property real endRadius: Tokens.radiusXl
                width: parent.width
                height: Tokens.appNavRow + Tokens.space2
                color: Colors.surfaceContainerHigh
                radius: Tokens.radiusXs
                topLeftRadius: index === 0 ? endRadius : radius
                topRightRadius: topLeftRadius
                bottomLeftRadius: index === list.rows.length - 1 ? endRadius : radius
                bottomRightRadius: bottomLeftRadius
                Picture {
                    id: thumb
                    visible: line.modelData.id !== undefined
                    x: Tokens.space4
                    anchors.verticalCenter: parent.verticalCenter
                    width: visible ? height * 1.5 : 0
                    height: Tokens.space12
                    radius: Tokens.radiusMd
                    itemId: line.modelData.id ?? ""
                }
                Column {
                    x: thumb.visible ? thumb.x + thumb.width + Tokens.space4 : Tokens.space5
                    anchors.verticalCenter: parent.verticalCenter
                    width: end.x - x - Tokens.space3
                    Row {
                        spacing: Tokens.space2
                        StyledText {
                            width: Math.min(implicitWidth, line.width / 2)
                            elide: Text.ElideRight
                            style: "rowLabel"
                            text: line.modelData.title
                        }
                        Tag {
                            visible: line.modelData.asks === true
                            color: Colors.tertiaryContainer
                            textColor: Colors.on.tertiaryContainer
                            text: I18n.tr("New permission")
                        }
                    }
                    StyledText {
                        visible: text !== ""
                        width: parent.width
                        elide: Text.ElideRight
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        text: line.modelData.note ?? ""
                    }
                }
                Row {
                    id: end
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    StyledText {
                        visible: text !== ""
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: line.modelData.value ?? ""
                    }
                    // 👍 and 👎; nobody signed in to gh here: the issue itself.
                    Repeater {
                        model: line.modelData.rates && Store.login !== "" ? [
                            { vote: "+1", icon: "thumb_up", label: I18n.tr("Like it"), count: Store.ratings[line.modelData.rates]?.up ?? 0 },
                            { vote: "-1", icon: "thumb_down", label: I18n.tr("Don't like it"), count: Store.ratings[line.modelData.rates]?.down ?? 0 }
                        ] : []
                        ToneButton {
                            required property var modelData
                            readonly property bool on: Store.mine[line.modelData.rates]?.vote === modelData.vote
                            enabled: !Store.sending
                            tone: on ? "accent" : "neutral"
                            neutralColor: Colors.surfaceContainerHighest
                            icon: modelData.icon
                            text: modelData.count
                            label: modelData.label + ", " + modelData.count + (on ? ", " + I18n.tr("your rating") : "")
                            onClicked: Store.rate(line.modelData.rates, modelData.vote)
                        }
                    }
                    ToneButton {
                        visible: line.modelData.rates !== undefined && Store.login === ""
                        neutralColor: Colors.surfaceContainerHighest
                        icon: "open_in_new"
                        text: I18n.tr("Rate on GitHub")
                        onClicked: Store.openRating(line.modelData.rates)
                    }
                    ItemButton {
                        visible: line.modelData.item !== undefined
                        item: line.modelData.item ?? null
                    }
                    ToneButton {
                        visible: line.modelData.id !== undefined
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Remove")
                        label: I18n.tr("Remove %1", line.modelData.title)
                        onClicked: Store.remove(line.modelData.id)
                    }
                }
            }
        }
    }

    // ── installed ──
    Flickable {
        id: installedPage
        visible: root.item === null && root.query === "" && Store.page === "installed"
        anchors.top: problem.visible ? problem.bottom : header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        contentHeight: installedColumn.height + Tokens.appPagePadding
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        function rows(updates) {
            return Object.keys(Store.installed).filter(id => updates === Store.updates.some(i => i.id === id)).map(id => {
                const mine = Store.installed[id];
                const wants = updates && mine.kind === "mod" ? Store.newPermissions(id).map(p => p.text) : [];
                return {
                    id: id, title: mine.name, asks: wants.length > 0, item: Object.assign({}, mine, { id: id }),
                    note: [updates ? mine.version + " → " + Store.byId(id).version : mine.version, { preset: I18n.tr("Preset"), wallpaper: I18n.tr("Wallpaper"), mod: I18n.tr("Mod") }[mine.kind]].concat(wants).join(" · ")
                };
            });
        }
        Column {
            id: installedColumn
            x: Tokens.appPagePadding
            width: parent.width - x * 2
            spacing: Tokens.space3
            StyledText {
                visible: Store.updates.length > 0
                style: "settingsSection"
                color: Colors.primary
                text: I18n.tr("Updates")
                Accessible.role: Accessible.Heading
            }
            Rows {
                rows: installedPage.rows(true)
            }
            StyledText {
                visible: Store.updates.length > 0 && Object.keys(Store.installed).length > Store.updates.length
                topPadding: Tokens.space3
                style: "settingsSection"
                color: Colors.primary
                text: I18n.tr("Up to date")
                Accessible.role: Accessible.Heading
            }
            Rows {
                rows: installedPage.rows(false)
            }
        }
        EmptyState {
            visible: Object.keys(Store.installed).length === 0
            parent: installedPage
            anchors.centerIn: parent
            icon: "download_done"
            text: I18n.tr("Nothing installed yet")
        }
    }
}
