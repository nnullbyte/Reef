import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules

// Workspace numerals with the active one in a primary pill that slides between them
// (SURFACES.md → Bar, screens/Workspaces). Workspaces with windows sit on a subtle
// surface-container-high circle; empty ones are on-surface-variant. With the overview open
// the pill shows (and clicks move) the overview's selection. Shared by the Navigator's
// workspaces form and the separate Workspaces cay.
// While a special workspace is shown on the monitor (the scratchpad, music, messaging…),
// the numerals blur and fade behind a list of the special workspaces: a chip each with
// its icon and the apps open in it, the shown one on primary. A click shows another (or
// hides the shown one). Settings → Bar & Island → "List special workspaces".
Item {
    id: root

    required property string screenName
    property bool vertical: false

    readonly property bool overview: PanelState.panel === "overview" && PanelState.screenName === screenName
    readonly property var ids: Workspaces.ids(Config.options.bar.workspaceCount)
    readonly property int activeId: overview ? PanelState.overviewWorkspace : Workspaces.activeOn(screenName)
    readonly property int activeIndex: ids.indexOf(activeId)

    // ── special workspaces ──────────────────────────────────────
    readonly property string special: Workspaces.specialOn(screenName)
    readonly property bool showSpecials: Config.options.bar.specialWorkspaces && !overview && special !== ""
    Spring {
        id: specialFade
        spec: Motion.effectsDefault
        target: root.showSpecials ? 1 : 0
    }
    readonly property real specialsT: Math.max(0, Math.min(1, specialFade.value))
    function specialIcon(name) {
        return ({ scratchpad: "sticky_note_2", music: "music_note", messaging: "forum", sysmon: "monitoring" })[name] ?? "layers";
    }
    function specialLabel(name) {
        return ({ scratchpad: I18n.tr("Scratchpad"), music: I18n.tr("Music"), messaging: I18n.tr("Messaging"), sysmon: I18n.tr("System monitor") })[name]
            ?? name.charAt(0).toUpperCase() + name.slice(1);
    }

    // Grows to fit the list while it shows (the cay springs along).
    implicitWidth: vertical || !showSpecials ? items.implicitWidth : Math.max(items.implicitWidth, specialList.implicitWidth)
    implicitHeight: !vertical || !showSpecials ? items.implicitHeight : Math.max(items.implicitHeight, specialList.implicitHeight)

    function step(by) {
        if (overview) {
            const i = Math.max(0, Math.min(ids.length - 1, ids.indexOf(PanelState.overviewWorkspace) + by));
            PanelState.overviewWorkspace = ids[i];
        } else {
            Workspaces.step(by);
        }
    }

    // The numerals (and the pill), blurred behind the special workspaces while they show.
    Item {
        id: numbers
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        width: items.implicitWidth
        height: items.implicitHeight
        enabled: !root.showSpecials
        opacity: 1 - 0.5 * root.specialsT
        layer.enabled: root.specialsT > 0.001
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: root.specialsT
            blurMax: Tokens.workspacesSpecialBlur
        }

        // The active pill slides along the bar.
        Rectangle {
            visible: root.activeIndex >= 0
            width: Tokens.cayItemSm
            height: Tokens.cayItemSm
            radius: Tokens.pill(height)
            x: root.vertical ? 0 : along.value
            y: root.vertical ? along.value : 0
            color: Colors.primary

            Spring {
                id: along
                spec: Motion.spatialDefault
                target: Math.max(0, root.activeIndex) * (Tokens.cayItemSm + items.spacing)
            }
        }

        Grid {
            id: items
            columns: root.vertical ? 1 : 99   // one row, or one column on the left
            spacing: Tokens.spaceHalf

            Repeater {
                model: root.ids

                Item {
                    id: ws
                    required property int modelData
                    readonly property bool active: modelData === root.activeId
                    readonly property bool occupied: Workspaces.occupied(modelData)

                    width: Tokens.cayItemSm
                    height: Tokens.cayItemSm

                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.tr("Workspace %1", modelData) + ", " + (active ? I18n.tr("current") : occupied ? I18n.trn("%1 window", "%1 windows", Workspaces.windowCount(modelData)) : I18n.tr("empty"))
                    Keys.onReturnPressed: ws.choose()
                    Keys.onSpacePressed: ws.choose()

                    // With the overview open this selects the workspace there; otherwise it
                    // goes to it.
                    function choose() {
                        if (root.overview)
                            PanelState.overviewWorkspace = modelData;
                        else
                            Workspaces.goTo(modelData);
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.pill(height)
                        color: ws.active ? "transparent"
                            : wsMouse.containsMouse ? Colors.surfaceContainerHighest
                            : ws.occupied ? Colors.surfaceContainerHigh : "transparent"
                        border.width: ws.activeFocus ? 2 : 0
                        border.color: Colors.primary
                    }

                    // The active numeral is 700: a crossfade between two fixed weights, since
                    // animating the wght axis builds a new font instance every frame.
                    Spring {
                        id: boldness
                        spec: Motion.effectsFast
                        target: ws.active ? 1 : 0
                    }
                    ColorSpring {
                        id: numColor
                        spec: Motion.effectsDefault
                        target: ws.active ? Colors.on.primary : ws.occupied ? Colors.on.surface : Colors.on.surfaceVariant
                    }
                    StyledText {
                        anchors.centerIn: parent
                        style: "barNumeral"
                        text: ws.modelData
                        color: numColor.value
                        opacity: 1 - Math.max(0, Math.min(1, boldness.value))
                    }
                    StyledText {
                        anchors.centerIn: parent
                        style: "barNumeral"
                        text: ws.modelData
                        weight: 700
                        color: numColor.value
                        opacity: Math.max(0, Math.min(1, boldness.value))
                    }

                    MouseArea {
                        id: wsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ws.choose()
                    }
                }
            }
        }
    }

    Grid {
        id: specialList
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        columns: root.vertical ? 1 : 99
        spacing: Tokens.spaceHalf
        opacity: root.specialsT
        visible: opacity > 0.01
        scale: Motion.reduceMotion ? 1 : 0.9 + 0.1 * root.specialsT
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Special workspaces")

        Repeater {
            model: Workspaces.specials

            Item {
                id: chip
                required property var modelData
                readonly property string name: Workspaces.specialName(modelData)
                readonly property bool current: name === root.special
                readonly property var apps: Workspaces.appsOn(modelData)
                readonly property real pad: (Tokens.cayItemSm - Tokens.iconXs) / 2

                width: root.vertical ? Tokens.cayItemSm : Math.max(Tokens.cayItemSm, chipContent.implicitWidth + pad * 2)
                height: root.vertical ? Math.max(Tokens.cayItemSm, chipContent.implicitHeight + pad * 2) : Tokens.cayItemSm

                activeFocusOnTab: root.showSpecials
                Accessible.role: Accessible.Button
                Accessible.name: root.specialLabel(name) + (apps.length > 0 ? ", " + apps.map(a => a.name).join(", ") : "")
                    + (current ? ", " + I18n.tr("shown") : "")
                Keys.onReturnPressed: Workspaces.toggleSpecial(name)
                Keys.onSpacePressed: Workspaces.toggleSpecial(name)

                ColorSpring {
                    id: chipColor
                    spec: Motion.effectsFast
                    target: chip.current ? Colors.primary
                        : chipMouse.containsMouse ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.pill(Math.min(width, height))
                    color: chipColor.value
                    border.width: chip.activeFocus ? 2 : 0
                    border.color: chip.current ? Colors.on.primary : Colors.primary
                }
                Grid {
                    id: chipContent
                    anchors.centerIn: parent
                    columns: root.vertical ? 1 : 99
                    spacing: Tokens.space1
                    Icon {
                        name: root.specialIcon(chip.name)
                        filled: chip.current
                        size: Tokens.iconXs
                        color: chip.current ? Colors.on.primary : Colors.on.surface
                    }
                    Repeater {
                        model: chip.apps.slice(0, 4)
                        AppIcon {
                            required property var modelData
                            implicitSize: Tokens.iconXs
                            source: modelData.icon
                        }
                    }
                }
                MouseArea {
                    id: chipMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Workspaces.toggleSpecial(chip.name)
                }
            }
        }
    }
}
